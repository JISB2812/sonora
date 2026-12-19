import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/models.dart';

const a = Track(id: 'a', title: 'A', artist: 'X');
const b = Track(id: 'b', title: 'B', artist: 'Y');
const c = Track(id: 'c', title: 'C', artist: 'Z');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('grafo de co-escucha: suma, vecinas y desvanecimiento', () async {
    SharedPreferences.setMockInitialValues({});
    final lib = Library();
    await lib.load();
    lib.addToHistory(a);
    lib.addToHistory(b);
    lib.addToHistory(a);
    lib.addToHistory(c);
    final pid = lib.current!.id;
    final n = lib.db.coNeighbors(pid, ['a']);
    // a↔b dos veces (a→b y b→a), a↔c una.
    expect(n['b']!, closeTo(2, 0.01));
    expect(n['c']!, closeTo(1, 0.01));
    expect(n.containsKey('a'), isFalse);
    expect(
      LibraryDb.decayed(4, 0, 30 * Duration.millisecondsPerDay),
      closeTo(2, 0.001),
    );
  });
}
