import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'cast_protocol.dart';

class CastDevice {
  const CastDevice({
    required this.id,
    required this.name,
    required this.host,
    this.port = kCastPort,
    this.model = '',
    this.hasScreen = true,
  });
  final String id;
  final String name;
  final String host;
  final int port;
  final String model;

  /// Falso en los parlantes (Nest, Home) y grupos de parlantes.
  final bool hasScreen;
}

/// Encuentra los Chromecast de la red: pregunta por mDNS («¿quién es
/// _googlecast._tcp?») y, si el router lo bloquea, prueba el puerto 8009.
abstract final class CastDiscovery {
  static const _service = '_googlecast._tcp.local';
  static final _group = InternetAddress('224.0.0.251');
  static const _mdnsPort = 5353;

  /// Pregunta mDNS que pide la respuesta directo a este equipo: así no hace
  /// falta ocupar el puerto 5353, que en Windows suele estar en uso.
  static Uint8List query() {
    final b = BytesBuilder()..add(const [0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0]);
    for (final p in _service.split('.')) {
      b
        ..addByte(p.length)
        ..add(ascii.encode(p));
    }
    // Fin del nombre · tipo PTR (12) · clase IN con «respuesta directa».
    b.add(const [0, 0, 12, 0x80, 1]);
    return b.takeBytes();
  }

  /// Equipos de una respuesta mDNS. [from] se usa si no trae la dirección.
  static List<CastDevice> parse(Uint8List d, String from) {
    if (d.length < 12) return const [];
    final v = ByteData.sublistView(d);
    var i = 12;

    String name() {
      final parts = <String>[];
      var p = i;
      var jumped = false;
      // Tope de saltos: un paquete dañado podría apuntarse a sí mismo.
      for (var hops = 0; hops < 64; hops++) {
        final n = d[p];
        if (n == 0) {
          p++;
          break;
        }
        if (n & 0xC0 == 0xC0) {
          final to = (n & 0x3F) << 8 | d[p + 1];
          if (!jumped) i = p + 2;
          jumped = true;
          p = to;
          continue;
        }
        parts.add(
          utf8.decode(d.sublist(p + 1, p + 1 + n), allowMalformed: true),
        );
        p += n + 1;
      }
      if (!jumped) i = p;
      return parts.join('.');
    }

    final srv = <String, (int, String)>{};
    final txt = <String, Map<String, String>>{};
    final a = <String, String>{};
    try {
      for (var q = v.getUint16(4); q > 0; q--) {
        name();
        i += 4;
      }
      final n = v.getUint16(6) + v.getUint16(8) + v.getUint16(10);
      for (var r = 0; r < n; r++) {
        final owner = name();
        final type = v.getUint16(i);
        final len = v.getUint16(i + 8);
        i += 10;
        final end = i + len;
        switch (type) {
          case 1 when len == 4:
            a[owner.toLowerCase()] = d.sublist(i, end).join('.');
          case 16:
            final m = txt[owner] = {};
            for (var p = i; p < end;) {
              final l = d[p++];
              final s = utf8.decode(d.sublist(p, p + l), allowMalformed: true);
              final eq = s.indexOf('=');
              if (eq > 0) m[s.substring(0, eq)] = s.substring(eq + 1);
              p += l;
            }
          case 33:
            final port = v.getUint16(i + 4);
            i += 6;
            srv[owner] = (port, name().toLowerCase());
        }
        i = end;
      }
    } on RangeError {
      // Paquete cortado: vale lo que se pudo leer.
    }
    final out = <CastDevice>[];
    for (final MapEntry(key: owner, value: (port, target)) in srv.entries) {
      if (!owner.toLowerCase().endsWith(_service)) continue;
      final t = txt[owner] ?? const {};
      final host = a[target] ?? from;
      final caps = int.tryParse(t['ca'] ?? '');
      out.add(
        CastDevice(
          id: t['id'] ?? '$host:$port',
          name: t['fn'] ?? 'Chromecast ($host)',
          host: host,
          port: port,
          model: t['md'] ?? '',
          hasScreen: caps == null || caps & 1 == 1,
        ),
      );
    }
    return out;
  }

  /// Pregunta por cada red de este equipo durante [wait].
  static Future<void> mdns(
    List<String> myIps,
    void Function(CastDevice) onFound, {
    Duration wait = const Duration(seconds: 3),
  }) async {
    final socks = <RawDatagramSocket>[];
    for (final ip in myIps) {
      try {
        final s = await RawDatagramSocket.bind(InternetAddress(ip), 0);
        socks.add(s);
        s.multicastHops = 4;
        s.setRawOption(
          RawSocketOption(
            RawSocketOption.levelIPv4,
            RawSocketOption.IPv4MulticastInterface,
            InternetAddress(ip).rawAddress,
          ),
        );
        s.listen((e) {
          if (e != RawSocketEvent.read) return;
          final d = s.receive();
          if (d != null) parse(d.data, d.address.address).forEach(onFound);
        }, onError: (Object _) {});
      } catch (_) {}
    }
    // Dos veces: el Wi-Fi pierde avisos.
    for (var k = 0; k < 2; k++) {
      for (final s in socks) {
        try {
          s.send(query(), _group, _mdnsPort);
        } catch (_) {}
      }
      await Future<void>.delayed(wait ~/ 2);
    }
    for (final s in socks) {
      s.close();
    }
  }

  /// Prueba el puerto de Cast en toda la red (de a 48 direcciones).
  static Future<void> scan(
    List<String> myIps,
    void Function(CastDevice) onFound,
  ) async {
    final hosts = {
      for (final ip in myIps)
        for (var i = 1; i < 255; i++)
          '${ip.substring(0, ip.lastIndexOf('.'))}.$i',
    }.difference(myIps.toSet()).toList();
    for (var k = 0; k < hosts.length; k += 48) {
      await Future.wait([
        for (final h in hosts.skip(k).take(48))
          probe(h, timeout: const Duration(milliseconds: 700)).then((d) {
            if (d != null) onFound(d);
          }),
      ]);
    }
  }

  /// El Chromecast que hay en esa dirección, o null.
  static Future<CastDevice?> probe(
    String host, {
    Duration timeout = const Duration(seconds: 3),
  }) async {
    try {
      (await Socket.connect(host, kCastPort, timeout: timeout)).destroy();
    } catch (_) {
      return null;
    }
    // El nombre que le puso la persona («TV del living»).
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 2);
    try {
      final req = await c.getUrl(
        Uri.parse('http://$host:8008/setup/eureka_info?params=name'),
      );
      final res = await req.close().timeout(const Duration(seconds: 3));
      final m = jsonDecode(await utf8.decodeStream(res));
      if (m is Map && m['name'] is String) {
        return CastDevice(
          id: _id(m['ssdp_udn']) ?? '$host:$kCastPort',
          name: m['name'] as String,
          host: host,
        );
      }
    } catch (_) {
    } finally {
      c.close(force: true);
    }
    return CastDevice(
      id: '$host:$kCastPort',
      name: 'Chromecast ($host)',
      host: host,
    );
  }

  /// El identificador con el mismo formato que en mDNS (sin guiones).
  static String? _id(Object? udn) =>
      udn is String && udn.isNotEmpty ? udn.replaceAll('-', '') : null;
}
