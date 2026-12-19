import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/image_cache.dart';
import '../core/models.dart';
import '../core/player_controller.dart';
import '../core/settings.dart';

// Los 15 estilos del reproductor, divididos por responsabilidad (plan 2 ·
// 04.22). Agregar un estilo: datos en skins/catalog.dart y su dibujo en
// background/cover.
part 'skins/catalog.dart';
part 'skins/background.dart';
part 'skins/cover.dart';
part 'skins/bars.dart';
