// Plan 2 · 08.27 y 08.37: pautas de accesibilidad de Flutter (tamaño de
// toque, etiquetas y contraste) y textos grandes sin desbordes.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/ui/controls.dart';
import 'package:sonora/ui/kit/components.dart';
import 'package:sonora/ui/theme.dart';
import 'package:sonora/ui/widgets.dart';

const _t = Track(id: 'dQw4w9WgXcQ', title: 'Canción', artist: 'Artista');

Future<Library> _lib() async {
  SharedPreferences.setMockInitialValues({});
  final l = Library();
  await l.load();
  return l;
}

Widget _app(Library lib, Widget child, {double scale = 1, bool dark = true}) =>
    ChangeNotifierProvider.value(
      value: lib,
      child: MaterialApp(
        theme: buildTheme(dark ? Brightness.dark : Brightness.light),
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: Scaffold(body: Center(child: child)),
        ),
      ),
    );

Widget _sample() => Column(
  mainAxisSize: MainAxisSize.min,
  children: [
    const RatingButtons(_t),
    EmptyState(
      Icons.library_music,
      'Todavía no hay nada acá',
      actionLabel: 'Ir a Buscar',
      onAction: () {},
    ),
    const SectionError(),
    const SectionHeader('Para vos', subtitle: 'Lo que solés escuchar'),
  ],
);

void main() {
  for (final dark in [true, false]) {
    testWidgets(
      'tema ${dark ? 'oscuro' : 'claro'}: toque, etiquetas y contraste',
      (t) async {
        final h = t.ensureSemantics();
        final lib = (await t.runAsync(_lib))!;
        await t.pumpWidget(_app(lib, _sample(), dark: dark));
        await expectLater(t, meetsGuideline(androidTapTargetGuideline));
        await expectLater(t, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(t, meetsGuideline(textContrastGuideline));
        h.dispose();
      },
    );
  }

  for (final scale in [1.3, 2.0]) {
    testWidgets('texto al ${(scale * 100).round()} % sin desbordes', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(360, 720);
      addTearDown(t.view.reset);
      final lib = (await t.runAsync(_lib))!;
      await t.pumpWidget(_app(lib, _sample(), scale: scale));
      expect(t.takeException(), isNull);
    });
  }

  // 11.37: todo botón de solo ícono dice qué hace (lector de pantalla y TV).
  test('cada IconButton de lib/ui tiene tooltip', () {
    final missing = <String>[];
    for (final f in Directory('lib/ui').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final s = f.readAsStringSync();
      for (final m in RegExp(r'IconButton(\.\w+)?\(').allMatches(s)) {
        var i = m.end, depth = 1;
        while (depth > 0 && i < s.length) {
          if (s[i] == '(') depth++;
          if (s[i] == ')') depth--;
          i++;
        }
        if (!s.substring(m.start, i).contains('tooltip')) {
          missing.add(
            '${f.path}:${'\n'.allMatches(s.substring(0, m.start)).length + 1}',
          );
        }
      }
    }
    expect(missing, isEmpty);
  });
}
