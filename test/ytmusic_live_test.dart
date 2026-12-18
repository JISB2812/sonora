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
}
