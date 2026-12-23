import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../connect_service.dart' show ConnectService;
import '../diag.dart';
import '../player_controller.dart';
import 'cast_discovery.dart';
import 'cast_link.dart';

/// Chromecast y Google TV de la red (plan 2 · 07.21): los busca al abrir la
/// lista de dispositivos y les envía la música, sin instalar nada en la TV.
class CastService extends ChangeNotifier {
  CastService(this.player) {
    player.addListener(_onPlayer);
  }

  final PlayerController player;
  final Map<String, CastDevice> _found = {};
  bool searching = false;
  bool _disposed = false;

  /// Equipo al que se está conectando (su id).
  String? connectingTo;

  List<CastDevice> get devices =>
      _found.values.toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  /// Chromecast donde suena la música ahora.
  CastDevice? get connected => switch (player.remote) {
    final CastLink l => l.device,
    _ => null,
  };

  CastDevice? _was;
  void _onPlayer() {
    final c = connected;
    if (c == _was) return;
    _was = c;
    _changed();
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @visibleForTesting
  void add(CastDevice d) {
    // El mismo equipo encontrado por las dos vías: vale el de mDNS, que trae
    // el nombre y el puerto correctos.
    _found.removeWhere(
      (k, o) => k != d.id && o.host == d.host && o.port == d.port,
    );
    _found[d.id] = d;
    _changed();
  }

  /// Busca en la red. Con [deep], o si no aparece nadie, prueba además cada
  /// dirección (hay routers que bloquean los avisos).
  Future<void> search({bool deep = false}) async {
    if (searching || kIsWeb) return;
    searching = true;
    _changed();
    try {
      final ips = [
        for (final i in await NetworkInterface.list(
          type: InternetAddressType.IPv4,
        ))
          for (final a in i.addresses)
            if (!a.isLoopback && ConnectService.isLocalAddress(a)) a.address,
      ];
      final seen = <String>{};
      void onFound(CastDevice d) {
        // Una TV con Google Cast no se ofrece a sí misma.
        if (ips.contains(d.host)) return;
        if (seen.contains('${d.host}:${d.port}')) return;
        seen.add('${d.host}:${d.port}');
        add(d);
      }

      await CastDiscovery.mdns(ips, onFound);
      if (deep || seen.isEmpty) await CastDiscovery.scan(ips, onFound);
      _found.removeWhere(
        (_, d) =>
            !seen.contains('${d.host}:${d.port}') && d.id != connected?.id,
      );
      Diag.log('Cast: ${seen.length} equipo(s) en la red');
    } catch (e) {
      Diag.log('Cast: no se pudo buscar ($e)');
    } finally {
      searching = false;
      _changed();
    }
  }

  /// Agrega el Chromecast que hay en [ip]. Falso si no hay ninguno.
  Future<bool> addByIp(String ip) async {
    final a = InternetAddress.tryParse(ip.trim());
    if (a == null || !ConnectService.isLocalAddress(a)) return false;
    final d = await CastDiscovery.probe(a.address);
    if (d != null) add(d);
    return d != null;
  }

  Future<void> connectTo(CastDevice d) async {
    if (connectingTo != null) return;
    connectingTo = d.id;
    _changed();
    try {
      final link = await CastLink.open(d, player);
      await player.attachRemote(link);
      link.attached();
      if (link.isClosed) {
        await player.detachRemote(resumeHere: false);
        throw Exception('${d.name} cortó la conexión');
      }
    } on SocketException {
      throw Exception('no se llegó a ${d.name}. ¿Está encendido?');
    } on HandshakeException {
      throw Exception('${d.name} no aceptó la conexión');
    } finally {
      connectingTo = null;
      _changed();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    player.removeListener(_onPlayer);
    super.dispose();
  }
}
