import 'dart:async';

import 'library.dart';
import 'settings.dart';

/// Une ajustes y perfiles (plan 2 · 06.21): cada persona conserva su
/// estilo, diseño del reproductor, color y ecualizador. Al cambiar de
/// perfil se guardan los del anterior y se aplican los del nuevo.
void bindProfileSettings(Library lib, Settings settings) {
  String? pid = lib.current?.id;
  Timer? save;
  var applying = false;

  void saveNow() {
    final id = pid;
    if (id == null || applying) return;
    lib.db.saveProfileSettings(id, settings.profileSnapshot());
  }

  // Al arrancar: si la persona ya tenía ajustes propios, se aplican.
  if (pid != null) {
    final m = lib.db.profileSettings(pid);
    if (m.isEmpty) {
      saveNow();
    } else {
      applying = true;
      settings.applyProfile(m).whenComplete(() => applying = false);
    }
  }

  lib.addListener(() {
    final id = lib.current?.id;
    if (id == pid) return;
    save?.cancel();
    saveNow(); // guarda los del perfil que se deja
    pid = id;
    if (id == null) return;
    final m = lib.db.profileSettings(id);
    if (m.isEmpty) {
      saveNow(); // perfil nuevo: arranca con los ajustes actuales
      return;
    }
    applying = true;
    settings.applyProfile(m).whenComplete(() => applying = false);
  });

  settings.addListener(() {
    if (applying) return;
    save?.cancel();
    save = Timer(const Duration(seconds: 1), saveNow);
  });
}
