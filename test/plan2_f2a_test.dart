import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/audio_math.dart';
import 'package:sonora/core/auto_backup.dart';
import 'package:sonora/core/connect_service.dart';
import 'package:sonora/core/greetings.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/core/suggestions.dart';
import 'package:sonora/ui/profiles_page.dart' show PinGuard;

const a = Track(id: 'a', title: 'Uno', artist: 'Ana');
const b = Track(id: 'b', title: 'Dos', artist: 'Beto');
const c = Track(id: 'c', title: 'Tres', artist: 'Caro');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Anterior inteligente', () {
    Duration? go(int s, {List<int> ch = const [], bool dbl = false}) =>
        AudioMath.previousTarget(
          position: Duration(seconds: s),
          chapters: [for (final c in ch) Duration(seconds: c)],
          hasPrevious: true,
          doublePress: dbl,
        );
    test('al principio va a la anterior; pasados 3 s, al inicio', () {
      expect(go(1), isNull);
      expect(go(30), Duration.zero);
    });
    test('dos pulsaciones seguidas van a la anterior', () {
      expect(go(30, dbl: true), isNull);
    });
    test('con capítulos: inicio del capítulo o el anterior', () {
      expect(go(130, ch: [0, 60, 120]), const Duration(seconds: 120));
      expect(go(121, ch: [0, 60, 120]), const Duration(seconds: 60));
    });
  });

  test('30 saludos y cambian por momento', () {
    expect(Greetings.count, 30);
    expect(Greetings.momentOf(DateTime(2026, 12, 21, 3)), 'madrugada');
    expect(Greetings.momentOf(DateTime(2026, 12, 19, 15)), 'finde');
    expect(Greetings.momentOf(DateTime(2026, 12, 21, 13)), 'mediodia');
    expect(Greetings.subtitle(DateTime(2026, 12, 21, 22)), isNotEmpty);
  });

  test('PIN: espera exponencial desde el 3er fallo', () {
    expect(PinGuard.delayFor(2), Duration.zero);
    expect(PinGuard.delayFor(3), const Duration(seconds: 5));
    expect(PinGuard.delayFor(4), const Duration(seconds: 10));
    expect(PinGuard.delayFor(20), const Duration(seconds: 300));
    for (var i = 0; i < 3; i++) {
      PinGuard.fail('p');
    }
    expect(PinGuard.waitFor('p') > Duration.zero, isTrue);
    PinGuard.success('p');
    expect(PinGuard.waitFor('p'), Duration.zero);
  });

  test('mensajes de Connect: se descarta lo inválido', () {
    expect(ConnectService.parseMessage('{"t":"play"}'), {'t': 'play'});
    expect(ConnectService.parseMessage('[1]'), isNull);
    expect(ConnectService.parseMessage('{"x":1}'), isNull);
    expect(ConnectService.parseMessage('no json'), isNull);
    expect(ConnectService.parseMessage(42), isNull);
    expect(
      ConnectService.parseMessage(
        '"${'x' * (ConnectService.maxMessageBytes)}"',
      ),
      isNull,
    );
  });

  test('calificar y ocultar: persiste y filtra sugerencias', () async {
    SharedPreferences.setMockInitialValues({});
    final lib = Library();
    await lib.load();
    lib.rate(a, 1);
    lib.rate(b, -1);
    lib.block('artist', 'caro', label: 'Caro');
    expect(lib.ratingOf('a'), 1);
    expect(lib.isBlocked(c), isTrue);
    expect(lib.withoutBlocked([a, b, c]), [a, b]);
    final s = TasteSignals.of(lib);
    final out = rankSuggestions([
      [a, b, c],
    ], s);
    expect(out.map((t) => t.id), ['a']);
    // Persisten en la base al volver a entrar al perfil.
    lib.selectProfile(lib.current!);
    expect(lib.ratingOf('b'), -1);
    lib.block('artist', 'caro', on: false);
    expect(lib.isBlocked(c), isFalse);
    lib.rate(a, 0);
    expect(lib.ratingOf('a'), 0);
  });

  test('vista de escuchas por día', () async {
    SharedPreferences.setMockInitialValues({});
    final lib = Library();
    await lib.load();
    final pid = lib.current!.id;
    lib.db.addPlay(pid, a, at: DateTime(2026, 12, 18, 10));
    lib.db.addPlay(pid, b, at: DateTime(2026, 12, 18, 11));
    lib.db.addPlay(pid, c, at: DateTime(2026, 12, 19, 10));
    final d = lib.db.playsByDay(pid);
    expect(d.map((e) => (e.$1, e.$2)), [('2026-12-19', 1), ('2026-12-18', 2)]);
  });

  test('respaldo semanal: cuándo toca y cuáles se borran', () {
    final now = DateTime(2026, 12, 19);
    expect(AutoBackup.due(null, now), isTrue);
    expect(
      AutoBackup.due(
        now.subtract(const Duration(days: 3)).millisecondsSinceEpoch,
        now,
      ),
      isFalse,
    );
    expect(
      AutoBackup.due(
        now.subtract(const Duration(days: 8)).millisecondsSinceEpoch,
        now,
      ),
      isTrue,
    );
    expect(
      AutoBackup.toPrune([
        'sonora-auto-20261201.json',
        'sonora-auto-20261208.json',
        'sonora-auto-20261124.json',
        'sonora-auto-20261215.json',
        'sonora-auto-20261117.json',
        'sonora-auto-20261219.json',
      ]),
      ['sonora-auto-20261117.json', 'sonora-auto-20261124.json'],
    );
  });
}
