import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/device_form.dart';
import '../core/image_cache.dart';
import '../core/models.dart';
import '../core/player_controller.dart';
import '../core/settings.dart';
import 'kit/tokens.dart';
import 'now_playing.dart' show Backdrop;
import 'personalization_page.dart' show SkinPicker;
import 'theme.dart' show buildTheme;

// Los estilos del reproductor, divididos por responsabilidad (plan 2 ·
// 04.22). Agregar un estilo: datos en skins/catalog.dart y su dibujo en
// scenes/cores.
part 'skins/fx.dart';
part 'skins/catalog.dart';
part 'skins/background.dart';
part 'skins/cover.dart';
part 'skins/scenes.dart';
part 'skins/scenes_espacio.dart';
part 'skins/scenes_ciudad.dart';
part 'skins/scenes_naturaleza.dart';
part 'skins/scenes_materia.dart';
part 'skins/cores.dart';
part 'skins/controls.dart';
part 'skins/bars.dart';
part 'skins/preview.dart';
