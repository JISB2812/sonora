// Plan 2 · 08.22: con solo flechas y OK se cruza de la barra lateral al
// contenido y al reproductor de abajo (bug de b61: el foco no cruzaba
// grupos y no se podía abrir el reproductor).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/ui/kit/tv_focus.dart';

void main() {
  testWidgets('las flechas cruzan barra lateral, contenido y reproductor', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(960, 540);
    addTearDown(t.view.reset);
    var opened = '';
    final nodes = <String, FocusNode>{};
    Widget btn(String k) => SizedBox(
      width: 120,
      height: 80,
      child: ElevatedButton(
        focusNode: nodes.putIfAbsent(k, () => FocusNode(debugLabel: k)),
        onPressed: () => opened = k,
        child: Text(k),
      ),
    );
    await t.pumpWidget(
      MaterialApp(
        home: DpadNavigator(
          child: Scaffold(
            body: Column(
              children: [
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FocusTraversalGroup(
                        child: Column(children: [btn('inicio'), btn('buscar')]),
                      ),
                      const SizedBox(width: 40),
                      FocusTraversalGroup(
                        child: Wrap(
                          spacing: 20,
                          runSpacing: 20,
                          children: [btn('mix1'), btn('mix2'), btn('mix3')],
                        ),
                      ),
                    ],
                  ),
                ),
                FocusTraversalGroup(child: btn('sonando')),
              ],
            ),
          ),
        ),
      ),
    );
    addTearDown(() {
      for (final n in nodes.values) {
        n.dispose();
      }
    });
    String? focused() => nodes.entries
        .where((e) => e.value.hasPrimaryFocus)
        .map((e) => e.key)
        .firstOrNull;
    Future<String?> press(LogicalKeyboardKey k) async {
      await t.sendKeyEvent(k);
      await t.pumpAndSettle();
      return focused();
    }

    nodes['inicio']!.requestFocus();
    await t.pump();
    expect(focused(), 'inicio');
    expect(await press(LogicalKeyboardKey.arrowRight), 'mix1');
    expect(await press(LogicalKeyboardKey.arrowRight), 'mix2');
    // Del contenido hacia abajo hasta el reproductor (otro grupo).
    expect(await press(LogicalKeyboardKey.arrowDown), 'sonando');
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pumpAndSettle();
    expect(opened, 'sonando');
    // De vuelta arriba y a la izquierda hasta la barra lateral.
    expect(await press(LogicalKeyboardKey.arrowUp), startsWith('mix'));
    for (var i = 0; i < 3 && focused()!.startsWith('mix'); i++) {
      await press(LogicalKeyboardKey.arrowLeft);
    }
    expect(['inicio', 'buscar'], contains(focused()));
  });
}
