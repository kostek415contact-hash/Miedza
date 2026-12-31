import 'dart:async';

/// Asks [attempt] and, while no answer comes within [after], asks again beside
/// the earlier questions, [attempts] times at most. The first answer wins; the
/// last error is thrown when every question has failed. A failed question is
/// followed by the next one at once.
Future<T> hedged<T>(
  Future<T> Function() attempt, {
  Duration after = const Duration(seconds: 15),
  int attempts = 3,
}) {
  final answer = Completer<T>();
  var asked = 0;
  var failed = 0;
  Timer? timer;
  void ask() {
    timer?.cancel();
    if (answer.isCompleted || asked >= attempts) return;
    asked++;
    if (asked < attempts) timer = Timer(after, ask);
    attempt().then(
      (value) {
        timer?.cancel();
        if (!answer.isCompleted) answer.complete(value);
      },
      onError: (Object error, StackTrace stack) {
        failed++;
        if (answer.isCompleted) return;
        if (failed >= attempts) {
          timer?.cancel();
          answer.completeError(error, stack);
        } else if (failed == asked) {
          ask();
        }
      },
    );
  }

  ask();
  return answer.future;
}
