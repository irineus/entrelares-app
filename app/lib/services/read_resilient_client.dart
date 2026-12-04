import 'dart:async';

import 'package:entrelares_core/entrelares_core.dart';
import 'package:http/http.dart' as http;

/// T-113 — every READ gets an answer or a failure, and one retry when the
/// connection it rode had died while the app was idle (rules and numbers in
/// core `read_transport_rules.dart`).
///
/// Sits UNDER [ConnectivityHttpClient], so the connectivity state sees only
/// the outcome: a retried read that answered never shows the strip, and a read
/// that timed out does — a server that does not answer is, to the reader, no
/// connection. Writes pass through untouched: same request object, no timer,
/// no retry.
class ReadResilientClient extends http.BaseClient {
  final http.Client _inner;

  /// How long a read waits for its headers; the core constant outside tests.
  final Duration timeout;

  /// The pause before the one retry; the core constant outside tests.
  final Duration retryDelay;

  ReadResilientClient(this._inner,
      {this.timeout = readResponseTimeout, this.retryDelay = readRetryDelay});

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (!_isPlainRead(request)) return _inner.send(request);
    for (var attempt = 0;; attempt++) {
      try {
        return await _sendBounded(request);
      } catch (e) {
        if (!shouldRetryRead(
            method: request.method, attempt: attempt, error: e.toString())) {
          rethrow;
        }
      }
      await Future<void>.delayed(retryDelay);
    }
  }

  /// A GET/HEAD with no body: the only shape that can be sent again from a
  /// copy. Anything else (a streamed request, a body on a GET) is left alone.
  static bool _isPlainRead(http.BaseRequest request) =>
      isIdempotentRead(request.method) &&
      request is http.Request &&
      request.bodyBytes.isEmpty;

  /// One attempt: a fresh copy (a request can be sent only once), aborted if
  /// no headers arrive in [timeout]. The caller is released at the deadline
  /// even if the platform client ignores the abort.
  Future<http.StreamedResponse> _sendBounded(http.BaseRequest original) {
    final abort = Completer<void>();
    final copy = http.AbortableRequest(original.method, original.url,
        abortTrigger: abort.future)
      ..headers.addAll(original.headers)
      ..followRedirects = original.followRedirects
      ..maxRedirects = original.maxRedirects
      ..persistentConnection = original.persistentConnection;
    final result = Completer<http.StreamedResponse>();
    final deadline = Timer(timeout, () {
      if (result.isCompleted) return;
      abort.complete();
      result.completeError(TimeoutException(
          'No response to ${original.method} ${original.url.path}', timeout));
    });
    _inner.send(copy).then((response) {
      deadline.cancel();
      if (result.isCompleted) {
        // Too late: nobody reads it, so let its connection go.
        response.stream.listen(null).cancel();
      } else {
        result.complete(response);
      }
    }, onError: (Object e, StackTrace st) {
      deadline.cancel();
      if (!result.isCompleted) result.completeError(e, st);
    });
    return result.future;
  }

  @override
  void close() => _inner.close();
}
