import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/db.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/models.dart';

void main() {
  test('nota por canción y por perfil (06.41)', () async {
    SharedPreferences.setMockInitialValues({});
    final lib = Library();
    await lib.load(db: LibraryDb.memory());
    const t = Track(id: 'n1', title: 'Gracias a la vida', artist: 'Violeta');
    expect(lib.noteOf(t), isNull);
    lib.setNote(t, '  la del cumpleaños  ');
    expect(lib.noteOf(t), 'la del cumpleaños');

    final yo = lib.current!;
    final otra = lib.addProfile('Mamá');
    lib.selectProfile(otra);
    expect(lib.noteOf(t), isNull, reason: 'cada persona tiene las suyas');
    lib.selectProfile(yo);
    expect(lib.noteOf(t), 'la del cumpleaños');

    lib.setNote(t, 'x' * 900);
    expect(lib.noteOf(t)!.length, Library.noteMax);
    lib.setNote(t, '   ');
    expect(lib.noteOf(t), isNull);
  });
}
