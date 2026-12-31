import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'connect_service.dart';
import 'diag.dart';
import 'library.dart';
import 'outbox.dart';
import 'sync_merge.dart';

/// Equipo vinculado (comparte historial y biblioteca con este).
class SyncPeer {
  SyncPeer(this.id, this.name, [this.last = 0]);
  final String id;
  String name;

  /// Última sincronización (ms desde 1970; 0 = nunca).
  int last;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'last': last};
  factory SyncPeer.fromJson(Map<String, dynamic> j) =>
      SyncPeer('${j['id']}', '${j['name']}', (j['last'] as num?)?.toInt() ?? 0);
}

/// Sincronización entre tus equipos sin cuentas ni servidores: se vinculan
/// una vez con un toque (y "Vincular" en el otro) y desde entonces, cada
/// vez que están en la misma Wi-Fi, juntan historial, favoritos, listas,
/// artistas que sigues, estilos y podcasts. Todo queda en tu casa y es
/// gratis. Los datos viajan firmados con una clave que solo tienen los
/// equipos vinculados.
class SyncService extends ChangeNotifier {
  SyncService(this.connect, this.library, {Outbox? outbox})
    : outbox = outbox ?? Outbox(library.db) {
    this.outbox.handlers['sync'] = _sendPending;
  }

  final ConnectService connect;
  final Library library;

  /// Equipos que todavía no recibieron los últimos cambios.
  final Outbox outbox;
  late SharedPreferences _prefs;

  String? _key;
  final Map<String, SyncPeer> peers = {};

  /// Versión de los datos de este equipo (cambia con cada cambio).
  int rev = 0;

  /// Lo último enviado a cada equipo y lo último visto de él.
  final Map<String, int> _sentRev = {}, _seenRev = {};
  final Set<String> _busy = {};
  Timer? _debounce;

  String? status;
  bool get paired => _key != null && peers.isNotEmpty;

  static String _tag(String key) => sha256
      .convert(utf8.encode('sonora-sync:$key'))
      .toString()
      .substring(0, 12);

  String get group => _key == null ? '' : _tag(_key!);

  Future<void> start() async {
    _prefs = await SharedPreferences.getInstance();
    _key = _prefs.getString('syncKey');
    try {
      for (final e
          in (jsonDecode(_prefs.getString('syncPeers') ?? '[]') as List)) {
        final p = SyncPeer.fromJson((e as Map).cast<String, dynamic>());
        peers[p.id] = p;
      }
    } catch (e) {
      // Una lista dañada no deja a este equipo sin red local.
      Diag.log('sincronización: lista de equipos ilegible ($e)');
    }
    rev = _prefs.getInt('syncRev') ?? DateTime.now().millisecondsSinceEpoch;
    library.db
      ..onChange = _changed
      ..deviceId = _prefs.getString('deviceId') ?? ''
      ..clockOffset = _prefs.getInt('syncClock') ?? 0;
    connect.announceExtra = () => {if (_key != null) 'g': group, 'r': rev};
    connect.onSeen = _onSeen;
    connect.httpHandler = _onHttp;
  }

  void _savePeers() => _prefs.setString(
    'syncPeers',
    jsonEncode([for (final p in peers.values) p.toJson()]),
  );

  void _changed() {
    rev = DateTime.now().millisecondsSinceEpoch;
    _prefs.setInt('syncRev', rev);
    // Si el otro está apagado, el envío queda esperándolo (05.48).
    for (final id in peers.keys) {
      outbox.put('sync', id);
    }
    // Juntar cambios seguidos y avisar a los otros equipos.
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 15), connect.announceNow);
  }

  void _onSeen(RemoteDevice d) {
    if (_key == null || d.group != group || !peers.containsKey(d.id)) return;
    _setClock();
    final p = peers[d.id]!;
    if (p.name != d.name) {
      p.name = d.name;
      _savePeers();
    }
    // Inicia el de id menor; el otro responde. Solo si hay algo nuevo.
    if (connect.deviceId.compareTo(d.id) > 0) return;
    if (_seenRev[d.id] == d.rev && _sentRev[d.id] == rev) return;
    if (outbox.waiting('sync', d.id)) return; // falló hace poco
    syncWith(d);
  }

  /// Pendiente de un equipo: sale cuando vuelve a aparecer en la red.
  Future<Sent> _sendPending(String id) async {
    if (!peers.containsKey(id)) return Sent.drop;
    final d = online.where((d) => d.id == id).firstOrNull;
    if (d == null) return Sent.later;
    if (_busy.contains(id)) return Sent.later;
    return await syncWith(d) == null ? Sent.later : Sent.done;
  }

  /// Hora común del grupo: la del medio entre todos los equipos a la vista
  /// (de dos, la más adelantada: lo habitual es una TV que perdió la hora).
  static int commonClock(Iterable<int> others) {
    final l = [0, ...others]..sort();
    final m = l[l.length ~/ 2];
    return m.abs() < 2000 ? 0 : m;
  }

  void _setClock() {
    final c = commonClock([for (final d in online) ?d.clock]);
    if ((c - library.db.clockOffset).abs() < 2000) return;
    library.db.clockOffset = c;
    _prefs.setInt('syncClock', c);
    Diag.log('sincronización: reloj corregido ${(c / 1000).round()} s');
  }

  /// Equipos vinculados visibles ahora en la Wi-Fi.
  List<RemoteDevice> get online => [
    for (final d in connect.visibleDevices)
      if (peers.containsKey(d.id) && d.group == group) d,
  ];

  // ---------- Firma ----------

  String _mac(String key, String id, String ts, List<int> body) => Hmac(
    sha256,
    utf8.encode(key),
  ).convert([...utf8.encode('$id.$ts.'), ...body]).toString();

  /// [clock]: adelanto del reloj de quien firma con la hora del otro.
  bool _checkMac(HttpHeaders h, List<int> body, {int clock = 0}) {
    final key = _key;
    final id = h.value('x-id') ?? '';
    final ts = h.value('x-ts') ?? '';
    final mac = h.value('x-mac') ?? '';
    if (key == null || id.isEmpty) return false;
    final t = int.tryParse(ts) ?? 0;
    if ((DateTime.now().millisecondsSinceEpoch + clock - t).abs() >
        10 * 60 * 1000) {
      return false;
    }
    return _mac(key, id, ts, body) == mac;
  }

  // ---------- Qué tiene ya cada equipo (05.36) ----------

  /// {e: seña de su base, got: hasta dónde tengo lo suyo, sent: hasta dónde
  /// tiene lo mío}. Vive en la base: si se borra o se restaura, se pide todo.
  Map<String, dynamic> _cursor(String id) =>
      (library.db.getJson('', 'sync:peer:$id') as Map?)
          ?.cast<String, dynamic>() ??
      {};

  void _saveCursor(String id, Map<String, dynamic> c) =>
      library.db.setJson('', 'sync:peer:$id', c);

  /// Tamaño del último envío (para el registro y las pruebas).
  @visibleForTesting
  int lastSent = 0;

  List<int> _pack(String to) {
    library.db.deviceId = connect.deviceId;
    final c = _cursor(to);
    final base = (c['sent'] as int?) ?? -1;
    final body = library.db.syncSnapshot(since: base, to: to);
    final meta = library.db.syncMeta;
    final out = gzip.encode(
      utf8.encode(
        jsonEncode({
          ...body,
          'epoch': meta.epoch,
          'rev': meta.rev,
          'base': base,
          // Lo que ya tengo tuyo.
          'have': {'e': c['e'], 'r': c['got'] ?? -1},
        }),
      ),
    );
    lastSent = out.length;
    return out;
  }

  int _merge(List<int> gz, String from) {
    final data = (jsonDecode(utf8.decode(gzip.decode(gz))) as Map)
        .cast<String, dynamic>();
    final n = library.db.syncMerge(data);
    final epoch = data['epoch'] as String?;
    if (epoch == null) {
      // Versión anterior: siempre todo.
      _saveCursor(from, {});
    } else {
      final c = _cursor(from);
      if (c['e'] != epoch) {
        c
          ..['e'] = epoch
          ..['got'] = -1;
      }
      final got = c['got'] as int? ?? -1;
      // Si falta un tramo (este equipo se restauró) no se da por recibido.
      if ((data['base'] as int) <= got) {
        c['got'] = max(got, data['rev'] as int);
      }
      final have = (data['have'] as Map?) ?? const {};
      c['sent'] = have['e'] == library.db.syncMeta.epoch
          ? have['r'] as int? ?? -1
          : -1;
      _saveCursor(from, c);
    }
    if (n > 0) {
      library.reloadAfterSync();
      // Para que lo recibido llegue también a un tercer equipo.
      _changed();
    }
    return n;
  }

  // ---------- Servidor (el otro equipo nos llama) ----------

  Future<bool> _onHttp(HttpRequest req) async {
    switch (req.uri.path) {
      case '/pair':
        await _onPair(req);
        return true;
      case '/sync':
        await _onSync(req);
        return true;
    }
    return false;
  }

  Future<List<int>> _body(HttpRequest req) async {
    final b = BytesBuilder(copy: false);
    await for (final c in req) {
      b.add(c);
      if (b.length > 64 * 1024 * 1024) throw Exception('demasiado grande');
    }
    return b.takeBytes();
  }

  Future<void> _onPair(HttpRequest req) async {
    final res = req.response;
    try {
      final j = jsonDecode(utf8.decode(await _body(req))) as Map;
      final id = '${j['id']}';
      final name = '${j['name']}';
      // Si ya se le dio permiso para controlar este equipo, no se vuelve
      // a preguntar: conectar una vez alcanza para vincular.
      if (!connect.codeOk(id, j['tk'] as String?)) {
        res.statusCode = HttpStatus.forbidden;
        await res.close();
        return;
      }
      final ok =
          connect.requireCode ||
          connect.autoAccept ||
          connect.trusted.contains(id) ||
          await connect.askPermission(id, name, purpose: 'sync');
      if (!ok) {
        res.statusCode = HttpStatus.forbidden;
        await res.close();
        return;
      }
      // Equipo nuevo con un solo perfil "Yo": pasa a ser de quien lo
      // vincula, para que su historial quede en su perfil en todos lados.
      final person = j['person'] as String?;
      if (person != null &&
          !Library.genericName(person) &&
          library.profiles.length == 1 &&
          Library.genericName(library.profiles.first.name)) {
        library.renameProfile(library.profiles.first, person);
      }
      connect.trust(id); // vinculado = también puede poner música aquí
      // Si este equipo ya tenía grupo, el otro se suma a él.
      _key ??= j['key'] as String? ?? _newKey();
      await _prefs.setString('syncKey', _key!);
      peers[id] = SyncPeer(id, name);
      _savePeers();
      res.headers.contentType = ContentType.json;
      res.write(
        jsonEncode({
          'key': _key,
          'id': connect.deviceId,
          'name': connect.deviceName,
        }),
      );
      await res.close();
      Diag.log('sincronización: vinculado con $name');
      notifyListeners();
      connect.announceNow();
    } catch (e) {
      res.statusCode = HttpStatus.badRequest;
      await res.close();
    }
  }

  Future<void> _onSync(HttpRequest req) async {
    final res = req.response;
    try {
      final body = await _body(req);
      if (req.method != 'POST' || !_checkMac(req.headers, body)) {
        res.statusCode = HttpStatus.forbidden;
        await res.close();
        return;
      }
      final from = req.headers.value('x-id')!;
      // Un equipo del grupo que este no conocía (vinculado con un tercero).
      peers.putIfAbsent(
        from,
        () => SyncPeer(from, req.headers.value('x-name') ?? 'Equipo'),
      );
      final n = _merge(body, from);
      final out = _pack(from);
      final ts = '${DateTime.now().millisecondsSinceEpoch}';
      res.headers
        ..set('x-id', connect.deviceId)
        ..set('x-ts', ts)
        ..set('x-mac', _mac(_key!, connect.deviceId, ts, out))
        ..contentType = ContentType.binary;
      res.add(out);
      await res.close();
      peers[from]!.last = DateTime.now().millisecondsSinceEpoch;
      _savePeers();
      outbox.remove('sync', from);
      status = n > 0 ? 'Recibidos $n cambios de ${peers[from]!.name}' : null;
      notifyListeners();
    } catch (e) {
      Diag.log('sincronización: error al responder ($e)');
      res.statusCode = HttpStatus.internalServerError;
      await res.close();
    }
  }

  String _newKey() {
    final r = Random.secure();
    return List.generate(
      32,
      (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  // ---------- Cliente ----------

  Uri _uri(RemoteDevice d, String path) =>
      Uri(scheme: 'http', host: d.address.address, port: d.port, path: path);

  /// Vincula este equipo con [d] (en [d] aparece "¿Vincular?").
  Future<void> pair(RemoteDevice d) async {
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final req = await http.postUrl(_uri(d, '/pair'));
      req.headers.contentType = ContentType.json;
      req.write(
        jsonEncode({
          'id': connect.deviceId,
          'name': connect.deviceName,
          'key': _key,
          'tk': ?connect.tokenFor(d),
          'person': library.current?.name,
        }),
      );
      final res = await req.close().timeout(const Duration(seconds: 40));
      final text = await utf8.decodeStream(res);
      if (res.statusCode == HttpStatus.forbidden) {
        throw Exception('en ${d.name} no aceptaron la vinculación');
      }
      if (res.statusCode == HttpStatus.notFound) {
        throw Exception(
          '${d.name} tiene una versión vieja de Sonora. Allí abre Ajustes › '
          'Actualizaciones y acerca de › Buscar ahora, y vuelve a intentar',
        );
      }
      if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
      final j = jsonDecode(text) as Map;
      final key = '${j['key']}';
      if (_key != null && _key != key) {
        // Este equipo pasa al grupo del otro; los demás vinculados con
        // este se vuelven a vincular cuando hagan falta.
        peers.clear();
      }
      _key = key;
      await _prefs.setString('syncKey', key);
      peers[d.id] = SyncPeer(d.id, d.name);
      _savePeers();
      d.group = group;
      notifyListeners();
      connect.announceNow();
      await syncWith(d);
    } finally {
      http.close(force: true);
    }
  }

  /// Envía los datos de este equipo a [d] y junta los que devuelve.
  /// Devuelve cuántas cosas cambiaron aquí, o null si no se pudo.
  Future<int?> syncWith(RemoteDevice d, {bool again = false}) async {
    final key = _key;
    if (key == null || _busy.contains(d.id)) return null;
    _busy.add(d.id);
    status = 'Sincronizando con ${d.name}…';
    notifyListeners();
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final sentRev = rev;
      final body = _pack(d.id);
      // Firmado con la hora del otro: un reloj corrido no lo rechaza.
      final clock = d.clock ?? 0;
      final ts = '${DateTime.now().millisecondsSinceEpoch + clock}';
      final req = await http.postUrl(_uri(d, '/sync'));
      req.headers
        ..set('x-id', connect.deviceId)
        ..set('x-name', connect.deviceName)
        ..set('x-ts', ts)
        ..set('x-mac', _mac(key, connect.deviceId, ts, body))
        ..contentType = ContentType.binary;
      req.add(body);
      final res = await req.close().timeout(const Duration(seconds: 60));
      final out = BytesBuilder(copy: false);
      await for (final c in res) {
        out.add(c);
      }
      final bytes = out.takeBytes();
      if (res.statusCode != 200 ||
          !_checkMac(res.headers, bytes, clock: clock)) {
        throw Exception(
          res.statusCode == 403
              ? '${d.name} ya no está vinculado con este equipo'
              : 'HTTP ${res.statusCode}',
        );
      }
      // ¿Cambió algo acá mientras viajaba?
      final still = rev == sentRev;
      final n = _merge(bytes, d.id);
      final c = _cursor(d.id);
      // Le faltaba un tramo (se restauró o se reinstaló): va todo de nuevo.
      if (!again && c['sent'] == -1 && c['e'] != null) {
        _busy.remove(d.id);
        return await syncWith(d, again: true);
      }
      _sentRev[d.id] = still ? rev : sentRev;
      _seenRev[d.id] = d.rev;
      peers[d.id]?.last = DateTime.now().millisecondsSinceEpoch;
      _savePeers();
      if (_sentRev[d.id] == rev) outbox.remove('sync', d.id);
      status = n > 0
          ? 'Recibidos $n cambios de ${d.name}'
          : 'Al día con ${d.name}';
      Diag.log(
        'sincronización con ${d.name}: $n cambios, ${(lastSent / 1024).toStringAsFixed(1)} KB',
      );
      return n;
    } catch (e) {
      status = 'No se pudo sincronizar con ${d.name}: $e';
      Diag.log('sincronización: $e');
      outbox.failed('sync', d.id);
      return null;
    } finally {
      http.close(force: true);
      _busy.remove(d.id);
      notifyListeners();
    }
  }

  Future<void> syncAll() async {
    for (final d in online) {
      await syncWith(d);
    }
  }

  /// Deja de sincronizar con [id] (si no queda ninguno, borra la clave).
  void unpair(String id) {
    peers.remove(id);
    outbox.remove('sync', id);
    if (peers.isEmpty) {
      _key = null;
      _prefs.remove('syncKey');
    }
    _savePeers();
    notifyListeners();
    connect.announceNow();
  }
}
