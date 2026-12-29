// Todo lo que se prueba en el emulador, en una sola instalación.
import 'package:flutter_test/flutter_test.dart';

import 'descargas_test.dart' as descargas;
import 'humo_test.dart' as humo;
import 'motores_test.dart' as motores;

void main() {
  group('motores', motores.main);
  group('descargas', descargas.main);
  // Al final: arranca la app entera.
  group('humo', humo.main);
}
