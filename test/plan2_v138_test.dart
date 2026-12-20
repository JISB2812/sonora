import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/core/radio_podcasts.dart';
import 'package:sonora/ui/kit/breakpoints.dart';

void main() {
  test('capítulos de podcast en JSON (07.32)', () {
    final l = PodcastService.parseChaptersJson('''
{"version":"1.2.0","chapters":[
  {"startTime":0,"title":"Intro"},
  {"startTime":95.5,"title":"Entrevista"},
  {"startTime":60,"title":"fuera de orden"},
  {"startTime":1200,"title":"oculto","toc":false},
  {"startTime":1800}
]}''');
    expect([for (final c in l) c.title], ['Intro', 'Entrevista', 'Capítulo 3']);
    expect(l[1].start, const Duration(milliseconds: 95500));
    expect(PodcastService.parseChaptersJson('no es json'), isEmpty);
    expect(
      PodcastService.parseChaptersJson('{"chapters":[{"startTime":0}]}'),
      isEmpty,
    );
  });

  test('tamaños de pantalla (04.29)', () {
    expect(Breakpoints.of(360), WindowSize.compact);
    expect(Breakpoints.of(600), WindowSize.medium);
    expect(Breakpoints.of(900), WindowSize.expanded);
    expect(Breakpoints.of(1920), WindowSize.large);
  });
}
