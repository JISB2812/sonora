import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'device_form.dart';
import 'diag.dart';
import 'updater.dart' show kBuild;
import 'models.dart';
import 'music_source.dart' show AudioSource;
import 'scheduler.dart';
import 'settings.dart' show AudioQuality;
import 'net_retry.dart';
import 'pair_code.dart';
import 'platform.dart';
import 'player_controller.dart';

const _discoveryPort = 47812;

/// Puerto fijo del servidor (si está ocupado se usa otro): permite
/// encontrar equipos probando la red aunque el router bloquee los avisos.
const kConnectPort = 47813;
const _proto = 1;

class RemoteDevice {
  RemoteDevice(this.id, this.name, this.address, this.port, this.kind);
  final String id;
  String name;
  InternetAddress address;
  int port;
  final String kind; // android | windows
  DateTime lastSeen = DateTime.now();

  /// Grupo de sincronización (huella de la clave) y versión de sus datos.
  String group = '';
  int rev = 0;

  /// Cuánto adelanta su reloj respecto del de este equipo, en ms (05.57).
  /// null = versión anterior, no lo dice.
  int? clock;

  /// Pide un código la primera vez (v1.49).
  bool code = false;

  /// Build de Sonora del otro equipo (0 = versión anterior a v1.20).
  int build = 0;

  /// Tipo de equipo (phone, tablet, tv, desktop; '' si no lo dice).
  String form = '';

  /// Lo que suena (o sonó) en ese equipo, para «Seguías en…» (01.22).
  Track? nowPlaying;
  int npPos = 0;
  bool npPlaying = false;
  String npProfile = '';
  DateTime? npAt;
}

class _WsLink implements RemoteLink {
  _WsLink(this.name, this.ws);
  @override
  final String name;
  final WebSocket ws;

  @override
  void send(Map<String, dynamic> msg) {
    if (ws.readyState == WebSocket.open) ws.add(jsonEncode(msg));
  }

  @override
  Future<void> close() => ws.close();
}

/// Descubrimiento en la red local (UDP broadcast) y control remoto
/// por WebSocket: cada instancia es a la vez receptor y controlador.
class ConnectService extends ChangeNotifier {
  ConnectService(this.player);

  final PlayerController player;
  final Map<String, RemoteDevice> devices = {};
  final Set<WebSocket> _clients = {};
  final Map<WebSocket, String> _clientIds = {};
  late String deviceId;
  late String deviceName;
  late SharedPreferences _prefs;
  HttpServer? _server;
  RawDatagramSocket? _udp;
  String get _announceTask => 'avisos de $deviceId';
  String get _keepTask => 'equipos de $deviceId';

  /// IPs donde alguna vez hubo Sonora: se prueban directo (HTTP) para no
  /// depender solo de los avisos UDP, que muchos routers bloquean.
  final Set<String> _known = {};
  final Set<String> _probing = {};
  Timer? _stateTimer;
  String? _lastSent;
  String? connectingTo;

  /// Aceptar sin preguntar a cualquier equipo de la misma Wi-Fi
  /// (por defecto en TV: así no hace falta el control remoto).
  bool autoAccept = false;

  Future<void> setAutoAccept(bool v) async {
    autoAccept = v;
    await _prefs.setBool('connectAutoAccept', v);
    notifyListeners();
  }

  /// Pedir un código a cada equipo nuevo, aunque se acepte sin preguntar
  /// (plan 2 · 09.23). Apagado por defecto: el celular entra directo a la TV.
  bool requireCode = false;

  /// Al activarlo, los que ya tenían permiso también escriben el código una
  /// vez: hasta ahora solo decían quiénes eran, sin demostrarlo.
  Future<void> setRequireCode(bool v) async {
    requireCode = v;
    _codes.cancel();
    showCode.value = null;
    await _prefs.setBool('connectCode', v);
    if (v) {
      _issued.clear();
      _saveTokens();
      await _dropClients((_) => true);
    }
    _sendAnnounce();
    notifyListeners();
  }

  final _codes = PairCodes();
  Timer? _codeTimer;

  /// Código a la vista en este equipo (lo muestra la interfaz).
  final ValueNotifier<PairCode?> showCode = ValueNotifier(null);

  /// Permisos dados por este equipo y los que dieron los otros a este.
  final Map<String, String> _issued = {}, _tokens = {};

  void _saveTokens() {
    _prefs
      ..setString('connectIssued', jsonEncode(_issued))
      ..setString('connectTokens', jsonEncode(_tokens));
  }

  void _loadTokens(String key, Map<String, String> into) {
    try {
      final m = jsonDecode(_prefs.getString(key) ?? '{}') as Map;
      into.addAll({for (final e in m.entries) '${e.key}': '${e.value}'});
    } catch (_) {}
  }

  /// ¿[id] mostró el permiso que le dio el código? (Siempre, si no se pide.)
  bool codeOk(String id, String? token) =>
      !requireCode || PairCodes.sameToken(_issued[id], token);

  /// Permiso guardado para entrar a [d], si lo hay.
  String? tokenFor(RemoteDevice d) => _tokens[d.id];

  Future<void> _dropClients(bool Function(String id) which) async {
    for (final MapEntry(key: ws, value: id) in _clientIds.entries.toList()) {
      if (which(id)) await ws.close(WebSocketStatus.policyViolation);
    }
  }

  /// Equipos a los que ya se dio permiso para controlar este.
  final Set<String> trusted = {};

  /// Pedido de permiso en curso (lo muestra la interfaz como diálogo).
  final ValueNotifier<ConnectRequest?> pending = ValueNotifier(null);

  /// Ganchos de la sincronización: datos extra del anuncio, aviso al ver
  /// un equipo y rutas HTTP propias (devuelve true si atendió el pedido).
  Map<String, Object?> Function()? announceExtra;
  void Function(RemoteDevice d)? onSeen;
  Future<bool> Function(HttpRequest req)? httpHandler;

  /// Otros que atienden pedidos de la red local (por ejemplo, el modo
  /// fiesta). Cada uno devuelve true si el pedido era suyo.
  final List<Future<bool> Function(HttpRequest req)> extraHandlers = [];

  /// Otro equipo pidió que este busque e instale la última versión.
  void Function()? onUpdateRequest;

  /// Solo se aceptan conexiones de la red local.
  static bool isLocalAddress(InternetAddress a) {
    if (a.isLoopback || a.isLinkLocal) return true;
    if (a.type != InternetAddressType.IPv4) {
      // IPv6 de red local única (fc00::/7).
      return a.rawAddress.isNotEmpty && (a.rawAddress[0] & 0xfe) == 0xfc;
    }
    final b = a.rawAddress;
    return b[0] == 10 ||
        (b[0] == 172 && b[1] >= 16 && b[1] <= 31) ||
        (b[0] == 192 && b[1] == 168) ||
        // Redes de malla y de algunos operadores (100.64.0.0/10).
        (b[0] == 100 && b[1] >= 64 && b[1] <= 127);
  }

  /// Da permiso a [id] para controlar este equipo sin preguntar.
  void trust(String id) {
    if (id.isEmpty || !trusted.add(id)) return;
    _prefs.setStringList('connectTrusted', trusted.toList());
  }

  /// Vuelve a anunciarse ya (por ejemplo, tras un cambio de datos).
  void announceNow() => _sendAnnounce();

  void forgetTrusted() {
    trusted.clear();
    trustedNames.clear();
    _issued.clear();
    _saveTokens();
    _prefs.setStringList('connectTrusted', const []);
    _prefs.remove('connectTrustedNames');
    notifyListeners();
  }

  /// Nombre con el que se conoció a cada equipo con permiso (plan 2 · 09.24).
  final Map<String, String> trustedNames = {};

  void _rememberName(String id, String name) {
    if (id.isEmpty || name.isEmpty || trustedNames[id] == name) return;
    trustedNames[id] = name;
    _prefs.setString('connectTrustedNames', jsonEncode(trustedNames));
  }

  /// Quita el permiso a un equipo: la próxima vez vuelve a preguntar.
  void untrust(String id) {
    trusted.remove(id);
    _issued.remove(id);
    _saveTokens();
    unawaited(_dropClients((c) => c == id));
    trustedNames.remove(id);
    _prefs.setStringList('connectTrusted', trusted.toList());
    _prefs.setString('connectTrustedNames', jsonEncode(trustedNames));
    notifyListeners();
  }

  List<RemoteDevice> get visibleDevices =>
      devices.values.toList()..sort((a, b) => a.name.compareTo(b.name));

  /// Puerto donde atiende este equipo (0 si no arrancó).
  int get serverPort => _server?.port ?? 0;

  int get controllers => _clients.length;

  Future<void> start() async {
    _prefs = await SharedPreferences.getInstance();
    deviceId =
        _prefs.getString('deviceId') ??
        List.generate(8, (_) => Random().nextInt(16).toRadixString(16)).join();
    await _prefs.setString('deviceId', deviceId);
    deviceName = _prefs.getString('deviceName') ?? _defaultName();
    trusted.addAll(_prefs.getStringList('connectTrusted') ?? const []);
    try {
      final n = jsonDecode(_prefs.getString('connectTrustedNames') ?? '{}');
      if (n is Map) {
        trustedNames.addAll({
          for (final e in n.entries) '${e.key}': '${e.value}',
        });
      }
    } catch (_) {}
    requireCode = _prefs.getBool('connectCode') ?? false;
    _loadTokens('connectIssued', _issued);
    _loadTokens('connectTokens', _tokens);
    autoAccept =
        _prefs.getBool('connectAutoAccept') ?? DeviceInfo.form == DeviceForm.tv;

    try {
      await acquireMulticastLock();
      try {
        _server = await HttpServer.bind(InternetAddress.anyIPv4, kConnectPort);
      } catch (_) {
        _server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
      }
      _server!.listen(_onRequest);
      _known.addAll(_prefs.getStringList('connectKnownIps') ?? const []);
      Scheduler.instance.add(
        _keepTask,
        const Duration(seconds: 8),
        _keepAlive,
        light: true,
        savingFactor: 3,
      );
      unawaited(Future.delayed(const Duration(seconds: 2), _keepAlive));

      await _openUdp();
      Scheduler.instance.add(
        _announceTask,
        const Duration(seconds: 3),
        _sendAnnounce,
        light: true,
        savingFactor: 3,
      );
      _sendAnnounce();
    } catch (e) {
      debugPrint('Connect no disponible: $e');
    }

    player.addListener(_pushStateIfChanged);
    _stateTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _pushState(force: true),
    );
  }

  bool _udpOpening = false, _disposed = false;

  /// Avisos entre equipos. Si un envío falla (Android corta la red en segundo
  /// plano, cambio de Wi-Fi), Dart cierra el puerto: hay que abrirlo de nuevo
  /// o este equipo no vuelve a ver ni a avisar a los demás.
  Future<void> _openUdp() async {
    if (_udpOpening || _disposed) return;
    _udpOpening = true;
    try {
      final s = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        _discoveryPort,
        reuseAddress: true,
      );
      if (_disposed) return s.close();
      s.broadcastEnabled = true;
      _udp = s;
      void lost() {
        if (_udp == s) _udp = null;
      }

      s.listen(
        (e) {
          if (e == RawSocketEvent.read) _onDatagram(s.receive());
          if (e == RawSocketEvent.closed) lost();
        },
        onError: (Object e) {
          if (_udp == s) Diag.log('Connect: avisos cortados, se reabren ($e)');
          lost();
          s.close();
        },
        onDone: lost,
      );
    } catch (e) {
      Diag.log('Connect: no se pudo abrir el puerto de avisos ($e)');
    } finally {
      _udpOpening = false;
    }
  }

  @visibleForTesting
  RawDatagramSocket? get udpSocket => _udp;

  String _defaultName() {
    if (Platform.isWindows) return 'PC ${Platform.localHostname}';
    return friendlyDeviceName(DeviceInfo.form, DeviceInfo.brand, deviceId);
  }

  Future<void> rename(String name) async {
    deviceName = name.trim().isEmpty ? _defaultName() : name.trim();
    await _prefs.setString('deviceName', deviceName);
    _sendAnnounce();
    notifyListeners();
  }

  // ---------- Descubrimiento ----------

  Map<String, Object?> _hello() => {
    'app': 'sonora',
    'v': _proto,
    'id': deviceId,
    'name': deviceName,
    'port': _server?.port ?? kConnectPort,
    'kind': Platform.operatingSystem,
    'b': kBuild,
    'f': DeviceInfo.form.name,
    'ts': DateTime.now().millisecondsSinceEpoch,
    if (requireCode) 'c': 1,
    ...?_nowPlaying(),
    ...?announceExtra?.call(),
  };

  /// Canción actual de este equipo, para que otro ofrezca continuarla.
  Map<String, Object?>? _nowPlaying() {
    final t = player.current;
    if (t == null || player.isRemote || !t.isSong) return null;
    return {
      'np': {
        't': t.toJson(),
        's': player.position.inSeconds,
        'p': player.playing,
        'u': player.library.current?.name ?? '',
      },
    };
  }

  /// Direcciones de broadcast de cada red de este equipo (x.y.z.255), además
  /// de la general: muchos routers y celulares descartan 255.255.255.255.
  late List<InternetAddress> _targets = [InternetAddress('255.255.255.255')];
  List<String> _myIps = [];
  DateTime _targetsAt = DateTime(2000);

  Future<void> _refreshTargets() async {
    if (DateTime.now().difference(_targetsAt).inSeconds < 30) return;
    _targetsAt = DateTime.now();
    try {
      final ifs = await NetworkInterface.list(type: InternetAddressType.IPv4);
      final ips = [
        for (final i in ifs)
          for (final a in i.addresses)
            if (!a.isLoopback && isLocalAddress(a)) a,
      ];
      _myIps = [for (final a in ips) a.address];
      _targets = [
        InternetAddress('255.255.255.255'),
        for (final a in ips)
          InternetAddress(
            '${a.rawAddress[0]}.${a.rawAddress[1]}.${a.rawAddress[2]}.255',
          ),
      ];
    } catch (_) {}
  }

  /// IP de este equipo en la Wi-Fi (para mostrarla y conectar a mano).
  String get myIp => _myIps.isEmpty ? '' : _myIps.first;

  void _sendAnnounce() {
    final udp = _udp;
    final server = _server;
    // Se cerró por un error: se reabre y el próximo aviso (3 s) ya sale.
    if (udp == null) unawaited(_openUdp());
    if (udp == null || server == null) return;
    unawaited(_refreshTargets());
    final msg = utf8.encode(jsonEncode(_hello()));
    for (final t in _targets) {
      try {
        udp.send(msg, t, _discoveryPort);
      } catch (_) {}
    }
    // Caducar equipos que ya no anuncian (con margen: la Wi-Fi pierde avisos).
    final before = devices.length;
    devices.removeWhere(
      (_, d) => DateTime.now().difference(d.lastSeen).inSeconds > 25,
    );
    if (devices.length != before) notifyListeners();
  }

  void _seen(Map<String, dynamic> m, InternetAddress from) {
    if (m['app'] != 'sonora' || m['v'] != _proto || m['id'] == deviceId) {
      return;
    }
    final id = m['id'] as String;
    var existing = devices[id];
    final isNew = existing == null;
    if (existing != null) {
      existing
        ..name = m['name'] as String
        ..address = from
        ..port = (m['port'] as num).toInt()
        ..lastSeen = DateTime.now();
    } else {
      existing = devices[id] = RemoteDevice(
        id,
        m['name'] as String,
        from,
        (m['port'] as num).toInt(),
        m['kind'] as String? ?? '',
      );
      notifyListeners();
    }
    existing
      ..group = m['g'] as String? ?? ''
      ..rev = (m['r'] as num?)?.toInt() ?? 0
      ..build = (m['b'] as num?)?.toInt() ?? 0
      ..code = m['c'] == 1
      ..form = m['f'] as String? ?? '';
    if (m['ts'] case final num ts) {
      existing.clock = ts.toInt() - DateTime.now().millisecondsSinceEpoch;
    }
    final np = m['np'];
    if (np is Map) {
      try {
        final t = Track.fromJson((np['t'] as Map).cast<String, dynamic>());
        final changed =
            existing.nowPlaying?.id != t.id ||
            existing.npPlaying != (np['p'] == true);
        existing
          ..nowPlaying = t
          ..npPos = (np['s'] as num?)?.toInt() ?? 0
          ..npPlaying = np['p'] == true
          ..npProfile = np['u'] as String? ?? ''
          ..npAt = DateTime.now();
        if (changed) notifyListeners();
      } catch (_) {}
    }
    // Contestar directo al que se anunció: aunque los avisos solo viajen
    // en un sentido, los dos equipos se ven.
    if (isNew) {
      if (_known.add(from.address)) {
        final l = _known.toList();
        _prefs.setStringList(
          'connectKnownIps',
          l.sublist(l.length > 12 ? l.length - 12 : 0),
        );
      }
      try {
        _udp?.send(utf8.encode(jsonEncode(_hello())), from, _discoveryPort);
      } catch (_) {}
    }
    onSeen?.call(existing);
  }

  bool scanning = false;

  /// Busca Sonora probando cada dirección de la red (puerto fijo): sirve
  /// cuando el router bloquea los avisos entre equipos.
  Future<int> scan() async {
    if (scanning) return 0;
    scanning = true;
    notifyListeners();
    var found = 0;
    try {
      _targetsAt = DateTime(2000);
      await _refreshTargets();
      final client = HttpClient()
        ..connectionTimeout = const Duration(milliseconds: 700);
      final hosts = <String>{
        for (final ip in _myIps)
          for (var i = 1; i < 255; i++)
            '${ip.substring(0, ip.lastIndexOf('.'))}.$i',
      }..removeAll(_myIps);
      final list = hosts.toList();
      // De a 48 a la vez para no saturar la Wi-Fi.
      for (var k = 0; k < list.length; k += 48) {
        await Future.wait([
          for (final h in list.skip(k).take(48))
            () async {
              try {
                final req = await client.getUrl(
                  Uri(
                    scheme: 'http',
                    host: h,
                    port: kConnectPort,
                    path: '/hello',
                  ),
                );
                final res = await req.close().timeout(
                  const Duration(seconds: 2),
                );
                if (res.statusCode != 200) return;
                final m = jsonDecode(await utf8.decodeStream(res));
                if (m is Map<String, dynamic>) {
                  _seen(m, InternetAddress(h));
                  found++;
                }
              } catch (_) {}
            }(),
        ]);
      }
      client.close(force: true);
    } finally {
      scanning = false;
      notifyListeners();
    }
    Diag.log('Connect: búsqueda en la red, $found equipo(s)');
    return found;
  }

  void _keepAlive() {
    final now = DateTime.now();
    final ips = <String>{
      for (final d in devices.values)
        if (now.difference(d.lastSeen).inSeconds > 8) d.address.address,
      for (final ip in _known)
        if (!devices.values.any((d) => d.address.address == ip)) ip,
    };
    for (final ip in ips) {
      if (_probing.add(ip)) {
        unawaited(addByIp(ip).whenComplete(() => _probing.remove(ip)));
      }
    }
  }

  /// Agrega un equipo escribiendo su IP (la muestra la TV en Ajustes).
  Future<bool> addByIp(String ip) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
    try {
      final req = await client.getUrl(
        Uri(
          scheme: 'http',
          host: ip.trim(),
          port: kConnectPort,
          path: '/hello',
        ),
      );
      final res = await req.close().timeout(const Duration(seconds: 5));
      final m = jsonDecode(await utf8.decodeStream(res));
      if (m is! Map<String, dynamic>) return false;
      _seen(m, InternetAddress(ip.trim()));
      return true;
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  void _onDatagram(Datagram? d) {
    if (d == null) return;
    try {
      _seen(jsonDecode(utf8.decode(d.data)) as Map<String, dynamic>, d.address);
    } catch (_) {}
  }

  // ---------- Receptor ----------

  /// Tope de un mensaje de Connect: una cola larga entra de sobra.
  static const maxMessageBytes = 512 * 1024;

  /// Valida un mensaje WebSocket (plan 2 · 09.35): texto, tamaño acotado,
  /// objeto JSON con tipo 't'. Lo inválido se descarta sin cortar la conexión.
  static Map<String, dynamic>? parseMessage(Object? data) {
    if (data is! String || data.length > maxMessageBytes) return null;
    try {
      final m = jsonDecode(data);
      if (m is Map<String, dynamic> && m['t'] is String) return m;
    } catch (_) {}
    return null;
  }

  /// Endpoints LAN mínimos (plan 2 · 09.25): solo red local y nunca desde
  /// un navegador (una página web de la red no puede usar Sonora).
  static bool allowRequest(InternetAddress? ip, String? origin) =>
      ip != null && isLocalAddress(ip) && (origin == null || origin.isEmpty);

  Future<void> _onRequest(HttpRequest req) async {
    final ip0 = req.connectionInfo?.remoteAddress;
    if (!allowRequest(ip0, req.headers.value('origin'))) {
      req.response
        ..statusCode = HttpStatus.forbidden
        ..close();
      return;
    }
    if (req.uri.path == '/hello' && ip0 != null && isLocalAddress(ip0)) {
      req.response
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(_hello()));
      await req.response.close();
      // Quien pregunta también es Sonora: se lo agrega de vuelta, así la TV
      // ve al celular aunque los avisos no lleguen.
      final ip = ip0.address;
      if (!devices.values.any((d) => d.address.address == ip) &&
          _probing.add(ip)) {
        unawaited(addByIp(ip).whenComplete(() => _probing.remove(ip)));
      }
      return;
    }
    if (req.uri.path == '/resolve' && ip0 != null && isLocalAddress(ip0)) {
      final res = req.response..headers.contentType = ContentType.json;
      try {
        final q =
            AudioQuality.values.asNameMap()[req.uri.queryParameters['q']] ??
            AudioQuality.high;
        final a = await player.source.rawAudioUrl(
          req.uri.queryParameters['id'] ?? '',
          q,
        );
        res.write(jsonEncode({'url': a.url.toString(), 'h': a.headers}));
      } catch (e) {
        res.statusCode = HttpStatus.serviceUnavailable;
        res.write(jsonEncode({'err': '$e'}));
      }
      await res.close();
      return;
    }
    if (req.uri.path == '/code') return _onCode(req);
    if (httpHandler != null &&
        ip0 != null &&
        isLocalAddress(ip0) &&
        await httpHandler!(req)) {
      return;
    }
    if (ip0 != null && isLocalAddress(ip0)) {
      for (final h in extraHandlers) {
        if (await h(req)) return;
      }
    }
    if (req.uri.path != '/ws' || !WebSocketTransformer.isUpgradeRequest(req)) {
      req.response
        ..statusCode = HttpStatus.notFound
        ..close();
      return;
    }
    // Seguridad: solo red local y con permiso del dueño de este equipo.
    final ip = req.connectionInfo?.remoteAddress;
    if (ip == null || !isLocalAddress(ip)) {
      req.response
        ..statusCode = HttpStatus.forbidden
        ..close();
      return;
    }
    final from = req.uri.queryParameters['id'] ?? '';
    final who = req.uri.queryParameters['name'] ?? ip.address;
    if (!codeOk(from, req.uri.queryParameters['tk'])) {
      req.response
        ..statusCode = HttpStatus.forbidden
        ..close();
      return;
    }
    // Con código, haberlo escrito ya es el permiso.
    if (requireCode) trust(from);
    final known = from.isNotEmpty && trusted.contains(from);
    if (!known) {
      // TV (o si se eligió así): acepta sola a los equipos de la misma Wi-Fi,
      // sin tener que contestar con el control remoto.
      final ok = autoAccept || await _askPermission(from, who);
      if (!ok) {
        req.response
          ..statusCode = HttpStatus.forbidden
          ..close();
        return;
      }
      if (from.isNotEmpty) {
        trusted.add(from);
        await _prefs.setStringList('connectTrusted', trusted.toList());
      }
    }
    _rememberName(from, who);
    final ws = await WebSocketTransformer.upgrade(req);
    ws.pingInterval = const Duration(seconds: 5);
    _clients.add(ws);
    _clientIds[ws] = from;
    notifyListeners();
    ws.add(jsonEncode({'t': 'hello', 'name': deviceName}));
    ws.add(jsonEncode(player.snapshot()));
    ws.listen(
      (data) {
        final m = parseMessage(data);
        if (m == null) return;
        if (m['t'] == 'resolved') {
          _resolving.remove(m['rid'])?.complete(m);
          return;
        }
        if (m['t'] == 'profile') {
          _onPerson(m['name'], known: known);
          return;
        }
        _onCommand(m);
      },
      onDone: () {
        _clients.remove(ws);
        _clientIds.remove(ws);
        notifyListeners();
      },
      cancelOnError: true,
    );
  }

  /// Entrada con código. Sin 'code': ¿ya tiene permiso? Si no, se muestra uno
  /// en pantalla. Con 'code': si es el que se ve, se le da el permiso.
  Future<void> _onCode(HttpRequest req) async {
    final res = req.response..headers.contentType = ContentType.json;
    try {
      if (req.method != 'POST' || req.contentLength > 4096) {
        throw const FormatException();
      }
      final m = jsonDecode(await utf8.decodeStream(req)) as Map;
      final id = '${m['id'] ?? ''}';
      final name = '${m['name'] ?? ''}';
      final code = m['code'];
      Map<String, Object?> out;
      if (codeOk(id, m['tk'] as String?)) {
        out = {'ok': true};
      } else if (code != null) {
        if (_codes.verify(id, '$code')) {
          final t = _issued[id] = PairCodes.newToken();
          _saveTokens();
          _rememberName(id, name);
          trust(id);
          out = {'ok': true, 'tk': t};
        } else {
          out = {'ok': false, 'wait': _codes.locked};
        }
        _showCode();
      } else {
        out = {'ok': false, 'wait': _codes.request(id, name) == null};
        _showCode();
      }
      res.write(jsonEncode(out));
    } catch (_) {
      res.statusCode = HttpStatus.badRequest;
    }
    await res.close();
  }

  void _showCode() {
    final a = _codes.active;
    showCode.value = a;
    _codeTimer?.cancel();
    if (a != null) {
      _codeTimer = Timer(
        a.until.difference(DateTime.now()) + const Duration(seconds: 1),
        _showCode,
      );
    }
  }

  /// La persona cerró el aviso del código sin dejar entrar a nadie.
  void hideCode() {
    _codes.cancel();
    _showCode();
  }

  final Map<Object?, Completer<Map<String, dynamic>>> _resolving = {};
  var _rid = 0;

  /// Pide al celular que controla este equipo la dirección del audio.
  /// Están en la misma casa (misma IP pública), así que sirve aquí: es el
  /// respaldo cuando YouTube frena a la TV pero no al celular.
  Future<AudioSource?> resolveViaController(
    String id,
    AudioQuality quality,
  ) async {
    if (_clients.isEmpty) return _resolveViaLan(id, quality);
    final rid = ++_rid;
    final c = _resolving[rid] = Completer();
    final msg = jsonEncode({
      't': 'resolve',
      'id': id,
      'q': quality.name,
      'rid': rid,
    });
    for (final ws in _clients) {
      ws.add(msg);
    }
    try {
      final m = await c.future.timeout(const Duration(seconds: 20));
      final url = m['url'] as String?;
      if (url == null) {
        Diag.log('Connect: el celular tampoco pudo: ${m['err']}');
        return null;
      }
      Diag.log('Connect: audio resuelto por el celular');
      return AudioSource(
        Uri.parse(url),
        (m['h'] as Map? ?? const {}).map((k, v) => MapEntry('$k', '$v')),
      );
    } catch (_) {
      return _resolveViaLan(id, quality);
    } finally {
      _resolving.remove(rid);
    }
  }

  /// Sin celular conectado: se pregunta a los otros Sonora de la casa
  /// (celulares, tablet, PC) por HTTP.
  Future<AudioSource?> _resolveViaLan(String id, AudioQuality quality) async {
    final list = visibleDevices
        .where((d) => d.build > 0 && d.form != 'tv')
        .toList();
    for (final d in list) {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 3);
      try {
        final req = await client.getUrl(
          Uri(
            scheme: 'http',
            host: d.address.address,
            port: d.port,
            path: '/resolve',
            queryParameters: {'id': id, 'q': quality.name},
          ),
        );
        final res = await req.close().timeout(const Duration(seconds: 20));
        final m = jsonDecode(await utf8.decodeStream(res));
        if (res.statusCode == 200 && m is Map && m['url'] is String) {
          Diag.log('Connect: audio resuelto por ${d.name}');
          return AudioSource(
            Uri.parse(m['url'] as String),
            (m['h'] as Map? ?? const {}).map((k, v) => MapEntry('$k', '$v')),
          );
        }
        Diag.log('Connect: ${d.name} tampoco pudo (${res.statusCode})');
      } catch (_) {
      } finally {
        client.close(force: true);
      }
    }
    return null;
  }

  /// Pregunta al dueño de este equipo (diálogo de 30 s). [purpose]:
  /// 'control' (controlar la música) o 'sync' (vincular y compartir datos).
  Future<bool> askPermission(
    String id,
    String name, {
    String purpose = 'control',
  }) => _askPermission(id, name, purpose: purpose);

  Future<bool> _askPermission(
    String id,
    String name, {
    String purpose = 'control',
  }) async {
    if (pending.value != null) return false; // ya hay otro pedido abierto
    final r = ConnectRequest(id, name, purpose);
    pending.value = r;
    final t = Timer(const Duration(seconds: 30), () => r.reply(false));
    final ok = await r.answer.future;
    t.cancel();
    if (pending.value == r) pending.value = null;
    return ok;
  }

  List<Track> _tracks(Object? raw) => (raw as List)
      .map((e) => Track.fromJson(e as Map<String, dynamic>))
      .toList();

  /// Alguien se conectó con su celular: la TV entra con su perfil. Si ya hay
  /// música sonando no se corta ni se cambia la sesión de quien escucha.
  void _onPerson(Object? name, {required bool known}) {
    final lib = player.library;
    if (name is! String || DeviceInfo.form != DeviceForm.tv) return;
    if (player.playing && lib.current != null) return;
    // Un perfil con PIN solo se abre desde un equipo que ya tenía permiso.
    if (!known && (lib.personNamed(name)?.hasPin ?? false)) return;
    lib.switchToPerson(name);
  }

  /// Le cuenta al equipo controlado quién está usando este.
  void _sendPerson(WebSocket ws) {
    final who = player.library.current;
    if (who == null || player.library.isGuest(who)) return;
    ws.add(jsonEncode({'t': 'profile', 'name': who.name}));
  }

  Future<void> _onCommand(Map<String, dynamic> m) async {
    // Si este equipo controlaba otro, recibir el control tiene prioridad.
    if (player.isRemote) await player.detachRemote(resumeHere: false);
    switch (m['t']) {
      case 'load':
        // Lo que manda alguien desde su celular cuenta en su perfil.
        final who = m['profile'] as String?;
        if (who != null) player.library.switchToPerson(who);
        await player.playList(
          _tracks(m['queue']),
          start: (m['index'] as num).toInt(),
          startAt: Duration(milliseconds: (m['pos'] as num).toInt()),
          autoplay: m['play'] as bool? ?? true,
        );
      case 'update':
        onUpdateRequest?.call();
      case 'queue':
        player.replaceQueue(_tracks(m['queue']), (m['index'] as num).toInt());
      case 'cmd':
        final v = m['v'];
        switch (m['c']) {
          case 'toggle':
            await player.togglePlay();
          case 'play':
            await player.play();
          case 'pause':
            await player.pause();
          case 'next':
            await player.next();
          case 'prev':
            await player.previous();
          case 'seek':
            await player.seek(Duration(milliseconds: (v as num).toInt()));
          case 'volume':
            await player.setVolume((v as num).toDouble());
          case 'jump':
            await player.jumpTo((v as num).toInt());
          case 'shuffle':
            player.toggleShuffle();
          case 'repeat':
            player.cycleRepeat();
        }
    }
  }

  void _pushStateIfChanged() => _pushState();

  void _pushState({bool force = false}) {
    if (_clients.isEmpty || player.isRemote) return;
    final snap = player.snapshot();
    // Sin la posición, para no enviar en cada fotograma.
    final key = jsonEncode({...snap, 'pos': 0});
    if (!force && key == _lastSent) return;
    _lastSent = key;
    final msg = jsonEncode(snap);
    for (final c in _clients) {
      c.add(msg);
    }
  }

  // ---------- Controlador ----------

  Future<WebSocket> _open(RemoteDevice d, Duration timeout) async {
    final uri = Uri(
      scheme: 'ws',
      host: d.address.address,
      port: d.port,
      path: '/ws',
      queryParameters: {
        'id': deviceId,
        'name': deviceName,
        'tk': ?_tokens[d.id],
      },
    );
    try {
      return await WebSocket.connect(uri.toString()).timeout(timeout);
    } on WebSocketException {
      throw Exception('en ${d.name} no aceptaron (o el aviso venció)');
    } on TimeoutException {
      throw Exception(
        '${d.name} no respondió. Revisá que Sonora esté abierta allí',
      );
    } on SocketException {
      throw Exception('no se llegó a ${d.name}. ¿Están en la misma Wi-Fi?');
    }
  }

  void _listen(RemoteDevice d, _WsLink link) {
    link.ws.pingInterval = const Duration(seconds: 5);
    link.ws.listen(
      (data) {
        final m = parseMessage(data);
        if (m == null) return;
        if (m['t'] == 'state' && player.remote == link) {
          player.applyRemoteState(m);
        } else if (m['t'] == 'resolve') {
          unawaited(_answerResolve(link.ws, m));
        }
      },
      onDone: () => _reconnect(d, link),
      cancelOnError: true,
    );
  }

  Future<void> _answerResolve(WebSocket ws, Map<String, dynamic> m) async {
    try {
      final q = AudioQuality.values.asNameMap()[m['q']] ?? AudioQuality.high;
      final a = await player.source.rawAudioUrl(m['id'] as String, q);
      ws.add(
        jsonEncode({
          't': 'resolved',
          'rid': m['rid'],
          'url': a.url.toString(),
          'h': a.headers,
        }),
      );
    } catch (e) {
      ws.add(jsonEncode({'t': 'resolved', 'rid': m['rid'], 'err': '$e'}));
    }
  }

  /// Si se corta la conexión (Wi-Fi inestable), reintenta 3 veces con
  /// espera creciente antes de soltar el control.
  Future<void> _reconnect(RemoteDevice d, _WsLink old) async {
    if (player.remote != old) return; // se desconectó a propósito
    for (var i = 0; i < 3; i++) {
      await Future<void>.delayed(
        NetRetry.delayFor(i, base: const Duration(seconds: 1)),
      );
      if (player.remote != old) return;
      try {
        final dev = devices[d.id] ?? d;
        // ignore: close_sinks
        final ws = await _open(dev, const Duration(seconds: 6));
        final link = _WsLink(d.name, ws);
        _listen(dev, link);
        player.swapRemoteLink(link);
        Diag.log('Connect: reconectado con ${d.name}');
        return;
      } catch (_) {}
    }
    Diag.log('Connect: se perdió la conexión con ${d.name}');
    if (player.remote == old) player.detachRemote(resumeHere: false);
  }

  Future<Map> _askCode(RemoteDevice d, Map<String, Object?> extra) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final req = await client.postUrl(
        Uri(
          scheme: 'http',
          host: d.address.address,
          port: d.port,
          path: '/code',
        ),
      );
      final body = utf8.encode(
        jsonEncode({'id': deviceId, 'name': deviceName, ...extra}),
      );
      req.contentLength = body.length;
      req.add(body);
      final res = await req.close().timeout(const Duration(seconds: 8));
      final m = jsonDecode(await utf8.decodeStream(res)) as Map;
      if (m['wait'] == true) {
        throw Exception(
          '${d.name} está esperando. Probá de nuevo en unos minutos',
        );
      }
      return m;
    } finally {
      client.close(force: true);
    }
  }

  /// ¿Hay que escribir un código para entrar a [d]? Si es así, [d] ya lo está
  /// mostrando.
  Future<bool> needsCode(RemoteDevice d) async =>
      d.code && (await _askCode(d, {'tk': ?_tokens[d.id]}))['ok'] != true;

  /// Envía el código escrito. Falso si no es el que muestra [d].
  Future<bool> sendCode(RemoteDevice d, String code) async {
    final m = await _askCode(d, {'code': code.replaceAll(RegExp(r'\D'), '')});
    final t = m['tk'];
    if (m['ok'] != true || t is! String) return false;
    _tokens[d.id] = t;
    _saveTokens();
    return true;
  }

  Future<void> connectTo(RemoteDevice d) async {
    connectingTo = d.id;
    notifyListeners();
    try {
      // Hasta 35 s: el otro equipo puede estar preguntando si acepta.
      // ignore: close_sinks
      final ws = await _open(d, const Duration(seconds: 35));
      final link = _WsLink(d.name, ws);
      _listen(d, link);
      _sendPerson(ws);
      await player.attachRemote(link);
    } finally {
      connectingTo = null;
      notifyListeners();
    }
  }

  Future<void> disconnect() => player.detachRemote();

  /// Pide a [d] que se actualice (solo equipos con v1.20 o más nueva).
  Future<void> askUpdate(RemoteDevice d) async {
    // ignore: close_sinks
    final ws = await _open(d, const Duration(seconds: 35));
    ws.add(jsonEncode({'t': 'update'}));
    await Future<void>.delayed(const Duration(milliseconds: 500));
    await ws.close();
  }

  /// Cierra los puertos y avisa a los equipos conectados.
  Future<void> close() async {
    if (_disposed) return;
    player.removeListener(_pushStateIfChanged);
    Scheduler.instance
      ..remove(_announceTask)
      ..remove(_keepTask);
    _codeTimer?.cancel();
    _stateTimer?.cancel();
    _disposed = true;
    _udp?.close();
    for (final ws in _clientIds.keys.toList()) {
      unawaited(ws.close(WebSocketStatus.goingAway).catchError((_) {}));
    }
    final s = _server;
    _server = null;
    await s?.close(force: true);
  }

  @override
  void dispose() {
    unawaited(close());
    super.dispose();
  }
}

/// Pedido de otro equipo para controlar este.
class ConnectRequest {
  ConnectRequest(this.id, this.name, [this.purpose = 'control']);
  final String id;
  final String name;
  final String purpose;
  final Completer<bool> answer = Completer();

  void reply(bool ok) {
    if (!answer.isCompleted) answer.complete(ok);
  }
}
