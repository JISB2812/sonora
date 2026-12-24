// Plan 2 · 11.23: los avisos se leen enteros en la TV, en dos renglones.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/core/device_form.dart';
import 'package:sonora/core/player_controller.dart';
import 'package:sonora/ui/notices.dart';
import 'package:sonora/ui/theme.dart';

void main() {
  final long = PlayerController.short(
    'Una canción con el título larguísimo (en vivo, remasterizada)',
  );
  final messages = [
    '«$long» se cortó varias veces. Pasamos a la siguiente.',
    'YouTube frenó los pedidos. Mientras, suena una guardada: «$long»',
    '«$long»: YouTube frenó esta canción por un momento. '
        'Pasando a la siguiente…',
    '«$long»: Esta canción no está disponible en tu país. '
        'Pasando a la siguiente…',
    '«$long»: No es compatible con este equipo. Actualizá Sonora en Ajustes.',
    '«$long»: Fallaron 3 canciones seguidas. Probá de nuevo en un rato.',
    '«$long» no sonó en TV del living. Pasamos a la siguiente.',
    'YouTube sigue frenando los pedidos. Probá en unos minutos.',
  ];

  setUpAll(() async {
    // Sin la letra real, las pruebas usan una con todos los signos cuadrados.
    final cache = Platform.resolvedExecutable.split('artifacts').first;
    final l = FontLoader('Roboto');
    for (final f in ['Regular', 'Medium', 'Bold']) {
      l.addFont(
        File('${cache}artifacts/material_fonts/Roboto-$f.ttf')
            .readAsBytes()
            .then(ByteData.sublistView),
      );
    }
    await l.load();
  });

  testWidgets('avisos enteros en dos renglones a 960×540', (t) async {
    DeviceInfo.choice = 'tv';
    addTearDown(() => DeviceInfo.choice = 'auto');
    t.view
      ..physicalSize = const Size(1920, 1080)
      ..devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        builder: (c, w) => MediaQuery(
          // Como en main.dart: la TV agranda la letra.
          data: MediaQuery.of(c)
              .copyWith(textScaler: const TextScaler.linear(1.15)),
          child: w!,
        ),
        home: const Scaffold(),
      ),
    );
    final m = ScaffoldMessenger.of(t.element(find.byType(Scaffold)));
    for (final text in messages) {
      m.showSnackBar(noticeBar(text, onSee: () {}));
      await t.pumpAndSettle();
      final r = t.renderObject<RenderParagraph>(find.text(text));
      expect(r.didExceedMaxLines, isFalse, reason: text);
      m.removeCurrentSnackBar();
      await t.pumpAndSettle();
    }
  });
}
