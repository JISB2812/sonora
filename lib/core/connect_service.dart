import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';
import 'platform.dart';
import 'player_controller.dart';

const _discoveryPort = 47812;
const _proto = 1;

class RemoteDevice {
  RemoteDevice(this.id, this.name, this.address, this.port, this.kind);
  final String id;
  String name;
  InternetAddress address;
  int port;
  final String kind; // android | windows
  DateTime lastSeen = DateTime.now();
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
  late String deviceId;
  late String deviceName;
  late SharedPreferences _prefs;
  HttpServer? _server;
  RawDatagramSocket? _udp;
  Timer? _announce;
  Timer? _stateTimer;
  String? _lastSent;
  String? connectingTo;

  List<RemoteDevice> get visibleDevices =>
      devices.values.toList()..sort((a, b) => a.name.compareTo(b.name));

  int get controllers => _clients.length;

  Future<void> start() async {
    _prefs = await SharedPreferences.getInstance();
    deviceId =
        _prefs.getString('deviceId') ??
        List.generate(8, (_) => Random().nextInt(16).toRadixString(16)).join();
    await _prefs.setString('deviceId', deviceId);
    deviceName = _prefs.getString('deviceName') ?? _defaultName();

    try {
      await acquireMulticastLock();
      _server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
      _server!.listen(_onRequest);

      _udp = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        _discoveryPort,
        reuseAddress: true,
      );
      _udp!.broadcastEnabled = true;
      _udp!.listen((e) {
        if (e == RawSocketEvent.read) _onDatagram(_udp!.receive());
      });
      _announce = Timer.periodic(
        const Duration(seconds: 3),
        (_) => _sendAnnounce(),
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

  String _defaultName() {
    if (Platform.isWindows) return 'PC ${Platform.localHostname}';
    return 'Android ${deviceId.substring(0, 4).toUpperCase()}';
  }

  Future<void> rename(String name) async {
    deviceName = name.trim().isEmpty ? _defaultName() : name.trim();
    await _prefs.setString('deviceName', deviceName);
    _sendAnnounce();
    notifyListeners();
  }

  // ---------- Descubrimiento ----------

  void _sendAnnounce() {
    final udp = _udp;
    final server = _server;
    if (udp == null || server == null) return;
    final msg = utf8.encode(
      jsonEncode({
        'app': 'sonora',
        'v': _proto,
        'id': deviceId,
        'name': deviceName,
        'port': server.port,
        'kind': Platform.operatingSystem,
      }),
    );
    try {
      udp.send(msg, InternetAddress('255.255.255.255'), _discoveryPort);
    } catch (_) {}
    // Caducar equipos que ya no anuncian.
    final before = devices.length;
    devices.removeWhere(
      (_, d) => DateTime.now().difference(d.lastSeen).inSeconds > 10,
    );
    if (devices.length != before) notifyListeners();
  }

  void _onDatagram(Datagram? d) {
    if (d == null) return;
    try {
      final m = jsonDecode(utf8.decode(d.data)) as Map<String, dynamic>;
      if (m['app'] != 'sonora' || m['v'] != _proto || m['id'] == deviceId)
        return;
      final id = m['id'] as String;
      final existing = devices[id];
      if (existing != null) {
        existing
          ..name = m['name'] as String
          ..address = d.address
          ..port = (m['port'] as num).toInt()
          ..lastSeen = DateTime.now();
      } else {
        devices[id] = RemoteDevice(
          id,
          m['name'] as String,
          d.address,
          (m['port'] as num).toInt(),
          m['kind'] as String? ?? '',
        );
        notifyListeners();
      }
    } catch (_) {}
  }

  // ---------- Receptor ----------

  Future<void> _onRequest(HttpRequest req) async {
    if (req.uri.path != '/ws' || !WebSocketTransformer.isUpgradeRequest(req)) {
      req.response
        ..statusCode = HttpStatus.notFound
        ..close();
      return;
    }
    final ws = await WebSocketTransformer.upgrade(req);
    ws.pingInterval = const Duration(seconds: 5);
    _clients.add(ws);
    notifyListeners();
    ws.add(jsonEncode({'t': 'hello', 'name': deviceName}));
    ws.add(jsonEncode(player.snapshot()));
    ws.listen(
      (data) => _onCommand(jsonDecode(data as String) as Map<String, dynamic>),
      onDone: () {
        _clients.remove(ws);
        notifyListeners();
      },
      cancelOnError: true,
    );
  }

  List<Track> _tracks(Object? raw) => (raw as List)
      .map((e) => Track.fromJson(e as Map<String, dynamic>))
      .toList();

  Future<void> _onCommand(Map<String, dynamic> m) async {
    // Si este equipo controlaba otro, recibir el control tiene prioridad.
    if (player.isRemote) await player.detachRemote(resumeHere: false);
    switch (m['t']) {
      case 'load':
        await player.playList(
          _tracks(m['queue']),
          start: (m['index'] as num).toInt(),
          startAt: Duration(milliseconds: (m['pos'] as num).toInt()),
          autoplay: m['play'] as bool? ?? true,
        );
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

  Future<void> connectTo(RemoteDevice d) async {
    connectingTo = d.id;
    notifyListeners();
    try {
      final ws = await WebSocket.connect(
        'ws://${d.address.address}:${d.port}/ws',
      ).timeout(const Duration(seconds: 5));
      ws.pingInterval = const Duration(seconds: 5);
      final link = _WsLink(d.name, ws);
      ws.listen(
        (data) {
          final m = jsonDecode(data as String) as Map<String, dynamic>;
          if (m['t'] == 'state' && player.remote == link)
            player.applyRemoteState(m);
        },
        onDone: () {
          if (player.remote == link) player.detachRemote(resumeHere: false);
        },
        cancelOnError: true,
      );
      await player.attachRemote(link);
    } finally {
      connectingTo = null;
      notifyListeners();
    }
  }

  Future<void> disconnect() => player.detachRemote();

  @override
  void dispose() {
    player.removeListener(_pushStateIfChanged);
    _announce?.cancel();
    _stateTimer?.cancel();
    _udp?.close();
    _server?.close(force: true);
    super.dispose();
  }
}
