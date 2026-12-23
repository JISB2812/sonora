import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Protocolo de Google Cast (CASTV2), escrito a mano para no sumar un paquete:
/// mensajes protobuf con el largo delante (4 bytes, big endian) sobre TLS.
abstract final class CastNs {
  static const connection = 'urn:x-cast:com.google.cast.tp.connection';
  static const heartbeat = 'urn:x-cast:com.google.cast.tp.heartbeat';
  static const receiver = 'urn:x-cast:com.google.cast.receiver';
  static const media = 'urn:x-cast:com.google.cast.media';
}

/// Receptor de Google que ya traen todos los Chromecast: reproduce una
/// dirección y muestra título, artista y portada.
const kDefaultReceiver = 'CC1AD845';
const kCastPort = 8009;
const kPlatformReceiver = 'receiver-0';

class CastMessage {
  const CastMessage(this.source, this.destination, this.namespace, this.body);
  final String source;
  final String destination;
  final String namespace;

  /// JSON del mensaje (los binarios, que Sonora no usa, llegan vacíos).
  final String body;

  Map<String, dynamic> get json {
    try {
      final m = jsonDecode(body);
      if (m is Map<String, dynamic>) return m;
    } catch (_) {}
    return const {};
  }

  Uint8List encode() {
    final b = BytesBuilder();
    void varint(int v) {
      while (v > 0x7f) {
        b.addByte((v & 0x7f) | 0x80);
        v >>= 7;
      }
      b.addByte(v);
    }

    void text(int field, String s) {
      final d = utf8.encode(s);
      varint(field << 3 | 2);
      varint(d.length);
      b.add(d);
    }

    // 1: versión del protocolo (0). 5: tipo de contenido (0 = texto).
    b.add(const [0x08, 0x00]);
    text(2, source);
    text(3, destination);
    text(4, namespace);
    b.add(const [0x28, 0x00]);
    text(6, body);
    final msg = b.takeBytes();
    final out = Uint8List(msg.length + 4);
    ByteData.sublistView(out).setUint32(0, msg.length);
    out.setRange(4, out.length, msg);
    return out;
  }

  /// Lee un mensaje (sin los 4 bytes del largo).
  static CastMessage decode(Uint8List d) {
    var i = 0;
    int varint() {
      var r = 0, shift = 0;
      while (true) {
        if (i >= d.length || shift > 56) {
          throw const FormatException('mensaje de Cast cortado');
        }
        final x = d[i++];
        r |= (x & 0x7f) << shift;
        if (x < 0x80) return r;
        shift += 7;
      }
    }

    final s = <int, String>{};
    while (i < d.length) {
      final tag = varint();
      switch (tag & 7) {
        case 0:
          varint();
        case 2:
          final n = varint();
          if (n < 0 || i + n > d.length) {
            throw const FormatException('mensaje de Cast cortado');
          }
          s[tag >> 3] = utf8.decode(
            Uint8List.sublistView(d, i, i + n),
            allowMalformed: true,
          );
          i += n;
        case 1:
          i += 8;
        case 5:
          i += 4;
        default:
          throw const FormatException('mensaje de Cast desconocido');
      }
    }
    return CastMessage(s[2] ?? '', s[3] ?? '', s[4] ?? '', s[6] ?? '');
  }
}

/// Junta los pedazos que llegan por la red en mensajes completos.
class CastFramer {
  static const maxBytes = 1024 * 1024;
  Uint8List _buf = Uint8List(0);

  List<CastMessage> add(List<int> chunk) {
    _buf = Uint8List.fromList([..._buf, ...chunk]);
    final out = <CastMessage>[];
    var i = 0;
    while (_buf.length - i >= 4) {
      final n = ByteData.sublistView(_buf, i).getUint32(0);
      if (n > maxBytes) throw const FormatException('mensaje de Cast enorme');
      if (_buf.length - i - 4 < n) break;
      out.add(
        CastMessage.decode(Uint8List.sublistView(_buf, i + 4, i + 4 + n)),
      );
      i += 4 + n;
    }
    _buf = Uint8List.fromList(Uint8List.sublistView(_buf, i));
    return out;
  }
}

/// Conexión con un Chromecast: envía, empareja respuestas y mantiene el latido.
class CastChannel {
  CastChannel._(this._socket) {
    _socket.listen(
      _onData,
      onError: (Object _) => _drop(),
      onDone: _drop,
      cancelOnError: true,
    );
    // Los envíos que fallan al cortarse la red avisan por acá.
    _socket.done.then((_) => _drop(), onError: (Object _) => _drop());
    _beat = Timer.periodic(beatEvery, (_) {
      if (_heard.elapsed > beatEvery * 3) return _drop();
      send(CastNs.heartbeat, kPlatformReceiver, {'type': 'PING'});
    });
  }

  static const beatEvery = Duration(seconds: 5);

  static Future<CastChannel> open(
    String host,
    int port, {
    Duration timeout = const Duration(seconds: 6),
  }) async {
    // ignore: close_sinks
    final s = await SecureSocket.connect(
      host,
      port,
      timeout: timeout,
      // Los Chromecast usan un certificado propio, no uno de internet.
      onBadCertificate: (_) => true,
    );
    return CastChannel._(s)..connect(kPlatformReceiver);
  }

  final SecureSocket _socket;
  final _framer = CastFramer();
  final _heard = Stopwatch()..start();
  late final Timer _beat;
  final _in = StreamController<CastMessage>.broadcast();
  final _waiting = <int, Completer<Map<String, dynamic>>>{};
  final _closed = Completer<void>();
  final String _me = 'sonora-${DateTime.now().microsecondsSinceEpoch}';
  int _req = 0;

  /// Dirección de este equipo vista desde el Chromecast (la de esa red).
  late final String localAddress = _socket.address.address;
  Stream<CastMessage> get messages => _in.stream;
  Future<void> get closed => _closed.future;
  bool get isOpen => !_closed.isCompleted;

  void connect(String destination) =>
      send(CastNs.connection, destination, {'type': 'CONNECT'});

  void send(String ns, String to, Map<String, Object?> m) {
    if (!isOpen) return;
    try {
      _socket.add(CastMessage(_me, to, ns, jsonEncode(m)).encode());
    } catch (_) {
      _drop();
    }
  }

  /// Envía y espera la respuesta con el mismo número de pedido.
  Future<Map<String, dynamic>> request(
    String ns,
    String to,
    Map<String, Object?> m, {
    Duration timeout = const Duration(seconds: 10),
  }) async {
    if (!isOpen) throw const SocketException('Chromecast desconectado');
    final id = ++_req;
    final c = _waiting[id] = Completer<Map<String, dynamic>>();
    send(ns, to, {...m, 'requestId': id});
    try {
      return await c.future.timeout(timeout);
    } finally {
      _waiting.remove(id);
    }
  }

  void _onData(List<int> d) {
    _heard.reset();
    final List<CastMessage> list;
    try {
      list = _framer.add(d);
    } catch (_) {
      return _drop();
    }
    for (final m in list) {
      final j = m.json;
      if (m.namespace == CastNs.heartbeat) {
        if (j['type'] == 'PING') send(m.namespace, m.source, {'type': 'PONG'});
        continue;
      }
      // Primero quien escucha y después quien pidió: así el estado ya está
      // al día cuando sigue el que esperaba la respuesta.
      if (!_in.isClosed) _in.add(m);
      final id = j['requestId'];
      if (id is int && id != 0) {
        final w = _waiting.remove(id);
        if (w != null && !w.isCompleted) w.complete(j);
      }
    }
  }

  void _drop() {
    if (_closed.isCompleted) return;
    _closed.complete();
    _beat.cancel();
    for (final w in _waiting.values.toList()) {
      if (!w.isCompleted) {
        w.completeError(const SocketException('Chromecast desconectado'));
      }
    }
    _waiting.clear();
    _socket.destroy();
    _in.close();
  }

  Future<void> close() async {
    if (!isOpen) return;
    send(CastNs.connection, kPlatformReceiver, {'type': 'CLOSE'});
    try {
      await _socket.flush().timeout(const Duration(seconds: 1));
    } catch (_) {}
    _drop();
  }
}
