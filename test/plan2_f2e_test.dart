import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/android_extras.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/core/sync_merge.dart';
import 'package:sonora/ui/library_pages.dart' show dayLabel;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('etiquetas de día', () {
    final now = DateTime(2026, 12, 19, 20);
    expect(dayLabel(DateTime(2026, 12, 19, 8), now: now), 'Hoy');
    expect(dayLabel(DateTime(2026, 12, 18), now: now), 'Ayer');
    expect(
      dayLabel(DateTime(2026, 12, 15), now: now),
      'Martes 15 de diciembre',
    );
    expect(
      dayLabel(DateTime(2025, 3, 1), now: now),
      'Sábado 1 de marzo de 2025',
    );
  });

  test('historial agrupado por día', () async {
    SharedPreferences.setMockInitialValues({});
    final lib = Library();
    await lib.load();
    final pid = lib.current!.id;
    const a = Track(id: 'a', title: 'A', artist: 'X');
    const b = Track(id: 'b', title: 'B', artist: 'Y');
    lib.db.addPlay(pid, a, at: DateTime(2026, 12, 18, 10));
    lib.db.addPlay(pid, b, at: DateTime(2026, 12, 19, 9));
    lib.db.addPlay(pid, a, at: DateTime(2026, 12, 19, 11));
    final d = lib.historyByDay();
    expect(d.length, 2);
    expect(d.first.$1, DateTime(2026, 12, 19));
    expect(d.first.$2.map((e) => e.$2.id), ['a', 'b']);
  });

  test('compartir a Sonora: encuentra el video en el texto', () {
    expect(
      AndroidExtras.sharedVideoId(
        'Escuchá esto 👉 https://music.youtube.com/watch?v=dQw4w9WgXcQ&si=x',
      ),
      'dQw4w9WgXcQ',
    );
    expect(
      AndroidExtras.sharedVideoId('https://youtu.be/kJQP7kiw5Fk'),
      'kJQP7kiw5Fk',
    );
    expect(AndroidExtras.sharedVideoId('Shakira - Hips'), isNull);
  });

  test('modo invitado: temporal y no se sincroniza', () async {
    SharedPreferences.setMockInitialValues({});
    final lib = Library();
    await lib.load();
    final yo = lib.current!;
    final g = lib.startGuest();
    expect(lib.guestActive, isTrue);
    lib.addToHistory(const Track(id: 'z', title: 'Z', artist: 'W'));
    final snap = lib.db.syncSnapshot();
    expect((snap['profiles'] as List).any((p) => p['id'] == g.id), isFalse);
    expect(
      (snap['history'] as List).any((r) => r['profile_id'] == g.id),
      isFalse,
    );
    lib.selectProfile(yo);
    expect(lib.profiles.contains(g), isFalse);
    expect(lib.db.history(g.id), isEmpty);
  });
}
