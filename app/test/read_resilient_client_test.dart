// T-113 — the read transport: a deadline for the answer, one retry on a
// dropped connection, and writes left exactly as they were.
//
// Plain `test()`: the widget binding swaps `HttpClient` for one that answers
// 400, and these cases are about the transport itself.
import 'dart:async';

import 'package:entrelares_core/entrelares_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'package:entrelares_app/services/connectivity_status.dart';
import 'package:entrelares_app/services/read_resilient_client.dart';

final _url = Uri.parse('https://api.entrelares.app/rest/v1/expenses?select=*');

/// An inner client scripted per attempt: each entry answers one `send`.
class _Scripted extends http.BaseClient {
  final List<Future<http.StreamedResponse> Function(http.BaseRequest)> steps;
  final List<http.BaseRequest> sent = [];

  _Scripted(this.steps);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    sent.add(request);
    return steps[sent.length - 1](request);
  }
}

Future<http.StreamedResponse> _ok(http.BaseRequest r) async =>
    http.StreamedResponse(Stream.value('[]'.codeUnits), 200,
        request: r, headers: {'content-type': 'application/json'});

Future<http.StreamedResponse> _dropped(http.BaseRequest r) async =>
    throw http.ClientException(
        'Connection closed before full header was received', r.url);

Future<http.StreamedResponse> _silent(http.BaseRequest r) =>
    Completer<http.StreamedResponse>().future;

http.Request _get() =>
    http.Request('GET', _url)..headers['apikey'] = 'public-key';

void main() {
  group('ReadResilientClient (T-113)', () {
    test('a read on a dropped pooled connection is sent once more, and answers',
        () async {
      final inner = _Scripted([_dropped, _ok]);
      final client = ReadResilientClient(inner, retryDelay: Duration.zero);

      final response = await client.send(_get());

      expect(response.statusCode, 200);
      expect(inner.sent, hasLength(2));
      expect(inner.sent.last.headers['apikey'], 'public-key',
          reason: 'the copy carries the original headers');
      expect(inner.sent.last.url, _url);
    });

    test('one retry, never a loop', () async {
      final inner = _Scripted([_dropped, _dropped, _ok]);
      final client = ReadResilientClient(inner, retryDelay: Duration.zero);

      await expectLater(
          client.send(_get()), throwsA(isA<http.ClientException>()));
      expect(inner.sent, hasLength(2));
    });

    test('a silent connection becomes a failure the screen can show', () async {
      final inner = _Scripted([_silent]);
      final client = ReadResilientClient(inner,
          timeout: const Duration(milliseconds: 50));

      final failure = await client
          .send(_get())
          .then<Object?>((_) => null, onError: (Object e) => e);

      expect(failure, isA<TimeoutException>());
      expect(isNetworkFailure(failure.toString()), isTrue,
          reason: 'the connectivity strip must learn of it');
      expect(inner.sent, hasLength(1), reason: 'a timeout is not retried');
      final sent = inner.sent.single as http.AbortableRequest;
      expect(sent.abortTrigger, completes,
          reason: 'the platform client is told to drop the request');
    });

    test('offline is not retried: the strip appears at once', () async {
      final inner = _Scripted([
        (r) async => throw http.ClientException(
            "Failed host lookup: 'api.entrelares.app'", r.url),
        _ok,
      ]);
      final client = ReadResilientClient(inner, retryDelay: Duration.zero);

      await expectLater(
          client.send(_get()), throwsA(isA<http.ClientException>()));
      expect(inner.sent, hasLength(1));
    });

    test('a write passes through untouched: same request, no retry, no timer',
        () async {
      final write = http.Request('POST', _url)..body = '{"amount":100}';
      final inner = _Scripted([_dropped, _ok]);
      final client = ReadResilientClient(inner,
          timeout: const Duration(milliseconds: 1), retryDelay: Duration.zero);

      await expectLater(client.send(write), throwsA(isA<http.ClientException>()));
      expect(inner.sent, [same(write)]);
    });

    test('a slow write is never cut by the read deadline', () async {
      final answer = Completer<http.StreamedResponse>();
      final write = http.Request('PATCH', _url)..body = '{}';
      final inner = _Scripted([(_) => answer.future]);
      final client = ReadResilientClient(inner,
          timeout: const Duration(milliseconds: 10));

      final pending = client.send(write);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      answer.complete(await _ok(write));
      expect((await pending).statusCode, 200);
    });

    test('under the connectivity client, a retried read never shows the strip',
        () async {
      final status = ConnectivityStatus();
      final client = ConnectivityHttpClient(status,
          inner: ReadResilientClient(_Scripted([_dropped, _ok]),
              retryDelay: Duration.zero));

      await client.send(_get());

      expect(status.offline, isFalse);
    });
  });
}
