import 'dart:math';

/// Código que se muestra en este equipo para dejar entrar a otro
/// (plan 2 · 09.23). Hay uno solo a la vez, vence a los 2 minutos y con 5
/// errores se anula y hay que esperar.
class PairCodes {
  PairCodes({this.now = DateTime.now});

  final DateTime Function() now;
  static final _rnd = Random.secure();
  static const life = Duration(minutes: 2);
  static const maxFails = 5;

  PairCode? _active;
  int _fails = 0, _locks = 0;
  DateTime? _lockedUntil;

  /// El código a la vista, si todavía vale.
  PairCode? get active =>
      _active != null && now().isBefore(_active!.until) ? _active : null;

  bool get locked => _lockedUntil != null && now().isBefore(_lockedUntil!);

  /// Código para [id]. Null si hay que esperar: otro equipo está entrando o
  /// hubo demasiados errores.
  PairCode? request(String id, String name) {
    if (id.isEmpty || locked) return null;
    final a = active;
    if (a != null) return a.id == id ? a : null;
    _fails = 0;
    return _active = PairCode(
      id,
      name,
      _rnd.nextInt(1000000).toString().padLeft(6, '0'),
      now().add(life),
    );
  }

  /// Si [code] es el que se ve en pantalla, lo gasta y acepta a [id].
  bool verify(String id, String code) {
    final a = active;
    if (a == null || a.id != id) return false;
    if (_same(a.code, code)) {
      _active = null;
      _locks = 0;
      return true;
    }
    if (++_fails >= maxFails) {
      _active = null;
      _lockedUntil = now().add(Duration(minutes: 1 << min(_locks++, 4)));
    }
    return false;
  }

  void cancel() => _active = null;

  /// Permiso que se guarda en el otro equipo después del código.
  static String newToken() => List.generate(
    24,
    (_) => _rnd.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();

  static bool sameToken(String? a, String? b) =>
      a != null && b != null && a.isNotEmpty && _same(a, b);

  /// Compara sin que el tiempo de respuesta delate cuánto se acertó.
  static bool _same(String a, String b) {
    if (a.length != b.length) return false;
    var d = 0;
    for (var i = 0; i < a.length; i++) {
      d |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return d == 0;
  }
}

class PairCode {
  const PairCode(this.id, this.name, this.code, this.until);
  final String id;
  final String name;
  final String code;
  final DateTime until;

  /// «123 456», más fácil de leer desde el sillón.
  String get spaced => '${code.substring(0, 3)} ${code.substring(3)}';
}
