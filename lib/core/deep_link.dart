import 'music_source.dart';

/// Qué pide un enlace abierto con Sonora (plan 2 · 07.39 y 01.50).
enum LinkKind { play, search, tab, paraAhora, favorites, importList }

/// Enlace entrante ya interpretado.
///
/// Admite `sonora://play/<id>`, `sonora://search?q=…`, `sonora://tab/<n>`
/// (inicio, buscar, biblioteca, radio, ajustes), `sonora://parahora`,
/// `sonora://favoritos` y enlaces de YouTube / YouTube Music (canción o lista).
class DeepLink {
  const DeepLink(this.kind, [this.arg]);
  final LinkKind kind;
  final String? arg;

  static const tabs = ['inicio', 'buscar', 'biblioteca', 'radio', 'ajustes'];

  static final _id = RegExp(r'^[A-Za-z0-9_-]{11}$');
  static final _list = RegExp(r'^[A-Za-z0-9_-]{10,64}$');

  static DeepLink? parse(Uri u) {
    if (u.scheme == 'sonora') {
      // sonora://play/ID → host 'play', path '/ID'.
      final seg = [u.host, ...u.pathSegments].where((s) => s.isNotEmpty);
      final head = seg.firstOrNull?.toLowerCase();
      final rest = seg.skip(1).firstOrNull;
      switch (head) {
        case 'play':
          final id = rest ?? u.queryParameters['v'];
          return id != null && _id.hasMatch(id)
              ? DeepLink(LinkKind.play, id)
              : null;
        case 'search':
          final q = (u.queryParameters['q'] ?? rest ?? '').trim();
          return DeepLink(LinkKind.search, q.isEmpty ? null : q);
        case 'tab':
          final i = tabs.indexOf((rest ?? '').toLowerCase());
          return i < 0 ? null : DeepLink(LinkKind.tab, '$i');
        case 'parahora':
          return const DeepLink(LinkKind.paraAhora);
        case 'favoritos':
          return const DeepLink(LinkKind.favorites);
      }
      return null;
    }
    if (u.scheme != 'https' && u.scheme != 'http') return null;
    final id = MusicSource.videoIdFromLink(u);
    if (id != null) return DeepLink(LinkKind.play, id);
    final list = playlistIdFromLink(u);
    if (list != null) return DeepLink(LinkKind.importList, list);
    return null;
  }

  /// Id de una lista pública de YouTube / YouTube Music (`?list=PL…`).
  static String? playlistIdFromLink(Uri u) {
    final host = u.host.toLowerCase();
    if (!host.endsWith('youtube.com')) return null;
    final l = u.queryParameters['list'];
    if (l == null || !_list.hasMatch(l)) return null;
    // RD… = mix automático (cambia cada vez): no es una lista importable.
    if (l.startsWith('RD')) return null;
    return l;
  }
}
