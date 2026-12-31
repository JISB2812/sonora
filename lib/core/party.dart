import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'diag.dart';
import 'models.dart';
import 'music_source.dart';
import 'player_controller.dart';

/// Una canción que pidió un invitado.
class PartyRequest {
  PartyRequest(this.who, this.track, this.at);
  final String who;
  final Track track;
  final DateTime at;
}

/// Modo fiesta (plan 2 · 01.29): los invitados, en la misma Wi-Fi, escanean
/// un QR y desde el navegador de su celular buscan canciones y las suman a
/// la cola. No instalan nada ni necesitan cuenta. La página la sirve este
/// equipo en el puerto de Connect, con una clave al azar que cambia cada vez
/// que se abre la fiesta.
class PartyService extends ChangeNotifier {
  PartyService(this.player, this.source, {Random? random, this.now = _clock})
    : _rnd = random ?? Random.secure();

  final PlayerController player;
  final MusicSource source;
  final Random _rnd;
  final DateTime Function() now;
  static DateTime _clock() => DateTime.now();

  /// Tiempo mínimo entre dos pedidos de un mismo invitado.
  static const gap = Duration(seconds: 15);

  /// Canciones de un mismo invitado que pueden esperar en la cola a la vez.
  static const maxWaiting = 3;

  String? _token;
  bool get on => _token != null;
  String? get token => _token;

  /// Pedidos de esta fiesta, el último primero.
  final List<PartyRequest> requests = [];

  /// Lo que se mostró en las búsquedas de los invitados: solo se puede pedir
  /// eso (los datos de la canción no los escribe el invitado).
  final Map<String, Track> _offered = {};
  final Map<String, DateTime> _lastAt = {};

  /// Sin letras ni números que se confunden (0/O, 1/I).
  static const _alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  void start() {
    _token = List.generate(
      8,
      (_) => _alphabet[_rnd.nextInt(_alphabet.length)],
    ).join();
    requests.clear();
    _offered.clear();
    _lastAt.clear();
    Diag.log('fiesta: abierta');
    notifyListeners();
  }

  void stop() {
    if (!on) return;
    _token = null;
    Diag.log('fiesta: cerrada (${requests.length} pedidos)');
    notifyListeners();
  }

  /// Dirección para los invitados (la del QR).
  String url(String ip, int port) => 'http://$ip:$port/fiesta/$_token';

  /// Atiende lo que es de la fiesta. Devuelve false si el pedido es de otro.
  Future<bool> handle(HttpRequest req) async {
    final seg = req.uri.pathSegments;
    if (seg.isEmpty || seg.first != 'fiesta') return false;
    final res = req.response..headers.set('Cache-Control', 'no-store');
    if (!on || seg.length < 2 || seg[1] != _token) {
      res.statusCode = HttpStatus.notFound;
      res.write('Esta fiesta terminó.');
      await res.close();
      return true;
    }
    final action = seg.length > 2 ? seg[2] : '';
    try {
      switch ((req.method, action)) {
        case ('GET', ''):
          res.headers.contentType = ContentType.html;
          res.write(page);
        case ('GET', 'buscar'):
          final q = (req.uri.queryParameters['q'] ?? '').trim();
          _json(res, await _search(q));
        case ('GET', 'cola'):
          _json(res, _queue());
        case ('POST', 'pedir'):
          final body = await utf8.decoder.bind(req).join();
          final ip = req.connectionInfo?.remoteAddress.address ?? '';
          final (code, msg) = _ask(ip, body);
          res.statusCode = code;
          _json(res, {'msg': msg});
        default:
          res.statusCode = HttpStatus.notFound;
      }
    } catch (e) {
      Diag.log('fiesta: pedido con error ($e)');
      res.statusCode = HttpStatus.internalServerError;
    }
    await res.close();
    return true;
  }

  void _json(HttpResponse res, Object data) {
    res.headers.contentType = ContentType.json;
    res.write(jsonEncode(data));
  }

  Future<List<Map<String, Object>>> _search(String q) async {
    if (q.isEmpty || q.length > 80) return const [];
    final found = await source.searchAside(q);
    final out = <Map<String, Object>>[];
    for (final t in found.where((t) => t.isSong).take(12)) {
      _offered.remove(t.id);
      _offered[t.id] = t;
      out.add({'id': t.id, 't': t.title, 'a': t.artist, 'd': t.durationSec});
    }
    while (_offered.length > 500) {
      _offered.remove(_offered.keys.first);
    }
    return out;
  }

  Map<String, Object?> _queue() {
    final c = player.current;
    final next = player.queue.skip(player.index + 1).take(10).toList();
    String? who(Track t) =>
        requests.where((r) => r.track.id == t.id).map((r) => r.who).firstOrNull;
    return {
      'now': c == null ? null : {'t': c.title, 'a': c.artist},
      'next': [
        for (final t in next) {'t': t.title, 'a': t.artist, 'w': ?who(t)},
      ],
    };
  }

  /// Valida y suma un pedido. Devuelve el código HTTP y el aviso para el
  /// invitado.
  @visibleForTesting
  (int, String) ask(String ip, String body) => _ask(ip, body);

  (int, String) _ask(String ip, String body) {
    Map<String, dynamic> j;
    try {
      j = jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {
      return (HttpStatus.badRequest, 'Pedido ilegible.');
    }
    final t = _offered[j['id']];
    if (t == null) {
      return (HttpStatus.badRequest, 'Buscá la canción y pedila de nuevo.');
    }
    final raw = '${j['who'] ?? ''}'.trim();
    final who = raw.isEmpty
        ? 'Invitado'
        : raw.substring(0, min(raw.length, 24));
    final at = now();
    final last = _lastAt[ip];
    if (last != null && at.difference(last) < gap) {
      final s = (gap - at.difference(last)).inSeconds + 1;
      return (HttpStatus.tooManyRequests, 'Esperá $s s para pedir otra.');
    }
    final upcoming = player.queue.skip(player.index + 1).map((t) => t.id);
    if (upcoming.contains(t.id)) {
      return (HttpStatus.conflict, 'Esa ya está en la cola.');
    }
    final mine = requests
        .where((r) => r.who == who && upcoming.contains(r.track.id))
        .length;
    if (mine >= maxWaiting) {
      return (
        HttpStatus.tooManyRequests,
        'Ya tenés $maxWaiting esperando. Pedí otra cuando suene una.',
      );
    }
    _lastAt[ip] = at;
    requests.insert(0, PartyRequest(who, t, at));
    player.addToQueue(t);
    Diag.log('fiesta: $who pidió «${t.title}»');
    notifyListeners();
    return (HttpStatus.ok, '¡Listo! «${t.title}» está en la cola.');
  }

  /// Página para el celular de los invitados. Todo lo que viene del equipo
  /// se pone como texto (nunca como HTML).
  static const page = '''<!doctype html>
<html lang="es"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Sonora · Fiesta</title>
<style>
body{margin:0;font-family:system-ui,sans-serif;background:#111;color:#eee}
header{padding:16px;background:#1d1d1d}h1{margin:0;font-size:20px}
main{padding:12px}input,button{font-size:16px;border-radius:10px;border:0}
input{width:100%;box-sizing:border-box;padding:12px;margin:6px 0;background:#222;color:#eee}
button{padding:10px 14px;background:#8b5cf6;color:#fff}
.row{display:flex;align-items:center;gap:8px;padding:8px 0;border-bottom:1px solid #222}
.row div{flex:1;min-width:0}.t{font-weight:600}.a{color:#aaa;font-size:14px}
#msg{min-height:22px;color:#c4b5fd;margin:6px 0}h2{font-size:16px;margin:18px 0 4px}
</style></head><body>
<header><h1>🎉 Pedí una canción</h1></header>
<main>
<input id="who" placeholder="Tu nombre" maxlength="24">
<form id="f"><input id="q" placeholder="Buscar canción o artista" maxlength="80"></form>
<div id="msg"></div><div id="res"></div>
<h2>Sonando</h2><div id="now"></div><h2>Lo que viene</h2><div id="next"></div>
</main>
<script>
const base=location.pathname.replace(/\\/\$/,'');
const who=document.getElementById('who');
who.value=localStorage.getItem('sonoraWho')||'';
who.onchange=()=>localStorage.setItem('sonoraWho',who.value);
function row(t,a,extra){const r=document.createElement('div');r.className='row';
const d=document.createElement('div');const x=document.createElement('div');x.className='t';x.textContent=t;
const y=document.createElement('div');y.className='a';y.textContent=a;d.append(x,y);r.append(d);if(extra)r.append(extra);return r}
const msg=t=>document.getElementById('msg').textContent=t;
document.getElementById('f').onsubmit=async e=>{e.preventDefault();
const q=document.getElementById('q').value.trim();if(!q)return;msg('Buscando…');
const res=document.getElementById('res');res.textContent='';
try{const l=await (await fetch(base+'/buscar?q='+encodeURIComponent(q))).json();
msg(l.length?'':'No encontré nada.');
for(const s of l){const b=document.createElement('button');b.textContent='Pedir';
b.onclick=async()=>{b.disabled=true;const r=await fetch(base+'/pedir',{method:'POST',
body:JSON.stringify({id:s.id,who:who.value})});msg((await r.json()).msg);load()};
res.append(row(s.t,s.a,b))}}catch(_){msg('No se pudo buscar. ¿Seguís en la Wi-Fi?')}};
async function load(){try{const c=await (await fetch(base+'/cola')).json();
const n=document.getElementById('now');n.textContent='';if(c.now)n.append(row(c.now.t,c.now.a));
const x=document.getElementById('next');x.textContent='';
for(const s of c.next)x.append(row(s.t,s.w?s.a+' · pidió '+s.w:s.a))}catch(_){}}
load();setInterval(load,10000);
</script></body></html>''';
}
