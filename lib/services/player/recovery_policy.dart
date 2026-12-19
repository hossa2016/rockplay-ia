/// Reglas del reproductor cuando una canción no suena (paso 5 del plan de
/// mejora): cuántas versiones alternativas buscar, cuándo saltar a la
/// siguiente y cuándo detenerse para no saltar en silencio.
///
/// Sin audio ni plataforma: se prueba sola (test/recovery_policy_test.dart).
/// Antes estas cuentas vivían sueltas dentro de RockPlayAudioHandler
/// (`_altTries`, `_chainSkips`, `_embedFails`, `_maxConsecutiveFailures`).
class RecoveryPolicy {
  /// Fallos seguidos al cargar (archivo o enlace directo) antes de detenerse.
  static const int maxLoadFailures = 2;

  /// Canciones de YouTube seguidas sin encontrar antes de detenerse.
  static const int maxEmbedFailures = 3;

  /// Versiones alternativas que se prueban por canción bloqueada.
  static const int maxAltTries = 4;

  /// Canciones bloqueadas saltadas seguidas antes de detenerse.
  static const int maxChainSkips = 4;

  /// Lo que se agrega a la búsqueda en cada intento, en orden.
  static const List<String> altSuffixes = [
    'topic',
    'official audio',
    'lyrics',
    'audio',
  ];

  final Map<int, int> _altTries = <int, int>{};
  int _chainSkips = 0;
  int _embedFails = 0;

  int get chainSkips => _chainSkips;
  int get embedFails => _embedFails;

  /// Un video de la canción en [index] está bloqueado: devuelve qué buscar
  /// en el siguiente intento, o null si ya se probaron todos.
  String? nextAltSuffix(int index) {
    final tries = (_altTries[index] ?? 0) + 1;
    _altTries[index] = tries;
    if (tries > maxAltTries) return null;
    return altSuffixes[(tries - 1) % altSuffixes.length];
  }

  /// La canción en [index] empezó a cargarse de nuevo (los intentos se
  /// vuelven a contar desde cero).
  void forgetTries(int index) => _altTries.remove(index);

  /// Se saltó una canción bloqueada. true = ya van demasiadas seguidas:
  /// detenerse (la cuenta vuelve a cero).
  bool skippedBlocked() {
    _chainSkips++;
    if (_chainSkips >= maxChainSkips) {
      _chainSkips = 0;
      return true;
    }
    return false;
  }

  /// Algo sonó de verdad: se reinicia la cuenta de saltos seguidos.
  void played() => _chainSkips = 0;

  /// No se encontró la canción [index] en YouTube. true = pasar a la
  /// siguiente; false = detenerse.
  bool embedNotFound({required int index, required int length}) {
    _embedFails++;
    return _embedFails < maxEmbedFailures && index + 1 < length;
  }

  /// Se encontró una canción de YouTube, o el usuario volvió a tocar ▶:
  /// la cuenta de canciones no encontradas vuelve a cero.
  void resetEmbedFailures() => _embedFails = 0;

  /// Tras [fails] fallos seguidos al cargar la canción [index] de una cola
  /// de [length]: true = pasar a la siguiente.
  static bool continueAfterLoadFailure(
          {required int fails, required int index, required int length}) =>
      index + 1 < length && fails < maxLoadFailures;

  /// Demasiados fallos seguidos al cargar (se avisa al usuario).
  static bool tooManyLoadFailures(int fails) => fails >= maxLoadFailures;
}
