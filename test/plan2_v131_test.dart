import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/core/db.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/core/story.dart';
import 'package:sonora/core/ytdlp.dart';

void main() {
  group('Huellas de binarios (09.26)', () {
    const h =
        'aabbccddeeff00112233445566778899aabbccddeeff00112233445566778899';
    test('digest de la API', () {
      final rel = {
        'assets': [
          {'name': 'otro.exe', 'digest': 'sha256:${'0' * 64}'},
          {'name': 'yt-dlp.exe', 'digest': 'sha256:${h.toUpperCase()}'},
        ],
      };
      expect(YtDlp.expectedSha(rel, 'yt-dlp.exe'), h);
      expect(YtDlp.expectedSha(rel, 'nada.exe'), isNull);
    });

    test('archivo de sumas', () {
      final sums = '${'1' * 64}  yt-dlp_x86.exe\n$h  yt-dlp.exe\n';
      expect(YtDlp.shaFromText(sums, 'yt-dlp.exe'), h);
      // deno: un archivo por asset, con un solo hash.
      expect(YtDlp.shaFromText('Hash : $h', 'deno.zip'), h);
      expect(YtDlp.shaFromText('sin hash', 'deno.zip'), isNull);
    });

    test('compara bytes', () {
      // sha256("abc")
      const abc =
          'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';
      expect(YtDlp.shaMatches('abc'.codeUnits, abc), isTrue);
      expect(YtDlp.shaMatches('abd'.codeUnits, abc), isFalse);
    });
  });

  test('Compactación mensual (06.36)', () {
    final db = LibraryDb.memory();
    final t = DateTime(2026, 12, 20);
    expect(db.maintain(now: t), isTrue);
    expect(db.maintain(now: t.add(const Duration(days: 3))), isFalse);
    expect(db.maintain(now: t.add(const Duration(days: 31))), isTrue);
  });

  group('Textos generados (11.30 / 11.39)', () {
    Track tr(String a) => Track(id: a, title: 't', artist: a);
    test('subtítulo de mix', () {
      expect(Story.mixSubtitle([], empty: 'x'), 'x');
      expect(Story.mixSubtitle([tr('A'), tr('A')]), 'A');
      expect(Story.mixSubtitle([tr('A'), tr('B'), tr('A')]), 'A y B');
      expect(
        Story.mixSubtitle([tr('A'), tr('B'), tr('C'), tr('D'), tr('A')]),
        'A, B y 2 más',
      );
    });

    test('estadísticas narradas', () {
      expect(
        Story.statsLines(
          plays: 0,
          listenSec: 0,
          topArtists: const [],
          favorites: 0,
          skips: 0,
        ),
        isEmpty,
      );
      final l = Story.statsLines(
        plays: 100,
        listenSec: 5 * 3600,
        topArtists: const [('Cerati', 30), ('Charly', 10)],
        favorites: 1,
        skips: 5,
      );
      expect(l.first, contains('5 horas'));
      expect(l.first, contains('2 películas'));
      expect(l[1], 'Cerati es tu artista: 30 % de lo que escuchás.');
      expect(
        l,
        contains('Casi no saltás canciones: sabés lo que querés escuchar.'),
      );
      expect(l.last, 'Tenés 1 canción favorita.');
    });
  });
}
