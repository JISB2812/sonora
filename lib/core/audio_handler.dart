import 'dart:async';

import 'package:audio_service/audio_service.dart';

import 'android_extras.dart';
import 'library.dart';
import 'models.dart';
import 'music_source.dart';
import 'player_controller.dart';

/// Puente con audio_service: notificación, pantalla de bloqueo,
/// reproducción en segundo plano y Android Auto (navegar y buscar).
class SonoraAudioHandler extends BaseAudioHandler with SeekHandler {
  SonoraAudioHandler(this.c, this.library, this.source) {
    c.addListener(_sync);
  }

  final PlayerController c;
  final Library library;
  final MusicSource source;
  String? _lastId;
  bool _lastPlaying = false;
  bool _lastLoading = false;
  int _lastSec = -1;

  Timer? _linger;

  /// Lo que se le dice a Android. Entre canción y canción el motor avisa
  /// «no suena» un instante: si se lo contáramos, Android saca a Sonora del
  /// primer plano y con la pantalla apagada la siguiente no arranca. Se
  /// espera [_grace] antes de creerlo, salvo que la persona haya pausado.
  static const _grace = Duration(seconds: 3);
  bool _shownPlaying() {
    if (c.active) {
      _linger?.cancel();
      _linger = null;
      return true;
    }
    if (!_lastPlaying || !c.wantsPlay || c.current == null) {
      _linger?.cancel();
      _linger = null;
      return false;
    }
    _linger ??= Timer(_grace, () {
      _linger = null;
      if (!c.active) {
        _lastPlaying = false;
        _lastSec = -1;
        _sync();
      }
    });
    return true;
  }

  void _sync() {
    final t = c.current;
    if (t != null &&
        (t.id != _lastId || mediaItem.value?.duration != c.duration)) {
      _lastId = t.id;
      mediaItem.add(
        MediaItem(
          id: t.id,
          title: t.title,
          artist: t.artist,
          duration: c.duration,
          artUri: Uri.parse(t.thumb),
        ),
      );
    }
    final sec = c.position.inSeconds;
    final busy = c.loading || c.buffering;
    final playing = _shownPlaying();
    if (playing == _lastPlaying && busy == _lastLoading && sec == _lastSec) {
      return;
    }
    _lastPlaying = playing;
    _lastLoading = busy;
    _lastSec = sec;
    playbackState.add(
      PlaybackState(
        controls: [
          MediaControl.skipToPrevious,
          playing ? MediaControl.pause : MediaControl.play,
          MediaControl.skipToNext,
        ],
        systemActions: const {
          MediaAction.seek,
          MediaAction.playFromMediaId,
          MediaAction.playFromSearch,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: t == null
            ? AudioProcessingState.idle
            : busy
            ? AudioProcessingState.loading
            : AudioProcessingState.ready,
        playing: playing,
        updatePosition: c.position,
      ),
    );
  }

  @override
  Future<void> play() => c.play();
  @override
  Future<void> pause() => c.pause();
  @override
  Future<void> stop() => c.stop();
  @override
  Future<void> seek(Duration position) => c.seek(position);
  @override
  Future<void> skipToNext() => c.next();
  @override
  Future<void> skipToPrevious() => c.previous();

  // --- Android Auto: carpetas y canciones ---

  @override
  Future<List<MediaItem>> getChildren(
    String parentMediaId, [
    Map<String, dynamic>? options,
  ]) async => AutoBrowser(library).children(parentMediaId);

  @override
  Future<MediaItem?> getMediaItem(String mediaId) async {
    final (list, i) = AutoBrowser(library).resolve(mediaId);
    return i < 0 ? null : AutoBrowser.item(list[i], mediaId);
  }

  @override
  Future<void> playFromMediaId(
    String mediaId, [
    Map<String, dynamic>? extras,
  ]) async {
    if (mediaId.startsWith('search|')) {
      final i = _lastSearch.indexWhere((t) => 'search|${t.id}' == mediaId);
      if (i >= 0) await c.playList(List.of(_lastSearch), start: i);
      return;
    }
    final (list, i) = AutoBrowser(library).resolve(mediaId);
    if (i >= 0) await c.playList(List.of(list), start: i);
  }

  final List<Track> _lastSearch = [];

  @override
  Future<List<MediaItem>> search(
    String query, [
    Map<String, dynamic>? extras,
  ]) async {
    final r = await source.search(query);
    _lastSearch
      ..clear()
      ..addAll(r.take(30));
    return [
      for (var i = 0; i < _lastSearch.length; i++)
        AutoBrowser.item(_lastSearch[i], 'search|${_lastSearch[i].id}'),
    ];
  }

  /// "Ok Google, pon X en Sonora": busca y reproduce el primer resultado
  /// seguido del resto (o tus favoritos si no se dijo qué).
  @override
  Future<void> playFromSearch(
    String query, [
    Map<String, dynamic>? extras,
  ]) async {
    await playVoiceQuery(c, library, source, query);
  }

  @override
  Future<void> playMediaItem(MediaItem mediaItem) =>
      playFromMediaId(mediaItem.id);
}

/// Árbol que muestra Android Auto. Ids: carpeta `fav`, `hist`, `most`,
/// `pl:ID`; canción `CARPETA|ID` para reproducir con contexto.
class AutoBrowser {
  AutoBrowser(this.library);
  final Library library;

  static const _folders = [
    ('fav', 'Tus favoritos'),
    ('most', 'Lo que más escuchas'),
    ('hist', 'Escuchado hace poco'),
    ('lists', 'Tus listas'),
  ];

  List<MediaItem> children(String parent) {
    if (parent == AudioService.browsableRootId) {
      return [
        for (final (id, title) in _folders)
          MediaItem(id: id, title: title, playable: false),
      ];
    }
    if (parent == AudioService.recentRootId) {
      final h = library.history;
      return h.isEmpty ? const [] : [item(h.first, 'hist|${h.first.id}')];
    }
    if (parent == 'lists') {
      return [
        for (final p in library.playlists)
          MediaItem(
            id: 'pl:${p.id}',
            title: p.name,
            artist: '${p.tracks.length} canciones',
            playable: false,
            artUri: p.tracks.isEmpty ? null : Uri.parse(p.tracks.first.thumb),
          ),
      ];
    }
    final l = _list(parent);
    return [for (final t in l.take(100)) item(t, '$parent|${t.id}')];
  }

  List<Track> _list(String folder) => switch (folder) {
    'fav' => library.favorites,
    'hist' => library.history,
    'most' => library.mostPlayed,
    _ when folder.startsWith('pl:') =>
      library.playlists
              .where((p) => 'pl:${p.id}' == folder)
              .firstOrNull
              ?.tracks ??
          const [],
    _ => const [],
  };

  /// Lista de contexto y posición de la canción (-1 si no existe).
  (List<Track>, int) resolve(String mediaId) {
    final cut = mediaId.lastIndexOf('|');
    if (cut < 0) return (const [], -1);
    final list = _list(mediaId.substring(0, cut));
    final id = mediaId.substring(cut + 1);
    return (list, list.indexWhere((t) => t.id == id));
  }

  static MediaItem item(Track t, String mediaId) => MediaItem(
    id: mediaId,
    title: t.title,
    artist: t.artist,
    duration: t.durationSec > 0 ? t.duration : null,
    artUri: Uri.parse(t.thumb),
    playable: true,
  );
}
