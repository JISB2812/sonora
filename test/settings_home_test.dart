import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/settings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'orden del Inicio: ignora ids viejos y agrega los nuevos al final',
    () async {
      SharedPreferences.setMockInitialValues({
        'homeOrder': ['moods', 'borrada', 'continue'],
        'homeHidden': ['ai'],
      });
      final s = Settings();
      await s.load();
      expect(s.homeOrder.first, 'now');
      expect(s.homeOrder.skip(1).take(2), ['moods', 'continue']);
      expect(s.homeOrder.toSet(), homeSectionIds.toSet());
      expect(s.homeHidden, {'ai'});
    },
  );

  test('restablecer Inicio y densidad', () async {
    SharedPreferences.setMockInitialValues({});
    final s = Settings();
    await s.load();
    s.setHomeDensity(2);
    s.toggleHomeSection('moods', false);
    s.resetHome();
    expect(s.homeDensity, 1);
    expect(s.homeHidden, isEmpty);
    expect(s.homeOrder, homeSectionIds);
  });

  test('la encuesta aparece solo tras 7 días y sin responder', () async {
    final old = DateTime.now().subtract(const Duration(days: 8));
    SharedPreferences.setMockInitialValues({
      'firstRun': old.millisecondsSinceEpoch,
    });
    final s = Settings();
    await s.load();
    expect(s.showSurvey, isTrue);
    s.answerSurvey(3);
    expect(s.showSurvey, isFalse);
  });
}
