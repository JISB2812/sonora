import 'package:flutter/material.dart';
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

/// "¿Quién escucha?": elegir, crear, renombrar o borrar perfiles.
class ProfilesPage extends StatefulWidget {
  const ProfilesPage({super.key});

  @override
  State<ProfilesPage> createState() => _ProfilesPageState();
}

class _ProfilesPageState extends State<ProfilesPage> {
  bool _editing = false;

  Future<void> _edit(Library lib, Profile p) async {
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(p.name),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, 'rename'),
            child: const Text('Cambiar nombre'),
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
    } else if (action == 'delete') {
      lib.deleteProfile(p);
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
                      onTap: () =>
                          _editing ? _edit(lib, p) : lib.selectProfile(p),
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
  });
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
            Text(label, style: const TextStyle(fontSize: 16)),
          ],
        ),
      ),
    );
  }
}
