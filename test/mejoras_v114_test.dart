import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/core/music_source.dart';
import 'package:sonora/core/net_retry.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('reintenta fallos de red y se rinde con los definitivos', () async {
    var n = 0;
    final r = await NetRetry.run(() async {
      if (++n < 3) throw const SocketException('caída');
      return 'ok';
    });
    expect(r, 'ok');
    expect(n, 3);
    n = 0;
    await expectLater(
      NetRetry.run(() async {
        n++;
        throw Exception('404');
      }),
      throwsException,
    );
    expect(n, 1);
  });

  test('espera creciente con variación', () {
    final a = NetRetry.delayFor(0).inMilliseconds;
    final c = NetRetry.delayFor(2).inMilliseconds;
    expect(a, inInclusiveRange(280, 520));
    expect(c, inInclusiveRange(1120, 2080));
  });

  test('enlaces de YouTube que se pueden abrir', () {
    String? id(String s) => MusicSource.videoIdFromLink(Uri.parse(s));
    expect(
      id('https://music.youtube.com/watch?v=dQw4w9WgXcQ&list=x'),
      'dQw4w9WgXcQ',
    );
    expect(id('https://youtu.be/dQw4w9WgXcQ?si=abc'), 'dQw4w9WgXcQ');
    expect(id('https://www.youtube.com/shorts/dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
    expect(id('https://www.youtube.com/channel/UC123'), isNull);
    expect(id('https://example.com/watch?v=dQw4w9WgXcQ'), isNull);
  });

  test('métricas locales y resumen del año', () async {
    SharedPreferences.setMockInitialValues({});
    final lib = Library();
    await lib.load();
    const a = Track(id: 'a', title: 'A', artist: 'Uno');
    lib.addToHistory(a);
    lib.addToHistory(a);
    lib.addToHistory(const Track(id: 'b', title: 'B', artist: 'Dos'));
    lib.addListen(45);
    lib.addSkip();
    lib.addLoadError();
    expect(lib.topArtistOf(DateTime.now().year), 'Uno');
    // Se recupera tras volver a abrir el perfil.
    final p = lib.current!;
    lib.signOut();
    lib.selectProfile(p);
    expect(lib.listenSec, 45);
    expect(lib.skips, 1);
    expect(lib.loadErrors, 1);
  });

  test('deshacer: la canción vuelve a su lugar en la lista', () async {
    SharedPreferences.setMockInitialValues({});
    final lib = Library();
    await lib.load();
    final l = lib.createPlaylist('Gym');
    const t1 = Track(id: '1', title: 'x', artist: 'y');
    const t2 = Track(id: '2', title: 'z', artist: 'y');
    lib.addToPlaylist(l, t1);
    lib.addToPlaylist(l, t2);
    lib.removeFromPlaylist(l, t1);
    lib.insertIntoPlaylist(l, 0, t1);
    expect(l.tracks.map((t) => t.id), ['1', '2']);
  });
}
