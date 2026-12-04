import 'package:entrelares_core/entrelares_core.dart';
import 'package:test/test.dart';

void main() {
  group('read transport (T-113)', () {
    test('only GET and HEAD are reads, whatever the case', () {
      expect(isIdempotentRead('GET'), isTrue);
      expect(isIdempotentRead('head'), isTrue);
      for (final m in ['POST', 'PATCH', 'PUT', 'DELETE']) {
        expect(isIdempotentRead(m), isFalse, reason: m);
      }
    });

    test('a dropped pooled connection is retried once', () {
      const dropped = [
        'ClientException: Connection closed before full header was received, '
            'uri=https://api.entrelares.app/rest/v1/expenses',
        'ClientException with SocketException: Connection reset by peer '
            '(OS Error: Connection reset by peer, errno = 104)',
        'SocketException: Broken pipe (OS Error: Broken pipe, errno = 32)',
        'SocketException: Software caused connection abort',
      ];
      for (final e in dropped) {
        expect(shouldRetryRead(method: 'GET', attempt: 0, error: e), isTrue,
            reason: e);
        expect(shouldRetryRead(method: 'GET', attempt: 1, error: e), isFalse,
            reason: 'one retry, never a loop');
      }
    });

    test('a write is never retried, even on a dropped connection', () {
      const e = 'ClientException: Connection closed before full header was '
          'received';
      expect(shouldRetryRead(method: 'POST', attempt: 0, error: e), isFalse);
      expect(shouldRetryRead(method: 'PATCH', attempt: 0, error: e), isFalse);
    });

    test('offline is not retried: the strip must say so at once', () {
      const offline = [
        'ClientException with SocketException: Failed host lookup: '
            "'api.entrelares.app'",
        'SocketException: Connection refused',
        'SocketException: Network is unreachable',
      ];
      for (final e in offline) {
        expect(shouldRetryRead(method: 'GET', attempt: 0, error: e), isFalse,
            reason: e);
      }
    });

    test('a timeout already spent its time and is not retried', () {
      expect(
          shouldRetryRead(
              method: 'GET',
              attempt: 0,
              error: 'TimeoutException after 0:00:20.000000: '
                  'Connection closed while waiting'),
          isFalse);
    });

    test('a timeout reads as no network, so the strip appears', () {
      expect(
          isNetworkFailure('TimeoutException after 0:00:20.000000: no answer'),
          isTrue);
    });
  });
}
