part of '../player_skins.dart';

// Catálogo de estilos (PlayerSkin) y opciones elegidas (SkinOpts).

/// Estilos de la pantalla de reproducción. Cada uno cambia el fondo, la
/// portada, la letra y los colores, y tiene su propia personalización.
class PlayerSkin {
  const PlayerSkin({
    required this.id,
    required this.name,
    required this.description,
    required this.icon,
    required this.colors,
    this.variants = const [],
    this.variantLabel = 'Variante',
    this.light = false,
    this.font,
    this.upper = false,
    this.bg = const Color(0xFF0B0B0D),
  });

  final String id;
  final String name;
  final String description;
  final IconData icon;

  /// Colores de acento para elegir (el primero es el de fábrica).
  final List<Color> colors;

  /// Opciones propias del estilo (p. ej. tipo de madera del tocadiscos).
  final List<String> variants;
  final String variantLabel;
  final bool light;
  final String? font;
  final bool upper;

  /// Color de fondo de las pantallas cuando el estilo se usa en toda la app.
  final Color bg;

  static const all = [
    PlayerSkin(
      id: 'original',
      name: 'Original',
      description: 'Fondo con el color de la portada',
      icon: Icons.album,
      colors: [Color(0xFFFF5A5F)],
    ),
    PlayerSkin(
      id: 'futurista',
      bg: Color(0xFF04060C),
      name: 'Futurista',
      description: 'Interfaz holográfica con rejilla y anillos que giran',
      icon: Icons.memory,
      colors: [
        Color(0xFF00E5FF),
        Color(0xFF39FF14),
        Color(0xFFFF2BD6),
        Color(0xFFFFD400),
      ],
      variants: ['Rejilla', 'Circuito', 'Radar'],
      variantLabel: 'Fondo',
      font: 'monospace',
      upper: true,
    ),
    PlayerSkin(
      id: 'tocadiscos',
      bg: Color(0xFF1E140C),
      name: 'Tocadiscos',
      description: 'Vinilo que gira con brazo y madera clásica',
      icon: Icons.album_outlined,
      colors: [
        Color(0xFFD4A15A),
        Color(0xFFB0413E),
        Color(0xFF6D8B74),
        Color(0xFFEDE0C8),
      ],
      variants: ['Nogal', 'Roble claro', 'Negro piano'],
      variantLabel: 'Madera',
      font: 'serif',
    ),
    PlayerSkin(
      id: 'anime',
      bg: Color(0xFF241A44),
      name: 'Anime',
      description: 'Cielo pastel, pétalos de sakura y destellos',
      icon: Icons.local_florist,
      colors: [
        Color(0xFFFF7EB6),
        Color(0xFF7EC8FF),
        Color(0xFFB69CFF),
        Color(0xFFFFC46B),
      ],
      variants: ['Sakura', 'Atardecer', 'Noche estrellada'],
      variantLabel: 'Escena',
    ),
    PlayerSkin(
      id: 'rock',
      bg: Color(0xFF120606),
      name: 'Rock',
      description: 'Negro y rojo, llamas y portada tipo póster',
      icon: Icons.whatshot,
      colors: [
        Color(0xFFFF2A2A),
        Color(0xFFFF8A00),
        Color(0xFFE0E0E0),
        Color(0xFF9D4EDD),
      ],
      variants: ['Llamas', 'Escenario', 'Grunge'],
      variantLabel: 'Fondo',
      upper: true,
    ),
    PlayerSkin(
      id: 'retro80',
      bg: Color(0xFF1A0B2E),
      name: 'Retro 80',
      description: 'Casete que gira sobre un atardecer synthwave',
      icon: Icons.radio,
      colors: [
        Color(0xFFFF3CAC),
        Color(0xFF00F0FF),
        Color(0xFFFFB000),
        Color(0xFF8A2BE2),
      ],
      variants: ['Casete', 'Portada'],
      variantLabel: 'Centro',
    ),
    PlayerSkin(
      id: 'galaxia',
      bg: Color(0xFF05030F),
      name: 'Galaxia',
      description: 'Estrellas, nebulosa y la portada como un planeta',
      icon: Icons.auto_awesome,
      colors: [
        Color(0xFF9B8CFF),
        Color(0xFF4DD0E1),
        Color(0xFFFF8A80),
        Color(0xFFFFFFFF),
      ],
      variants: ['Pocas estrellas', 'Muchas estrellas'],
      variantLabel: 'Cielo',
    ),
    PlayerSkin(
      id: 'oceano',
      bg: Color(0xFF01223F),
      name: 'Océano',
      description: 'Olas que se mueven y burbujas que suben',
      icon: Icons.waves,
      colors: [
        Color(0xFF4FC3F7),
        Color(0xFF26A69A),
        Color(0xFF80DEEA),
        Color(0xFFFFAB91),
      ],
      variants: ['Mar abierto', 'Laguna', 'Noche'],
      variantLabel: 'Agua',
    ),
    PlayerSkin(
      id: 'minimal',
      bg: Color(0xFFF4F1EA),
      name: 'Minimal',
      description: 'Claro, limpio y con letra grande',
      icon: Icons.crop_square,
      colors: [
        Color(0xFF111111),
        Color(0xFFE4572E),
        Color(0xFF2E86AB),
        Color(0xFF3BB273),
      ],
      variants: ['Papel', 'Blanco puro'],
      variantLabel: 'Fondo',
      light: true,
    ),
    PlayerSkin(
      id: 'pixel',
      bg: Color(0xFF0E0B1E),
      name: 'Pixel arcade',
      description: 'Videojuego de 8 bits con portada pixelada',
      icon: Icons.videogame_asset,
      colors: [
        Color(0xFF7CFF4F),
        Color(0xFFFF4F9A),
        Color(0xFF4FC3FF),
        Color(0xFFFFE74F),
      ],
      variants: ['Pixelada', 'Nítida'],
      variantLabel: 'Portada',
      font: 'monospace',
      upper: true,
    ),
    PlayerSkin(
      id: 'cyberpunk',
      bg: Color(0xFF0A0614),
      name: 'Cyberpunk',
      description: 'Ciudad de neón bajo la lluvia, de noche',
      icon: Icons.location_city,
      colors: [
        Color(0xFFFF2E97),
        Color(0xFF00F5D4),
        Color(0xFFFEE440),
        Color(0xFF9B5DE5),
      ],
      variants: ['Lluvia', 'Sin lluvia'],
      variantLabel: 'Clima',
      upper: true,
    ),
    PlayerSkin(
      id: 'aurora',
      bg: Color(0xFF031018),
      name: 'Aurora boreal',
      description: 'Cortinas de luz que ondulan sobre un cielo polar',
      icon: Icons.nights_stay,
      colors: [
        Color(0xFF3DFFB0),
        Color(0xFF7C4DFF),
        Color(0xFF40C4FF),
        Color(0xFFFF6E9C),
      ],
      variants: ['Verde', 'Multicolor'],
      variantLabel: 'Luces',
    ),
    PlayerSkin(
      id: 'lava',
      bg: Color(0xFF1A0505),
      name: 'Lámpara de lava',
      description: 'Burbujas de colores que suben y bajan sin parar',
      icon: Icons.bubble_chart,
      colors: [
        Color(0xFFFF6B35),
        Color(0xFFFF3D7F),
        Color(0xFFB388FF),
        Color(0xFF00E5A0),
      ],
      variants: ['Clásica', 'Psicodélica'],
      variantLabel: 'Mezcla',
    ),
    PlayerSkin(
      id: 'matrix',
      bg: Color(0xFF000A02),
      name: 'Matrix',
      description: 'Lluvia de código verde, como dentro de la máquina',
      icon: Icons.terminal,
      colors: [
        Color(0xFF00FF41),
        Color(0xFF00E5FF),
        Color(0xFFFF1744),
        Color(0xFFFFD600),
      ],
      variants: ['Lenta', 'Rápida'],
      variantLabel: 'Lluvia',
      font: 'monospace',
    ),
    PlayerSkin(
      id: 'vaporwave',
      bg: Color(0xFF1B0F2E),
      name: 'Vaporwave',
      description: 'Sol a rayas, pastel rosa y turquesa, figuras flotando',
      icon: Icons.wb_twilight,
      colors: [
        Color(0xFFFF71CE),
        Color(0xFF01CDFE),
        Color(0xFF05FFA1),
        Color(0xFFB967FF),
      ],
      variants: ['Atardecer', 'Medianoche'],
      variantLabel: 'Cielo',
    ),
  ];

  static PlayerSkin byId(String id) =>
      all.firstWhere((s) => s.id == id, orElse: () => all.first);
}

/// Opciones elegidas para un estilo.
class SkinOpts {
  SkinOpts(this.skin, Map<String, dynamic>? m)
    : color = Color((m?['color'] as int?) ?? skin.colors.first.toARGB32()),
      motion = (m?['motion'] as int?) ?? 1,
      viz = (m?['viz'] as bool?) ?? true,
      variant = ((m?['variant'] as int?) ?? 0).clamp(
        0,
        math.max(0, skin.variants.length - 1),
      );

  factory SkinOpts.of(Settings s) {
    final skin = PlayerSkin.byId(s.playerSkin);
    return SkinOpts(skin, s.skinOpts[skin.id]);
  }

  final PlayerSkin skin;
  final Color color;

  /// 0 quieto, 1 suave, 2 mucho movimiento.
  final int motion;
  final bool viz;
  final int variant;

  /// Igual pero con movimiento suave (para el fondo de toda la app).
  SkinOpts get calm => SkinOpts(skin, {
    'color': color.toARGB32(),
    'motion': math.min(motion, 1),
    'viz': viz,
    'variant': variant,
  });

  @override
  bool operator ==(Object other) =>
      other is SkinOpts &&
      other.skin.id == skin.id &&
      other.color == color &&
      other.motion == motion &&
      other.viz == viz &&
      other.variant == variant;

  @override
  int get hashCode => Object.hash(skin.id, color, motion, viz, variant);

  /// Fondo claro (texto oscuro): minimal y la variante Sakura del anime.
  bool get light => skin.light || (skin.id == 'anime' && variant == 0);
}
