import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/library.dart';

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
Future<String?> askPin(BuildContext context, String title) {
  final ctrl = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: const Icon(Icons.lock_outline),
      title: Text(title),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        obscureText: true,
        maxLength: 4,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 28, letterSpacing: 12),
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: const InputDecoration(hintText: '••••', counterText: ''),
        onSubmitted: (v) => Navigator.pop(ctx, v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, ctrl.text),
          child: const Text('Aceptar'),
        ),
      ],
    ),
  );
}

/// Abre el perfil [p], pidiendo su PIN si lo tiene.
Future<bool> unlockProfile(BuildContext context, Profile p) async {
  if (!p.hasPin) return true;
  final pin = await askPin(context, 'PIN de ${p.name}');
  if (pin == null) return false;
  if (p.checkPin(pin)) return true;
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('PIN incorrecto. Prueba otra vez.')),
    );
  }
  return false;
}

/// "¿Quién escucha?": elegir, crear, renombrar o borrar perfiles.
class ProfilesPage extends StatefulWidget {
  const ProfilesPage({super.key});

  @override
  State<ProfilesPage> createState() => _ProfilesPageState();
}

class _ProfilesPageState extends State<ProfilesPage> {
  bool _editing = false;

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
      final b = await askPin(context, 'Repite el PIN');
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
    return Scaffold(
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
              const SizedBox(height: 32),
              Wrap(
                spacing: 24,
                runSpacing: 24,
                alignment: WrapAlignment.center,
                children: [
                  for (final (i, p) in lib.profiles.indexed)
                    _Avatar(
                      autofocus: i == 0,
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
              OutlinedButton(
                onPressed: () => setState(() => _editing = !_editing),
                child: Text(_editing ? 'Listo' : 'Administrar perfiles'),
              ),
            ],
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
  });
  final bool locked;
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
            Container(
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
