import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'kit/components.dart';

import '../core/device_form.dart';
import '../core/library.dart';
import '../core/platform.dart';

Future<String?> askName(
  BuildContext context,
  String title, [
  String initial = '',
]) {
  final ctrl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        decoration: const InputDecoration(hintText: 'Nombre'),
        onSubmitted: (v) => Navigator.pop(ctx, v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, ctrl.text),
          child: const Text('Guardar'),
        ),
      ],
    ),
  );
}

/// Pide un PIN de 4 dígitos. Devuelve null si se cancela.
/// Pide un PIN de 4 cifras. Con [check], el diálogo valida sin cerrarse:
/// si es incorrecto tiembla y se limpia (plan 2 · 03.40); devuelve null si
/// [check] pide cortar (demasiados intentos).
Future<String?> askPin(
  BuildContext context,
  String title, {
  bool? Function(String pin)? check,
}) {
  final ctrl = TextEditingController();
  final shake = ShakeController();
  String? error;
  // Sin capturas de pantalla mientras está abierto (plan 2 · 09.30).
  void secure(bool on) {
    if (!isAndroid) return;
    const MethodChannel('sonora/platform')
        .invokeMethod('secure', {'on': on})
        .catchError((_) => null);
  }

  secure(true);
  return showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        void submit(String v) {
          if (check == null) {
            Navigator.pop(ctx, v);
            return;
          }
          final ok = check(v);
          if (ok == true) {
            Navigator.pop(ctx, v);
          } else if (ok == null) {
            Navigator.pop(ctx);
          } else {
            shake.shake();
            ctrl.clear();
            setState(() => error = 'PIN incorrecto. Probá otra vez.');
          }
        }

        return AlertDialog(
          icon: const Icon(Icons.lock_outline),
          title: Text(title),
          content: Shake(
            controller: shake,
            child: TextField(
              controller: ctrl,
              autofocus: true,
              obscureText: true,
              maxLength: 4,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 28, letterSpacing: 12),
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                hintText: '••••',
                counterText: '',
                errorText: error,
              ),
              onSubmitted: submit,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => submit(ctrl.text),
              child: const Text('Confirmar'),
            ),
          ],
        );
      },
    ),
  ).whenComplete(() => secure(false));
}

/// Abre el perfil [p], pidiendo su PIN si lo tiene.
Future<bool> unlockProfile(BuildContext context, Profile p) async {
  if (!p.hasPin) return true;
  final wait = PinGuard.waitFor(p.id);
  if (wait > Duration.zero) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Demasiados intentos. Esperá ${wait.inSeconds + 1} s y probá de nuevo.',
        ),
      ),
    );
    return false;
  }
  var locked = Duration.zero;
  final pin = await askPin(
    context,
    'PIN de ${p.name}',
    check: (v) {
      if (p.checkPin(v)) return true;
      locked = PinGuard.fail(p.id);
      return locked == Duration.zero ? false : null;
    },
  );
  if (pin != null) {
    PinGuard.success(p.id);
    return true;
  }
  if (locked > Duration.zero && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Demasiados intentos. Esperá ${locked.inSeconds} s para reintentar.',
        ),
      ),
    );
  }
  return false;
}

/// Límite de intentos de PIN (plan 2 · 09.36): tras 3 fallos, espera que se
/// duplica (5, 10, 20… s, máximo 5 min).
class PinGuard {
  PinGuard._();

  static final Map<String, (int, DateTime)> _state = {};
  static DateTime Function() now = DateTime.now;

  static Duration waitFor(String id) {
    final s = _state[id];
    if (s == null) return Duration.zero;
    final left = s.$2.difference(now());
    return left.isNegative ? Duration.zero : left;
  }

  static Duration fail(String id) {
    final n = (_state[id]?.$1 ?? 0) + 1;
    final wait = delayFor(n);
    _state[id] = (n, now().add(wait));
    return wait;
  }

  static void success(String id) => _state.remove(id);

  static Duration delayFor(int fails) {
    if (fails < 3) return Duration.zero;
    final s = 5 * (1 << (fails - 3).clamp(0, 6));
    return Duration(seconds: s.clamp(5, 300));
  }
}

/// "¿Quién escucha?": elegir, crear, renombrar o borrar perfiles.
class ProfilesPage extends StatefulWidget {
  const ProfilesPage({super.key});

  /// Cuánto espera la TV antes de entrar con la última persona.
  static const quick = Duration(seconds: 5);

  @override
  State<ProfilesPage> createState() => _ProfilesPageState();
}

class _ProfilesPageState extends State<ProfilesPage>
    with SingleTickerProviderStateMixin {
  bool _editing = false;

  /// TV (plan 2 · 01.28): si nadie toca el control, entra la última persona.
  Profile? _next;
  late final _count =
      AnimationController(
        vsync: this,
        duration: ProfilesPage.quick,
        // Es una espera, no un adorno: dura lo mismo sin animaciones.
        animationBehavior: AnimationBehavior.preserve,
      )..addStatusListener((s) {
        final p = _next;
        if (s != AnimationStatus.completed || p == null || !mounted) return;
        final lib = context.read<Library>();
        if (lib.needsPick && lib.profiles.contains(p)) lib.selectProfile(p);
      });

  @override
  void initState() {
    super.initState();
    if (DeviceInfo.form != DeviceForm.tv) return;
    _next = context.read<Library>().quickResume;
    if (_next == null) return;
    HardwareKeyboard.instance.addHandler(_onKey);
    _count.forward();
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _count.dispose();
    super.dispose();
  }

  bool _onKey(KeyEvent e) {
    if (e is KeyDownEvent) _wait();
    return false;
  }

  /// Alguien está eligiendo: sin apuro.
  void _wait() {
    if (_next == null) return;
    _count.stop();
    setState(() => _next = null);
  }

  Future<void> _edit(Library lib, Profile p) async {
    if (!await unlockProfile(context, p) || !mounted) return;
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(p.name),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, 'rename'),
            child: const Text('Cambiar nombre'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, 'pin'),
            child: Text(p.hasPin ? 'Quitar PIN' : 'Poner PIN (4 dígitos)'),
          ),
          if (lib.profiles.length > 1)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, 'delete'),
              child: const Text(
                'Borrar perfil y su historial',
                style: TextStyle(color: Colors.redAccent),
              ),
            ),
        ],
      ),
    );
    if (!mounted) return;
    if (action == 'rename') {
      final n = await askName(context, 'Cambiar nombre', p.name);
      if (n != null) lib.renameProfile(p, n);
    } else if (action == 'pin') {
      if (p.hasPin) {
        lib.setProfilePin(p, null);
        return;
      }
      final a = await askPin(context, 'Nuevo PIN para ${p.name}');
      if (a == null || a.length != 4 || !mounted) return;
      final b = await askPin(context, 'Repetí el PIN');
      if (!mounted) return;
      if (a == b) {
        lib.setProfilePin(p, a);
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('PIN guardado')));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Los PIN no coinciden. No se guardó.')),
        );
      }
    } else if (action == 'delete') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('¿Borrar el perfil ${p.name}?'),
          content: const Text(
            'Se borran su historial, favoritos y listas. No se puede deshacer.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Borrar perfil'),
            ),
          ],
        ),
      );
      if (ok == true) lib.deleteProfile(p);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<Library>();
    final next = _next;
    return Listener(
      onPointerDown: (_) => _wait(),
      child: Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _editing ? 'Administrar perfiles' : '¿Quién escucha?',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                if (next != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: AnimatedBuilder(
                      animation: _count,
                      builder: (_, _) => Text(
                        'Entra ${next.name} en '
                        '${(ProfilesPage.quick.inSeconds * (1 - _count.value)).ceil()} s. '
                        'Tocá cualquier botón para elegir.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                const SizedBox(height: 32),
                Wrap(
                  spacing: 24,
                  runSpacing: 24,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final (i, p) in lib.profiles.indexed)
                      _Avatar(
                        autofocus: next == null ? i == 0 : p == next,
                        ring: p == next ? _count : null,
                        label: p.name,
                        color: Color(p.color),
                        icon: _editing ? Icons.edit : null,
                        locked: p.hasPin,
                        onTap: () async {
                          if (_editing) return _edit(lib, p);
                          if (await unlockProfile(context, p)) {
                            lib.selectProfile(p);
                          }
                        },
                      ),
                    _Avatar(
                      label: 'Añadir',
                      color: Colors.white24,
                      icon: Icons.add,
                      onTap: () async {
                        final n = await askName(context, 'Nuevo perfil');
                        if (n != null) lib.addProfile(n);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 32),
                TextButton.icon(
                  icon: const Icon(Icons.person_outline),
                  label: const Text('Entrar como invitado'),
                  onPressed: () {
                    lib.startGuest();
                    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Modo invitado: lo que escuches se borra al cambiar de perfil',
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () => setState(() => _editing = !_editing),
                  child: Text(_editing ? 'Listo' : 'Administrar perfiles'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({
    required this.label,
    required this.color,
    required this.onTap,
    this.icon,
    this.autofocus = false,
    this.locked = false,
    this.ring,
  });
  final bool locked;

  /// Cuenta regresiva alrededor del avatar.
  final Animation<double>? ring;
  final String label;
  final Color color;
  final IconData? icon;
  final VoidCallback onTap;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      autofocus: autofocus,
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      focusColor: Colors.white24,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          children: [
            CustomPaint(
              foregroundPainter: ring == null ? null : _Ring(ring!),
              child: Container(
                width: 112,
                height: 112,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(16),
                ),
                alignment: Alignment.center,
                child: icon != null
                    ? Icon(icon, size: 48, color: Colors.white)
                    : Text(
                        label.characters.first.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 48,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (locked) ...[
                  const Icon(Icons.lock, size: 14, semanticLabel: 'Con PIN'),
                  const SizedBox(width: 4),
                ],
                Text(label, style: const TextStyle(fontSize: 16)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Ring extends CustomPainter {
  _Ring(this.t) : super(repaint: t);
  final Animation<double> t;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).inflate(3),
          const Radius.circular(19),
        ),
      );
    final m = path.computeMetrics().first;
    canvas.drawPath(
      m.extractPath(m.length * t.value, m.length),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(_Ring old) => old.t != t;
}
