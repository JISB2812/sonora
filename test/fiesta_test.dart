// Modo fiesta (plan 2 · 01.29): los invitados buscan y piden canciones
// desde el navegador de su celular.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/connect_service.dart';
import 'package:sonora/core/downloads.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/core/party.dart';
import 'package:sonora/core/player_controller.dart';
import 'package:sonora/core/settings.dart';
import 'package:sonora/ui/party_page.dart';

import 'player_controller_test.dart' show FakeEngine, FakeSource;

Track song(String id, String title) =>
    Track(id: id, title: title, artist: 'Los Prisioneros', durationSec: 200);

class PartySource extends FakeSource {
  final searched = <String>[];
  @override
  Future<List<Track>> search(String query) async {
    searched.add(query);
    return [
      song('aaaaaaaaaa1', 'El baile de los que sobran'),
      song('aaaaaaaaaa2', 'Tren al sur'),
      const Track(id: 'r', title: 'Radio', artist: 'X', kind: 'radio'),
    ];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;

  late PlayerController p;
  late PartySource src;
  late PartyService party;
  late HttpServer srv;
  late DateTime clock;
  late String base;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final lib = Library();
    await lib.load(db: LibraryDb.memory());
    final settings = Settings();
    await settings.load();
    src = PartySource();
    p = PlayerController(
      src,
      lib,
      settings,
      Downloads(src, settings, lib.db),
      engine: FakeEngine(),
    );
    clock = DateTime(2026, 12, 31, 23);
    party = PartyService(p, src, random: Random(1), now: () => clock);
    srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    srv.listen((r) async {
      if (!await party.handle(r)) {
        r.response.statusCode = 404;
        await r.response.close();
      }
    });
    party.start();
    base = 'http://127.0.0.1:${srv.port}/fiesta/${party.token}';
  });
  tearDown(() async {
    await srv.close(force: true);
    p.dispose();
  });

  Future<(int, String)> ask(String id, {String who = 'Ana'}) async {
    final r = await http.post(
      Uri.parse('$base/pedir'),
      body: jsonEncode({'id': id, 'who': who}),
    );
    return (r.statusCode, (jsonDecode(r.body) as Map)['msg'] as String);
  }

  test('la página se abre solo con la clave de esta fiesta', () async {
    final ok = await http.get(Uri.parse(base));
    expect(ok.statusCode, 200);
    expect(ok.body, contains('Pedí una canción'));
    expect(ok.headers['content-type'], contains('text/html'));
    final wrong = await http.get(
      Uri.parse('http://127.0.0.1:${srv.port}/fiesta/OTRA'),
    );
    expect(wrong.statusCode, 404);
    party.stop();
    expect((await http.get(Uri.parse(base))).statusCode, 404);
    final other = await http.get(Uri.parse('http://127.0.0.1:${srv.port}/x'));
    expect(other.statusCode, 404, reason: 'lo que no es de la fiesta sigue');
  });

  test('cada fiesta tiene otra clave, sin letras que se confunden', () {
    final first = party.token!;
    party.start();
    expect(party.token, isNot(first));
    expect(party.token, matches(RegExp(r'^[A-HJ-NP-Z2-9]{8}$')));
  });

  test('buscar y pedir: suena o entra a la cola, con quién la pidió', () async {
    final r = await http.get(Uri.parse('$base/buscar?q=prisioneros'));
    final found = jsonDecode(r.body) as List;
    expect(found, hasLength(2), reason: 'solo canciones');
    expect(found.first['t'], 'El baile de los que sobran');
    final (code, msg) = await ask('aaaaaaaaaa1');
    expect(code, 200);
    expect(msg, contains('está en la cola'));
    expect(p.queue.map((t) => t.id), ['aaaaaaaaaa1']);
    expect(party.requests.single.who, 'Ana');
    clock = clock.add(const Duration(seconds: 20));
    final (code2, _) = await ask('aaaaaaaaaa2', who: 'Beto');
    expect(code2, 200);
    final cola = jsonDecode((await http.get(Uri.parse('$base/cola'))).body);
    expect(cola['now']['t'], 'El baile de los que sobran');
    expect(cola['next'].single['w'], 'Beto');
  });

  test('no se puede pedir lo que no salió en una búsqueda', () async {
    final (code, msg) = await ask('inventada01');
    expect(code, 400);
    expect(msg, contains('Buscá'));
    expect(p.queue, isEmpty);
  });

  test('un mismo invitado espera entre pedidos y no llena la cola', () async {
    await http.get(Uri.parse('$base/buscar?q=x'));
    expect((await ask('aaaaaaaaaa1')).$1, 200);
    final (code, msg) = await ask('aaaaaaaaaa2');
    expect(code, 429);
    expect(msg, contains('Esperá'));
    // La que ya está en la cola no se repite.
    clock = clock.add(const Duration(minutes: 1));
    p.playNext(song('bbbbbbbbbb1', 'Otra'));
    p.addToQueue(song('bbbbbbbbbb2', 'Otra más'));
    expect((await ask('aaaaaaaaaa2')).$1, 200);
    clock = clock.add(const Duration(minutes: 1));
    expect((await ask('aaaaaaaaaa2')).$1, 409);
  });

  test('pedido roto: aviso, sin romper nada', () {
    expect(party.ask('1.2.3.4', 'no es json').$1, 400);
    expect(party.ask('1.2.3.4', '[1,2]').$1, 400);
  });

  test('la búsqueda del invitado no cambia la de Buscar', () async {
    await http.get(Uri.parse('$base/buscar?q=${'a' * 81}'));
    expect(src.searched, isEmpty, reason: 'muy larga: no se busca');
    await http.get(Uri.parse('$base/buscar?q=sur'));
    expect(src.searched, ['sur']);
  });

  testWidgets('la pantalla muestra el QR y los pedidos', (t) async {
    final connect = ConnectService(p);
    party.stop();
    await t.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: party),
          ChangeNotifierProvider.value(value: connect),
        ],
        child: const MaterialApp(home: PartyPage()),
      ),
    );
    expect(find.text('Cerrada'), findsOneWidget);
    await t.tap(find.byType(Switch));
    await t.pump();
    expect(party.on, isTrue);
    // Sin Wi-Fi en la prueba: lo avisa en vez del código.
    expect(find.textContaining('Conectá este equipo'), findsOneWidget);
    party.requests.add(PartyRequest('Ana', song('x', 'Tren al sur'), clock));
    party.notifyListeners();
    await t.pump();
    expect(find.text('Tren al sur'), findsOneWidget);
    expect(find.textContaining('pidió Ana'), findsOneWidget);
  });

  testWidgets('el QR se dibuja', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: Center(
          child: SizedBox.square(
            dimension: 200,
            child: QrView(text: 'http://192.168.1.2:47813/fiesta/ABCDEFGH'),
          ),
        ),
      ),
    );
    expect(find.byType(QrView), findsOneWidget);
  });
}
