import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/core/playlist_tools.dart';
import 'package:sonora/ui/kit/components.dart';
import 'package:sonora/ui/track_list_editor.dart';

void main() {
  test('índice alfabético (01.45)', () {
    final idx = alphaIndex([
      '1979',
      'Ágape',
      'amor',
      'Bajan',
      'Ñandú',
      'Zamba',
      '',
    ]);
    expect(idx, {'#': 0, 'A': 1, 'B': 3, 'Ñ': 4, 'Z': 5});
  });

  testWidgets('la barra de letras salta a la inicial tocada', (t) async {
    int? got;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 300,
            child: AlphaBar(
              letters: const {'A': 0, 'M': 10, 'Z': 20},
              onLetter: (i) => got = i,
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Z'));
    expect(got, 20);
    await t.tap(find.text('A'));
    expect(got, 0);
  });

  testWidgets('reproducir/pausar se transforma (03.37)', (t) async {
    Widget app(bool p) => MaterialApp(
      home: Scaffold(body: PlayPauseIcon(playing: p)),
    );
    await t.pumpWidget(app(false));
    expect(find.bySemanticsLabel('Reproducir'), findsOneWidget);
    await t.pumpWidget(app(true));
    await t.pumpAndSettle();
    expect(find.bySemanticsLabel('Pausa'), findsOneWidget);
  });
}
