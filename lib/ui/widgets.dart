import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/music_source.dart';
import '../core/versions.dart';
import '../core/device_form.dart';
import '../core/image_cache.dart';
import 'kit/surface.dart';
import 'kit/tokens.dart';
import 'kit/undo.dart';
import 'player_skins.dart';

import 'app_shell.dart' show shellTab;
import 'artist_page.dart';
import 'playlists_page.dart' show addToPlaylistSheet, pickStyle;

import '../core/downloads.dart';
import '../core/library.dart';
import '../core/models.dart';
import '../core/player_controller.dart';
import '../core/playlist_tools.dart' show sameSong;
import 'kit/watch_player.dart';

/// Color estable para una canción o artista sin portada (placeholder).
Color placeholderColor(String seed, Brightness b) {
  var h = 0;
  for (final c in seed.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return HSLColor.fromAHSL(
    1,
    (h % 360).toDouble(),
    0.45,
    b == Brightness.dark ? 0.28 : 0.78,
  ).toColor();
}

class Artwork extends StatelessWidget {
  const Artwork(
    this.track, {
    super.key,
    this.size = 48,
    this.high = false,
    this.heroTag,
  });
  final Track track;
  final double size;
  final bool high;

  /// Si se da, la portada "vuela" entre pantallas (mini → completo).
  final Object? heroTag;

  @override
  Widget build(BuildContext context) {
    final bg = placeholderColor(
      track.artist.isEmpty ? track.title : track.artist,
      Theme.of(context).brightness,
    );
    final fallback = Container(
      width: size,
      height: size,
      color: bg,
      child: Icon(
        track.isRadio
            ? Icons.radio
            : track.isPodcast
            ? Icons.podcasts
            : Icons.music_note,
        size: size * 0.45,
        color: Colors.white.withValues(alpha: 0.75),
      ),
    );
    final px = (size * MediaQuery.devicePixelRatioOf(context)).round();
    Widget img(String url, Widget onError) => Image(
      image: CachedNetImage.of(url, px: high ? null : px),
      fit: BoxFit.cover,
      gaplessPlayback: true,
      // Aparece con un fundido sobre el color de fondo.
      frameBuilder: (_, child, frame, sync) => sync
          ? child
          : AnimatedOpacity(
              opacity: frame == null ? 0 : 1,
              duration: const Duration(milliseconds: 250),
              child: child,
            ),
      errorBuilder: (_, _, _) => onError,
    );
    final sf = context.surface;
    Widget art = SurfaceClip(
      // Esquina del estilo elegido (plan 2 · 02.31): recta en Pixel, suave
      // en Anime, biselada en Gatsby; en las miniaturas, más chica.
      radius: size > 100
          ? sf.coverRadius
          : math.min(sf.tileRadius * 0.75, size * 0.16),
      child: Container(
        width: size,
        height: size,
        color: bg,
        child: high
            ? img(track.thumbHigh, img(track.thumb, fallback))
            : img(track.thumbFor(px), img(track.thumb, fallback)),
      ),
    );
    if (heroTag != null) art = Hero(tag: heroTag!, child: art);
    return art;
  }
}

/// Nota personal sobre una canción (plan 2 · 06.41): solo la ve la
/// persona que la escribe, y viaja con su perfil.
Future<void> editNote(BuildContext context, Track track) async {
  final lib = context.read<Library>();
  final c = TextEditingController(text: lib.noteOf(track) ?? '');
  final saved = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Nota sobre «${track.title}»'),
      content: TextField(
        controller: c,
        autofocus: true,
        maxLines: 5,
        minLines: 2,
        maxLength: Library.noteMax,
        decoration: const InputDecoration(
          hintText: 'Por ejemplo: la del cumpleaños de mi abuela',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(c.text),
          child: const Text('Guardar'),
        ),
      ],
    ),
  );
  c.dispose();
  if (saved == null) return;
  lib.setNote(track, saved);
}

/// Etiquetas propias de una canción (plan 2 · 06.42), como «para correr».
Future<void> editTags(BuildContext context, Track track) =>
    showDialog<void>(context: context, builder: (_) => _TagsDialog(track));

class _TagsDialog extends StatefulWidget {
  const _TagsDialog(this.track);
  final Track track;

  @override
  State<_TagsDialog> createState() => _TagsDialogState();
}

class _TagsDialogState extends State<_TagsDialog> {
  late final Library _lib = context.read<Library>();
  late final Set<String> _all = _lib.tags.keys.toSet();
  late final Set<String> _on = _lib.tagsOf(widget.track);
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _add() {
    final v = _c.text.trim();
    if (v.isEmpty) return;
    setState(() {
      _all.add(v);
      _on.add(v);
      _c.clear();
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Etiquetas de «${widget.track.title}»'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_all.isNotEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in _all.toList()..sort())
                  FilterChip(
                    label: Text(t),
                    selected: _on.contains(t),
                    onSelected: (v) =>
                        setState(() => v ? _on.add(t) : _on.remove(t)),
                  ),
              ],
            ),
          TextField(
            controller: _c,
            maxLength: Library.tagMax,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _add(),
            decoration: InputDecoration(
              labelText: 'Etiqueta nueva',
              hintText: 'Por ejemplo: para correr',
              suffixIcon: IconButton(
                tooltip: 'Agregar etiqueta',
                icon: const Icon(Icons.add),
                onPressed: _add,
              ),
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: () {
          final pending = _c.text.trim();
          _lib.setTags(widget.track, {..._on, if (pending.isNotEmpty) pending});
          Navigator.of(context).pop();
        },
        child: const Text('Guardar'),
      ),
    ],
  );
}

/// Canciones para el mosaico de una lista (plan 2 · 02.45): las primeras
/// cuatro con portadas distintas. Con menos de cuatro, no hay mosaico.
List<Track> mosaicPicks(List<Track> tracks) {
  final seen = <String>{};
  final out = <Track>[];
  for (final t in tracks) {
    if (seen.add(t.thumb)) out.add(t);
    if (out.length == 4) return out;
  }
  return const [];
}

/// Portada de una lista: mosaico 2×2 si tiene al menos cuatro portadas
/// distintas, si no la primera canción o el ícono.
class PlaylistCover extends StatelessWidget {
  const PlaylistCover(this.tracks, {super.key, this.size = 48});
  final List<Track> tracks;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (tracks.isEmpty) return const IconPlate(Icons.queue_music);
    final four = mosaicPicks(tracks);
    if (four.isEmpty) return Artwork(tracks.first, size: size);
    final half = size / 2;
    final sf = context.surface;
    return ExcludeSemantics(
      child: SurfaceClip(
        radius: math.min(sf.tileRadius * 0.75, size * 0.16),
        child: SizedBox(
          width: size,
          height: size,
          child: Wrap(
            children: [for (final t in four) ClipRect(child: _Square(t, half))],
          ),
        ),
      ),
    );
  }
}

class _Square extends StatelessWidget {
  const _Square(this.track, this.size);
  final Track track;
  final double size;

  @override
  Widget build(BuildContext context) {
    final px = (size * MediaQuery.devicePixelRatioOf(context)).round();
    return Container(
      width: size,
      height: size,
      color: placeholderColor(
        track.artist.isEmpty ? track.title : track.artist,
        Theme.of(context).brightness,
      ),
      child: Image(
        image: CachedNetImage.of(track.thumbFor(px), px: px),
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      ),
    );
  }
}

/// Portada que viaja entre pantallas. Sin [tag] se muestra quieta.
class CoverHero extends StatelessWidget {
  const CoverHero({super.key, required this.tag, required this.child});
  final Object? tag;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      tag == null ? child : Hero(tag: tag!, child: child);
}

/// Fila de canción. [onTap] reproduce; el menú añade a la cola o favoritos.
class TrackTile extends StatelessWidget {
  const TrackTile({
    super.key,
    required this.track,
    required this.onTap,
    this.autofocus = false,
    this.onLongPress,
    this.selected,
    this.subtitleExtra,
    this.index,
    this.plays = 0,
  });
  final Track track;
  final VoidCallback onTap;
  final bool autofocus;

  /// Mantener pulsado (p. ej. para empezar a seleccionar).
  final VoidCallback? onLongPress;

  /// En modo selección: true/false muestra la casilla; null = normal.
  final bool? selected;

  /// Texto extra tras el artista (p. ej. el estilo).
  final String? subtitleExtra;

  /// Lugar en la lista y veces que la escuchaste: con eso cada estilo arma
  /// su etiqueta (rango, puntos, lado del vinilo…).
  final int? index;
  final int plays;

  static Timer? _dwell;
  void _warmOnFocus(bool on, PlayerController p) {
    _dwell?.cancel();
    if (on) {
      _dwell = Timer(const Duration(milliseconds: 600), () => p.warm(track));
    }
  }

  @override
  Widget build(BuildContext context) {
    final player = watchPlayer(context);
    final lib = context.watch<Library>();
    final dl = context.watch<Downloads>();
    final isCurrent = sameSong(player.current, track);
    final sel = selected;
    final scheme = Theme.of(context).colorScheme;
    final look = SkinLook.of(context);
    final fx = look?.fx;
    final sf = context.surface;
    final framed = fx != null && fx.border > 0;
    final tag = index == null ? null : look?.tag(index!, plays);
    final active = sel == null && isCurrent;
    final tile = ListTile(
      autofocus: autofocus,
      selected: sel ?? isCurrent,
      selectedTileColor: active
          ? sf.tonal.withValues(alpha: framed ? 1 : 0.7)
          : null,
      tileColor: framed ? sf.cardColor : null,
      shape: framed || active
          ? sf.shape(
              sf.tileRadius,
              framed
                  ? BorderSide(
                      color: active ? scheme.primary : sf.line,
                      width: sf.lineWidth,
                    )
                  : BorderSide.none,
            )
          : null,
      onLongPress: onLongPress,
      // Con control remoto o teclado: si el foco se queda, se prepara.
      onFocusChange: (on) => _warmOnFocus(on, player),
      leading: sel == null
          ? (isCurrent
                ? Stack(
                    alignment: Alignment.center,
                    children: [
                      Opacity(opacity: 0.45, child: Artwork(track)),
                      PlayingBars(size: 20, color: scheme.primary),
                    ],
                  )
                : Artwork(track))
          : Stack(
              alignment: Alignment.center,
              children: [
                Opacity(opacity: sel ? 0.35 : 1, child: Artwork(track)),
                Icon(
                  sel ? Icons.check_circle : Icons.radio_button_unchecked,
                  semanticLabel: sel ? 'Seleccionada' : 'Sin seleccionar',
                ),
              ],
            ),
      title: Row(
        children: [
          if (tag != null) _SkinTag(tag, look!),
          Expanded(
            child: Text(
              track.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: active
                  ? const TextStyle(fontWeight: FontWeight.bold)
                  : null,
            ),
          ),
        ],
      ),
      subtitle: Text(
        subtitleExtra == null
            ? track.artist
            : '${track.artist} · $subtitleExtra',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: sel != null
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Anillo de progreso que se convierte en check al terminar.
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  transitionBuilder: (c, a) =>
                      ScaleTransition(scale: a, child: c),
                  child: dl.isDownloading(track)
                      ? Padding(
                          key: const ValueKey('dl'),
                          padding: const EdgeInsets.only(right: 8),
                          child: SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              value: dl.progress[track.id],
                            ),
                          ),
                        )
                      : dl.isDownloaded(track)
                      ? const Padding(
                          key: ValueKey('ok'),
                          padding: EdgeInsets.only(right: 8),
                          child: Icon(
                            Icons.download_done,
                            size: 18,
                            semanticLabel: 'Descargada',
                          ),
                        )
                      : const SizedBox(key: ValueKey('none')),
                ),
                if (track.durationSec > 0)
                  Text(
                    fmtDuration(track.duration),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                PopupMenuButton<String>(
                  tooltip: 'Opciones',
                  onSelected: (v) {
                    final p = context.read<PlayerController>();
                    switch (v) {
                      case 'next':
                        p.playNext(track);
                      case 'queue':
                        p.addToQueue(track);
                      case 'fav':
                        lib.toggleFavorite(track);
                      case 'list':
                        addToPlaylistSheet(context, track);
                      case 'dl':
                        dl.download(track);
                      case 'undl':
                        dl.remove(track);
                      case 'link':
                        copyTrackLink(context, track);
                      case 'share':
                        shareTrack(track);
                      case 'artist':
                        openArtist(context, track.artist);
                      case 'follow':
                        lib.toggleFollow(track.artist);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              lib.isFollowing(track.artist)
                                  ? 'Ahora seguís a ${track.artist}'
                                  : 'Dejaste de seguir a ${track.artist}',
                            ),
                          ),
                        );
                      case 'style':
                        pickStyle(context, [track]);
                      case 'hide':
                        hideTrackOrArtist(context, track);
                      case 'versions':
                        showVersions(context, track);
                      case 'note':
                        editNote(context, track);
                      case 'tags':
                        editTags(context, track);
                    }
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'next',
                      child: Text('Reproducir a continuación'),
                    ),
                    const PopupMenuItem(
                      value: 'queue',
                      child: Text('Añadir a la cola'),
                    ),
                    const PopupMenuItem(
                      value: 'list',
                      child: Text('Añadir a una lista'),
                    ),
                    if (track.isSong && track.artist.isNotEmpty) ...[
                      const PopupMenuItem(
                        value: 'artist',
                        child: Text('Ir al artista'),
                      ),
                      PopupMenuItem(
                        value: 'follow',
                        child: Text(
                          lib.isFollowing(track.artist)
                              ? 'Dejar de seguir a ${track.artist}'
                              : 'Seguir a ${track.artist}',
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'style',
                        child: Text('Poner estilo'),
                      ),
                      const PopupMenuItem(
                        value: 'versions',
                        child: Text('Otras versiones'),
                      ),
                    ],
                    const PopupMenuItem(
                      value: 'tags',
                      child: Text('Etiquetas'),
                    ),
                    PopupMenuItem(
                      value: 'note',
                      child: Text(
                        lib.noteOf(track) == null
                            ? 'Agregar nota'
                            : 'Ver o cambiar nota',
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'share',
                      child: Text('Compartir'),
                    ),
                    if (track.isSong)
                      const PopupMenuItem(
                        value: 'hide',
                        child: Text('No recomendar…'),
                      ),
                    const PopupMenuItem(
                      value: 'link',
                      child: Text('Copiar enlace'),
                    ),
                    PopupMenuItem(
                      value: 'fav',
                      child: Text(
                        lib.isFavorite(track)
                            ? 'Quitar de favoritos'
                            : 'Añadir a favoritos',
                      ),
                    ),
                    if (dl.supported && !dl.isDownloading(track))
                      PopupMenuItem(
                        value: dl.isDownloaded(track) ? 'undl' : 'dl',
                        child: Text(
                          dl.isDownloaded(track)
                              ? 'Borrar descarga'
                              : 'Descargar para escuchar sin conexión',
                        ),
                      ),
                  ],
                ),
              ],
            ),
      onTap: onTap,
    );
    final row = DeviceInfo.form == DeviceForm.tv
        ? Pressable(flat: true, shape: sf.shape(sf.tileRadius), child: tile)
        : tile;
    if (!framed) return row;
    // Filas con marco: separadas entre sí, como fichas.
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      child: row,
    );
  }
}

/// Etiqueta del estilo junto al título: `[01]`, rango S, lado A1…
class _SkinTag extends StatelessWidget {
  const _SkinTag(this.text, this.look);
  final String text;
  final SkinLook look;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Los rangos altos llevan el color invertido, como una medalla.
    final medal = look.fx.tag == RowTag.rango && (text == 'S' || text == 'A');
    return Container(
      margin: const EdgeInsets.only(right: 8),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: ShapeDecoration(
        color: medal ? scheme.primary : null,
        shape: SkinLook.shapeOf(
          look.fx,
          radius: math.min(look.fx.radius, 5),
          side: BorderSide(color: scheme.primary.withValues(alpha: 0.7)),
        ),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          fontFamily: look.opts.skin.font,
          color: medal ? scheme.onPrimary : scheme.primary,
        ),
      ),
    );
  }
}

/// Estado vacío con salida (plan 2 · 11.31): ícono, texto y, si se da,
/// un botón que lleva a hacer algo.
class EmptyState extends StatelessWidget {
  const EmptyState(
    this.icon,
    this.text, {
    super.key,
    this.actionLabel,
    this.onAction,
  });
  final IconData icon;
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// Acción típica: ir a Buscar desde cualquier pantalla.
  static void goSearch(BuildContext context) {
    Navigator.of(context).popUntil((r) => r.isFirst);
    shellTab.value = 1;
  }

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 56, color: Theme.of(context).colorScheme.outline),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        if (actionLabel != null && onAction != null) ...[
          const SizedBox(height: 16),
          FilledButton.tonal(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ],
    ),
  );
}

/// Abre el menú de compartir del sistema con el enlace de la canción.
Future<void> shareTrack(Track t) async {
  final url = t.isSong
      ? 'https://music.youtube.com/watch?v=${t.id}'
      : (t.url ?? '');
  if (url.isEmpty) return;
  await SharePlus.instance.share(
    ShareParams(text: '${t.title} · ${t.artist}\n$url', subject: t.title),
  );
}

/// Copia el enlace de YouTube Music de la canción.
void copyTrackLink(BuildContext context, Track t) {
  final url = t.isSong
      ? 'https://music.youtube.com/watch?v=${t.id}'
      : (t.url ?? '');
  if (url.isEmpty) return;
  Clipboard.setData(ClipboardData(text: url));
  ScaffoldMessenger.of(context)
      .showSnackBar(const SnackBar(content: Text('Enlace copiado')));
}

/// Envoltura que encoge un poco al presionar y crece al recibir foco (TV),
/// respetando "Quitar animaciones" del sistema.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    this.shape,
    this.flat = false,
  });
  final Widget child;

  /// Silueta del aro de foco en la TV; si falta, la de las tarjetas.
  final OutlinedBorder? shape;

  /// Filas de una lista: el foco no crece ni da sombra; pinta el fondo y
  /// lleva el aro por dentro, sin tapar a las vecinas.
  final bool flat;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;
  bool _focus = false;
  double _width = 0;

  @override
  Widget build(BuildContext context) {
    final still = context.reduceMotion;
    final tv = DeviceInfo.form == DeviceForm.tv;
    final tk = context.tokens;
    // Foco de TV (03.22): crece 8 %, borde claro y sombra; en táctil
    // encoge al presionar (respuesta inmediata, 03.23).
    // Elementos anchos (tarjeta destacada) crecen poco para no salirse.
    final wideItem = _width > 480;
    final scale = still
        ? 1.0
        : (_down
              ? SonoraTokens.pressScale
              // Solo en la TV: en el celular la pieza con foco quedaría
              // corrida de la grilla.
              : (_focus && tv && !widget.flat
                    ? (wideItem ? 1.015 : SonoraTokens.focusScale)
                    : 1.0));
    Widget child = widget.child;
    if (tv) {
      final shape = widget.shape ?? context.surface.shape();
      child = DecoratedBox(
        decoration: ShapeDecoration(
          shape: shape,
          color: _focus && widget.flat ? context.surface.tonal : null,
          shadows: _focus && !widget.flat
              ? const [
                  BoxShadow(
                    color: Color(0x99000000),
                    blurRadius: 24,
                    offset: Offset(0, 10),
                  ),
                ]
              : null,
        ),
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          // El aro va por fuera: no tapa la portada ni el texto.
          decoration: ShapeDecoration(
            shape: shape.copyWith(
              side: BorderSide(
                color: _focus ? tk.focusColor : Colors.transparent,
                width: _focus ? 3.5 : 0,
                strokeAlign: widget.flat
                    ? BorderSide.strokeAlignInside
                    : BorderSide.strokeAlignOutside,
              ),
            ),
          ),
          child: child,
        ),
      );
    }
    final content = child;
    child = LayoutBuilder(
      builder: (_, c) {
        _width = c.maxWidth.isFinite ? c.maxWidth : 0;
        return content;
      },
    );
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (f) => setState(() => _focus = f),
      child: Listener(
        onPointerDown: (_) => setState(() => _down = true),
        onPointerUp: (_) => setState(() => _down = false),
        onPointerCancel: (_) => setState(() => _down = false),
        child: AnimatedScale(
          scale: scale,
          duration: tv ? SonoraTokens.medium : SonoraTokens.fast,
          curve: tv ? Curves.easeOutBack : SonoraTokens.enter,
          child: child,
        ),
      ),
    );
  }
}

/// Inicial del perfil. Conserva el color de la persona y se integra al
/// estilo con un aro del acento.
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({
    super.key,
    required this.name,
    required this.color,
    this.size = 46,
  });
  final String name;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final sf = context.surface;
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(3.5),
      decoration: ShapeDecoration(
        shape: CircleBorder(side: BorderSide(color: sf.accent, width: 1.5)),
      ),
      child: DecoratedBox(
        decoration: ShapeDecoration(color: color, shape: const CircleBorder()),
        child: Center(
          child: Text(
            name.isEmpty ? '?' : name.characters.first.toUpperCase(),
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              color: contrastRatio(Colors.white, color) >= 2.2
                  ? Colors.white
                  : Colors.black87,
              fontWeight: FontWeight.bold,
              fontSize: size * 0.38,
              height: 1,
            ),
          ),
        ),
      ),
    );
  }
}

/// Indicador animado de "sonando" (tres barras). Quieto si está en pausa
/// o si el sistema pide quitar animaciones.
class PlayingBars extends StatefulWidget {
  const PlayingBars({super.key, this.size = 16, this.color});
  final double size;
  final Color? color;

  @override
  State<PlayingBars> createState() => _PlayingBarsState();
}

class _PlayingBarsState extends State<PlayingBars>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final playing = context.select<PlayerController, bool>((p) => p.playing);
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (playing && !still) {
      if (!_c.isAnimating) _c.repeat();
    } else {
      _c.stop();
    }
    final color = widget.color ?? Theme.of(context).colorScheme.primary;
    final s = widget.size;
    return Semantics(
      label: 'Sonando',
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) => SizedBox(
          width: s,
          height: s,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final ph in const [0.0, 0.33, 0.66])
                Container(
                  width: s / 4.5,
                  height:
                      s *
                      (0.3 +
                          0.7 *
                              (0.5 +
                                      0.5 *
                                          math.sin(
                                            2 * math.pi * (_c.value + ph),
                                          ))
                                  .abs()),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(1.5),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Aparición escalonada de elementos de una lista (fundido + leve subida).
/// Solo anima los primeros 12 para no retrasar listas largas.
class Stagger extends StatefulWidget {
  const Stagger({super.key, required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  State<Stagger> createState() => _StaggerState();
}

class _StaggerState extends State<Stagger> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );

  @override
  void initState() {
    super.initState();
    if (widget.index >= 12) {
      _c.value = 1;
    } else {
      Future.delayed(Duration(milliseconds: 35 * widget.index), () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      return widget.child;
    }
    final a = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
    return FadeTransition(
      opacity: a,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, 0.15),
          end: Offset.zero,
        ).animate(a),
        child: widget.child,
      ),
    );
  }
}

/// Ruta que sube desde abajo (mini reproductor → pantalla completa).
Route<T> slideUpRoute<T>(Widget page) => PageRouteBuilder<T>(
  transitionDuration: const Duration(milliseconds: 380),
  reverseTransitionDuration: const Duration(milliseconds: 300),
  pageBuilder: (_, _, _) => page,
  transitionsBuilder: (_, a, _, child) {
    final c = CurvedAnimation(
      parent: a,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return SlideTransition(
      position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(c),
      child: child,
    );
  },
);

/// «No recomendar»: oculta la canción o al artista de radios y sugerencias,
/// con deshacer (plan 2 · 01.55).
Future<void> hideTrackOrArtist(BuildContext context, Track t) async {
  final lib = context.read<Library>();
  final kind = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.music_off),
            title: Text('No recomendar «${t.title}»'),
            onTap: () => Navigator.pop(ctx, 'track'),
          ),
          if (t.artist.isNotEmpty)
            ListTile(
              leading: const Icon(Icons.person_off),
              title: Text('No recomendar a ${t.artist}'),
              onTap: () => Navigator.pop(ctx, 'artist'),
            ),
        ],
      ),
    ),
  );
  if (kind == null) return;
  final value = kind == 'track' ? t.id : t.artist;
  final label = kind == 'track' ? '${t.title} · ${t.artist}' : t.artist;
  lib.block(kind, value, label: label);
  Undo.push(
    kind == 'track'
        ? 'No vas a ver «${t.title}» en radios ni sugerencias'
        : 'No vas a ver a ${t.artist} en radios ni sugerencias',
    () => lib.block(kind, value, on: false),
  );
}

/// Otras versiones de una canción (en vivo, acústica, remix…), para
/// escucharla de otra forma (plan 2 · 01.44).
Future<void> showVersions(BuildContext context, Track track) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => VersionsSheet(track: track),
    );

class VersionsSheet extends StatefulWidget {
  const VersionsSheet({super.key, required this.track});
  final Track track;

  @override
  State<VersionsSheet> createState() => _VersionsSheetState();
}

class _VersionsSheetState extends State<VersionsSheet> {
  late final Future<List<SongVersion>> _found = _search();

  Future<List<SongVersion>> _search() async {
    final src = context.read<MusicSource>();
    final t = widget.track;
    final q = '${Versions.base(t.title)} ${t.artist}'.trim();
    final results = await Future.wait([
      src.searchAside(q).catchError((Object _) => <Track>[]),
      src.searchAside('$q en vivo').catchError((Object _) => <Track>[]),
    ]);
    return Versions.among(t, [...results[0], ...results[1]]);
  }

  void _play(Track v) {
    final p = context.read<PlayerController>();
    // Si es la que suena, se cambia en el lugar y la cola sigue igual.
    if (sameSong(p.current, widget.track)) {
      p.playNext(v);
      unawaited(p.next());
    } else {
      unawaited(p.playTrack(v, from: 'Otras versiones'));
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.7,
      ),
      child: FutureBuilder<List<SongVersion>>(
        future: _found,
        builder: (context, snap) {
          final title = Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              'Otras versiones de «${widget.track.title}»',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          );
          if (snap.connectionState != ConnectionState.done) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                title,
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: CircularProgressIndicator(),
                ),
              ],
            );
          }
          final list = snap.data ?? const [];
          return ListView(
            shrinkWrap: true,
            children: [
              title,
              if (list.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('No encontré otras versiones de esta canción.'),
                ),
              for (final v in list)
                ListTile(
                  leading: Artwork(v.track),
                  title: Text(v.track.title),
                  subtitle: Text(
                    [
                      v.kind,
                      v.track.artist,
                      if (v.track.durationSec > 0)
                        fmtDuration(v.track.duration),
                    ].join(' · '),
                  ),
                  trailing: const Icon(Icons.play_arrow),
                  onTap: () => _play(v.track),
                ),
            ],
          );
        },
      ),
    ),
  );
}
