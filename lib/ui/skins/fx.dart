part of '../player_skins.dart';

// Piezas de cada estilo como datos: forma, objeto central, barra de
// progreso, botón de reproducir, visualizador, favoritos y textos.

/// Silueta de filas, tarjetas, chips y botones.
enum SkinShape { redonda, bisel, esquina, papel, capsula }

/// Objeto central del reproductor (capa 1). Los que tienen nombre en
/// [selectable] se pueden usar con cualquier estilo.
enum SkinCore {
  portada('Portada'),
  vinilo('Vinilo'),
  casete('Casete'),
  cd('CD'),
  runas('Runas'),
  estallido('Estallido'),
  planeta('Planeta'),
  atomo('Átomo'),
  holograma('Holograma'),
  lava('Lava'),
  engranajes('Engranajes'),
  papel('Papel'),
  sakura('Destellos'),
  poster('Póster'),
  boya('Boya'),
  limpia('Limpia'),
  pixel('Píxeles'),
  sol('Sol'),
  laureles('Laureles'),
  brutal('Recorte'),
  burbuja('Burbuja'),
  geometria('Figuras'),
  invernadero('Invernadero'),
  fotograma('Fotograma'),
  abanico('Abanico');

  const SkinCore(this.label);
  final String label;

  static const selectable = [
    portada,
    vinilo,
    casete,
    cd,
    runas,
    estallido,
    planeta,
    atomo,
    holograma,
    lava,
    engranajes,
    papel,
  ];
}

/// Dibujo de la barra de progreso.
enum SeekStyle {
  linea,
  hilo,
  surco,
  neon,
  recorte,
  cromo,
  sol,
  pentagrama,
  onda,
  escala,
  brasa,
  moneda,
  glitch,
  gota,
  fluido,
  triangulo,
  ascii,
  mana,
  rama,
  figuras,
  engranaje,
  pelicula,
  deco,
  rayo,
}

/// Forma del botón de reproducir.
enum PlayStyle {
  circulo,
  cuadrado,
  hexagono,
  sol,
  pua,
  laurel,
  vidrio,
  madera,
  estallido,
  engranaje,
  rombo,
  perilla,
}

/// Visualizador (simulado: el audio no se analiza).
enum VizStyle { barras, bloques, onda, espejo, vu, rayo, tramas, notas }

enum HeartStyle {
  clasico,
  contorno,
  pixel,
  cristal,
  fuego,
  vidrio,
  hoja,
  tinta,
}

/// Etiqueta que acompaña a cada canción en tus listas.
enum RowTag {
  ninguna,
  corchetes,
  rango,
  nivel,
  puntos,
  codigo,
  lado,
  opus,
  puesto,
  toma,
}

/// Todo lo que un estilo cambia además de colores y fondo.
class SkinFx {
  const SkinFx({
    this.family = 'Sonora',
    this.shape = SkinShape.redonda,
    this.radius = 14,
    this.border = 0,
    this.ink,
    this.second,
    this.core = SkinCore.portada,
    this.seek = SeekStyle.linea,
    this.play = PlayStyle.circulo,
    this.viz = VizStyle.barras,
    this.heart = HeartStyle.clasico,
    this.tag = RowTag.ninguna,
    this.titleFont,
    this.titleScale = 1,
    this.motion = 1,
    this.amountLabel,
    this.eq = 'Hi-Fi claro',
    this.genres = const [],
    this.hint,
    this.head = ('', ''),
  });

  /// Grupo en la galería de estilos.
  final String family;
  final SkinShape shape;
  final double radius;

  /// Borde de las filas de canciones (0 = filas lisas).
  final double border;

  /// Color de los bordes; si falta, el acento elegido.
  final Color? ink;

  /// Segundo color del estilo (degradados y detalles).
  final Color? second;
  final SkinCore core;
  final SeekStyle seek;
  final PlayStyle play;
  final VizStyle viz;
  final HeartStyle heart;
  final RowTag tag;

  /// Letra de los títulos y cuánto ajustar su tamaño.
  final String? titleFont;
  final double titleScale;
  final int motion;

  /// Nombre del regulador propio (lluvia, burbujas, viscosidad…).
  final String? amountLabel;

  /// Ecualizador que va con el estilo.
  final String eq;

  /// Géneros que se ofrecen primero en Buscar.
  final List<String> genres;
  final String? hint;

  /// Adorno antes y después de los títulos de sección.
  final (String, String) head;
}

/// Estilo activo, disponible desde el tema: `SkinLook.of(context)`.
@immutable
class SkinLook extends ThemeExtension<SkinLook> {
  const SkinLook(this.opts);
  final SkinOpts opts;

  static SkinLook? of(BuildContext context) =>
      Theme.of(context).extension<SkinLook>();

  SkinFx get fx => opts.skin.fx;

  static OutlinedBorder shapeOf(
    SkinFx fx, {
    double? radius,
    BorderSide side = BorderSide.none,
  }) {
    final r = radius ?? fx.radius;
    final c = Radius.circular(r);
    return switch (fx.shape) {
      SkinShape.redonda => RoundedRectangleBorder(
        borderRadius: BorderRadius.all(c),
        side: side,
      ),
      SkinShape.capsula => RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(r * 1.4),
        side: side,
      ),
      SkinShape.bisel => BeveledRectangleBorder(
        borderRadius: BorderRadius.all(c),
        side: side,
      ),
      SkinShape.esquina => BeveledRectangleBorder(
        borderRadius: BorderRadius.only(topLeft: c, bottomRight: c),
        side: side,
      ),
      // Esquinas desparejas, como recortado a mano.
      SkinShape.papel => RoundedRectangleBorder(
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(r * 0.3),
          topRight: Radius.circular(r * 1.3),
          bottomLeft: c,
          bottomRight: Radius.circular(r * 0.4),
        ),
        side: side,
      ),
    };
  }

  /// Texto corto que identifica a la canción en una lista.
  String? tag(int index, int plays) {
    final n = index + 1;
    return switch (fx.tag) {
      RowTag.ninguna => null,
      RowTag.corchetes => '[${'$n'.padLeft(2, '0')}]',
      RowTag.rango => switch (plays) {
        >= 20 => 'S',
        >= 10 => 'A',
        >= 5 => 'B',
        >= 1 => 'C',
        _ => 'D',
      },
      RowTag.nivel => 'Nv. ${plays + 1}',
      RowTag.puntos => '${plays * 100} pts',
      RowTag.codigo => '$n'.padLeft(3, '0'),
      // Seis canciones por lado, como en un LP.
      RowTag.lado =>
        '${String.fromCharCode(65 + (index ~/ 6) % 26)}${index % 6 + 1}',
      RowTag.opus => 'Op. $n',
      RowTag.puesto => '#$n',
      RowTag.toma => 'Toma $n',
    };
  }

  /// Título de sección con el adorno del estilo.
  String heading(String text) {
    final v = opts.skin.upper ? text.toUpperCase() : text;
    return '${fx.head.$1}$v${fx.head.$2}';
  }

  @override
  SkinLook copyWith() => this;

  @override
  SkinLook lerp(covariant SkinLook? other, double t) =>
      t < 0.5 ? this : other ?? this;

  @override
  bool operator ==(Object other) => other is SkinLook && other.opts == opts;

  @override
  int get hashCode => opts.hashCode;
}
