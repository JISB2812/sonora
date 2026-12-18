// Prueba en vivo contra YouTube Music: solo corre con YTM_LIVE=1 (en CI,
// paso aparte que no bloquea la build).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/core/ytmusic.dart';

void main() {
  final live = Platform.environment['YTM_LIVE'] == '1';

  test('álbumes: buscar y abrir', () async {
    final y = YtMusic();
    final albums = await y.searchAlbums('Soda Stereo');
    // ignore: avoid_print
    print(
      'LIVE albums=${albums.length} first=${albums.firstOrNull?.title} '
      '/ ${albums.firstOrNull?.artist} / ${albums.firstOrNull?.year}',
    );
    expect(albums, isNotEmpty);
    final (a, tracks) = await y.album(albums.first.id);
    // ignore: avoid_print
    print(
      'LIVE album="${a.title}" artist="${a.artist}" year=${a.year} '
      'tracks=${tracks.length} t1=${tracks.firstOrNull?.title} '
      '(${tracks.firstOrNull?.artist}, ${tracks.firstOrNull?.durationSec}s)',
    );
    expect(tracks, isNotEmpty);
    expect(a.title, isNotEmpty);
  }, skip: live ? false : 'solo con YTM_LIVE=1');

  test('artistas: buscar y abrir página', () async {
    final y = YtMusic();
    final found = await y.searchArtists('Yiruma');
    // ignore: avoid_print
    print(
      'LIVE artists=${found.length} first=${found.firstOrNull?.name} '
      '(${found.firstOrNull?.id}) sub="${found.firstOrNull?.subtitle}"',
    );
    expect(found, isNotEmpty);
    final d = await y.artist(found.first.id);
    // ignore: avoid_print
    print(
      'LIVE artist="${d.info.name}" thumb=${d.info.thumb != null} '
      'songs=${d.songs.length} albums=${d.albums.length} '
      'singles=${d.singles.length} related=${d.related.length} '
      'songsId=${d.songsBrowseId} s1=${d.songs.firstOrNull?.title}',
    );
    expect(d.songs, isNotEmpty);
    expect(d.related, isNotEmpty);
    if (d.songsBrowseId != null) {
      final all = await y.playlistSongs(d.songsBrowseId!, d.info.name);
      // ignore: avoid_print
      print('LIVE allSongs=${all.length}');
    }
  }, skip: live ? false : 'solo con YTM_LIVE=1');
}
