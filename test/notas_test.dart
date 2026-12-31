import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/csv_export.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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

  test('etiquetas propias (06.42)', () async {
    SharedPreferences.setMockInitialValues({});
    final lib = Library();
    await lib.load(db: LibraryDb.memory());
    const a = Track(id: 'e1', title: 'Uno', artist: 'X');
    const b = Track(id: 'e2', title: 'Dos', artist: 'Y');
    lib.setTags(a, ['para correr', 'Mañanas']);
    lib.setTags(b, ['Para correr ']);
    expect(lib.tags, {'Mañanas': 1, 'para correr': 2});
    expect(lib.tagsOf(a), {'para correr', 'Mañanas'});
    expect(lib.tagged('para correr').map((t) => t.id), ['e1', 'e2']);
    lib.setTags(a, ['Mañanas']);
    expect(lib.tags['para correr'], 1);
    lib.deleteTag('Mañanas');
    expect(lib.tagsOf(a), isEmpty);
    expect(lib.tags.keys, ['para correr']);
  });

  test('buscar encuentra por etiqueta y por nota', () async {
    SharedPreferences.setMockInitialValues({});
    final lib = Library();
    await lib.load(db: LibraryDb.memory());
    const a = Track(id: 'b1', title: 'Uno', artist: 'X');
    const b = Track(id: 'b2', title: 'Dos', artist: 'Y');
    lib.addToHistory(b);
    lib.setTags(a, ['para correr']);
    lib.setNote(b, 'la del cumpleaños de la abuela');
    expect(lib.searchLocal('correr').map((t) => t.id), ['b1']);
    expect(lib.searchLocal('cumpleanos').map((t) => t.id), ['b2']);
    expect(lib.searchLocal('dos').map((t) => t.id), ['b2']);
  });

  test('la planilla lleva etiquetas y notas', () async {
    SharedPreferences.setMockInitialValues({});
    final lib = Library();
    await lib.load(db: LibraryDb.memory());
    const a = Track(id: 'c1', title: 'Uno', artist: 'X');
    lib
      ..toggleFavorite(a)
      ..setTags(a, ['para correr', 'mañanas'])
      ..setNote(a, 'la de la playa');
    final tags = lib.tagsById, notes = lib.notesById;
    final csv = CsvExport.build(
      plays: const [],
      favorites: lib.favorites,
      playlists: const [],
      tagsOf: (t) => tags[t.id] ?? const {},
      noteOf: (t) => notes[t.id],
    );
    final lines = csv.trim().split('\r\n');
    expect(lines.first, contains('Etiquetas,Nota,Enlace'));
    expect(lines[1], contains('la de la playa'));
    expect(lines[1], contains('para correr'));
    expect(lines[1], contains('mañanas'));
  });
}
