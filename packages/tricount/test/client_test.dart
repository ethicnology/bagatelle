import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:test/test.dart';
import 'package:tricount/tricount.dart';

import 'fixtures.dart';

typedef Reply = FutureOr<http.StreamedResponse> Function(http.AbortableRequest);

final class FakeHttp extends http.BaseClient {
  FakeHttp(this.reply);

  final Reply reply;
  final requests = <http.AbortableRequest>[];
  bool closed = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final abortable = request as http.AbortableRequest;
    requests.add(abortable);
    return reply(abortable);
  }

  @override
  void close() => closed = true;
}

http.StreamedResponse response(Object? object, {int status = 200}) =>
    http.StreamedResponse(Stream.value(bytes(object)), status);

const _outdatedApp =
    '{"Error":[{"error_description":"Please update your app to unlock our newest features and enhancements.","error_description_translated":"Please update your app to unlock our newest features and enhancements."}]}';
const _invalidClient =
    '{"Error":[{"error_description":"Invalid client request.","error_description_translated":"Invalid client request."}]}';

http.StreamedResponse _errorResponse(List<int> body, int status) =>
    http.StreamedResponse(Stream.value(body), status, reasonPhrase: unsafeText);

void main() {
  test('only the Moula HTTPS single-token formats are accepted', () {
    for (final value in [
      'https://tricount.com/$shareToken',
      'https://www.tricount.com/$shareToken/',
      '  https://tricount.com/$shareToken  ',
    ]) {
      expect(
        TricountShareLink.parse(value).toString(),
        'TricountShareLink([redacted])',
      );
    }
    for (final value in [
      'http://tricount.com/$shareToken',
      'https://evil.invalid/$shareToken',
      'https://tricount.com.evil.invalid/$shareToken',
      'https://tricount.com@evil.invalid/$shareToken',
      'https://user@tricount.com/$shareToken',
      'https://tricount.com:443/$shareToken',
      'https://tricount.com/$shareToken?next=https://localhost/',
      'https://tricount.com/$shareToken#$unsafeText',
      'https://tricount.com/t/$shareToken',
      'https://tricount.com/short',
      'https://tricount.com/%73ynthetic_capability_123',
      'https://tricount.com//$shareToken',
      'https://127.0.0.1/$shareToken',
      'https://TRICOUNT.COM/$shareToken',
      'https://tricount.com/${'a' * 129}',
      'https://tricount.com/$shareToken${' ' * 512}',
    ]) {
      expect(
        () => TricountShareLink.parse(value),
        throwsA(failure(TricountFailure.invalidLink)),
      );
    }
  });

  test(
    'does no work at construction and uses one distinct session per fetch',
    () async {
      var installation = 0;
      final transport = FakeHttp((request) {
        if (request.method == 'POST') {
          return response(session(token: '$sessionToken-${++installation}'));
        }
        return response(envelope());
      });
      final client = TricountClient(httpClient: transport);
      expect(transport.requests, isEmpty);
      expect(client.toString(), isNot(contains(shareToken)));
      for (var i = 0; i < 2; i++) {
        final result = await client.fetch(shareLink);
        expect(result.rows.single.amount, BigInt.from(1000));
        final [post, get] = transport.requests.skip(i * 2).toList();
        expect(
          post.url,
          Uri.https(
            'api.tricount.bunq.com',
            '/v1/session-registry-installation',
          ),
        );
        expect(
          get.url,
          Uri.https('api.tricount.bunq.com', '/v1/user/42/registry', {
            'public_identifier_token': shareToken,
          }),
        );
        expect(post.method, 'POST');
        expect(get.method, 'GET');
        expect(get.bodyBytes, isEmpty);
        expect(post.followRedirects || get.followRedirects, isFalse);
        expect(post.persistentConnection || get.persistentConnection, isFalse);
        expect(
          post.headers['User-Agent'],
          'com.bunq.tricount.android:RELEASE:14.10.1:500004160:ANDROID:13:C',
        );
        expect(get.headers['User-Agent'], post.headers['User-Agent']);
        expect(post.headers, isNot(contains('X-Bunq-Client-Authentication')));
        expect(
          get.headers['X-Bunq-Client-Authentication'],
          '$sessionToken-${i + 1}',
        );
        expect(
          post.headers['X-Bunq-Client-Request-Id'],
          isNot(get.headers['X-Bunq-Client-Request-Id']),
        );
        final payload = jsonDecode(post.body) as Map<String, Object?>;
        expect(payload['app_installation_uuid'], post.headers['app-id']);
        expect(payload['device_description'], 'Android');
        expect(
          payload.keys,
          unorderedEquals([
            'app_installation_uuid',
            'client_public_key',
            'device_description',
          ]),
        );
        if (i == 0) {
          await _verifyWithOpenSsl(payload['client_public_key']! as String);
        }
      }
      expect(
        transport.requests.map((request) => request.headers['app-id']).toSet(),
        hasLength(2),
      );
      expect(
        transport.requests
            .map((r) => r.headers['X-Bunq-Client-Request-Id'])
            .toSet(),
        hasLength(4),
      );
      client.close();
      expect(transport.closed, isFalse);
      await expectLater(
        client.fetch(shareLink),
        throwsA(failure(TricountFailure.cancelled)),
      );
      expect(transport.requests, hasLength(4));
    },
    testOn: 'vm',
  );

  for (final registryPhase in [false, true]) {
    test('recognizes an app-version refusal during '
        '${registryPhase ? 'registry fetch' : 'session setup'}', () async {
      final transport = FakeHttp((request) {
        if (registryPhase && request.method == 'POST') {
          return response(session());
        }
        return _errorResponse(utf8.encode(_outdatedApp), 422);
      });
      final client = TricountClient(httpClient: transport);
      addTearDown(client.close);
      await expectLater(
        client.fetch(shareLink),
        throwsA(failure(TricountFailure.appVersionRefused)),
      );
      expect(transport.requests, hasLength(registryPhase ? 2 : 1));
    });
  }

  test(
    'normalizes the provider description before matching the prefix',
    () async {
      final transport = FakeHttp(
        (_) => response({
          'Error': [
            {'error_description': ' \tPLEASE UPDATE YOUR APP to continue.'},
          ],
        }, status: 422),
      );
      final client = TricountClient(httpClient: transport);
      addTearDown(client.close);
      await expectLater(
        client.fetch(shareLink),
        throwsA(failure(TricountFailure.appVersionRefused)),
      );
    },
  );

  for (final (name, body) in [
    ('invalid client', utf8.encode(_invalidClient)),
    ('unrelated', utf8.encode(unsafeText)),
    ('invalid UTF-8', [255]),
    ('oversized', utf8.encode('$_outdatedApp${' ' * 4096}')),
    ('plain-text update', utf8.encode('Please update your app')),
    (
      'unverified message field',
      bytes({
        'Error': [
          {'message': 'Please update your app'},
        ],
      }),
    ),
  ]) {
    test('keeps a $name 422 as a generic refusal', () async {
      final transport = FakeHttp((_) => _errorResponse(body, 422));
      final client = TricountClient(httpClient: transport);
      addTearDown(client.close);
      await expectLater(
        client.fetch(shareLink),
        throwsA(failure(TricountFailure.refused)),
      );
      expect(transport.requests, hasLength(1));
    });
  }

  test(
    'an update description on a non-422 response is not classified',
    () async {
      final transport = FakeHttp(
        (_) => _errorResponse(utf8.encode(_outdatedApp), 403),
      );
      final client = TricountClient(httpClient: transport);
      addTearDown(client.close);
      await expectLater(
        client.fetch(shareLink),
        throwsA(failure(TricountFailure.refused)),
      );
    },
  );

  for (final (status, reason) in [
    (301, TricountFailure.redirectRefused),
    (307, TricountFailure.redirectRefused),
    (401, TricountFailure.refused),
    (403, TricountFailure.refused),
    (404, TricountFailure.notFound),
    (408, TricountFailure.timeout),
    (429, TricountFailure.refused),
    (500, TricountFailure.refused),
  ]) {
    test('HTTP $status is redacted, not followed, not retried', () async {
      var readBody = false;
      final transport = FakeHttp(
        (request) => http.StreamedResponse(
          (() async* {
            readBody = true;
            yield bytes(unsafeText);
          })(),
          status,
          headers: const {'location': 'https://tricount.com/$shareToken'},
          reasonPhrase: unsafeText,
        ),
      );
      final client = TricountClient(httpClient: transport);
      addTearDown(client.close);
      await expectLater(client.fetch(shareLink), throwsA(failure(reason)));
      expect(transport.requests, hasLength(1));
      expect(transport.requests.single.followRedirects, isFalse);
      expect(readBody, isFalse);
      await transport.requests.single.abortTrigger;
    });
  }

  for (final registryPhase in [false, true]) {
    test(
      'bounds chunked ${registryPhase ? 'registry' : 'session'} stream',
      () async {
        final limit = registryPhase ? 4 * 1024 * 1024 : 64 * 1024;
        var pastLimit = false;
        final transport = FakeHttp((request) {
          if (registryPhase && request.method == 'POST') {
            return response(session());
          }
          return http.StreamedResponse(
            (() async* {
              final chunk = List<int>.filled(4096, 32);
              for (var i = 0; i < limit ~/ chunk.length; i++) {
                yield chunk;
              }
              yield [32];
              pastLimit = true;
            })(),
            200,
          );
        });
        final client = TricountClient(httpClient: transport);
        addTearDown(client.close);
        await expectLater(
          client.fetch(shareLink),
          throwsA(failure(TricountFailure.tooLarge)),
        );
        expect(pastLimit, isFalse);
        expect(transport.requests, hasLength(registryPhase ? 2 : 1));
        await transport.requests.last.abortTrigger;
      },
    );
  }

  test('bounds declared response length before listening', () async {
    var readBody = false;
    final transport = FakeHttp(
      (_) => http.StreamedResponse(
        (() async* {
          readBody = true;
          yield bytes(unsafeText);
        })(),
        200,
        contentLength: 64 * 1024 + 1,
      ),
    );
    final client = TricountClient(httpClient: transport);
    addTearDown(client.close);
    await expectLater(
      client.fetch(shareLink),
      throwsA(failure(TricountFailure.tooLarge)),
    );
    expect(readBody, isFalse);
  });

  test(
    'malformed, conflicting and unsafe session credentials never reach GET',
    () async {
      for (final object in [
        {'Response': <Object?>[]},
        session(token: '$sessionToken\r\nInjected: value'),
        session(token: '$sessionToken\n'),
        {
          'Response': [
            {
              'Token': {'token': unsafeText},
            },
            {
              'Token': {'token': sessionToken},
            },
            {
              'UserPerson': {'id': 42},
            },
          ],
        },
        {
          'Response': [
            {
              'Token': {'token': sessionToken},
            },
            {
              'UserPerson': {'id': -1},
            },
          ],
        },
      ]) {
        final transport = FakeHttp((_) => response(object));
        final client = TricountClient(httpClient: transport);
        try {
          await expectLater(
            client.fetch(shareLink),
            throwsA(failure(TricountFailure.unreadableFormat)),
          );
          expect(transport.requests, hasLength(1));
        } finally {
          client.close();
        }
      }
    },
  );

  test('registry envelope, currency and transport failures stay typed and redacted', () async {
    for (final (object, reason) in [
      (
        {
          'Response': [envelope(), envelope()],
        },
        TricountFailure.unreadableFormat,
      ),
      (
        envelope(registry(currency: 'XYZ')),
        TricountFailure.unsupportedCurrency,
      ),
      (null, TricountFailure.offline),
    ]) {
      final transport = FakeHttp((request) {
        if (request.method == 'POST') return response(session());
        if (object == null) {
          throw http.ClientException('$sessionToken $unsafeText', request.url);
        }
        return response(object);
      });
      final client = TricountClient(httpClient: transport);
      try {
        await expectLater(client.fetch(shareLink), throwsA(failure(reason)));
        expect(transport.requests, hasLength(2));
      } finally {
        client.close();
      }
    }
  });

  test(
    'invalid UTF-8 and transport timeouts do not expose raw failures',
    () async {
      for (final invalidUtf8 in [false, true]) {
        final transport = FakeHttp((request) {
          if (request.method == 'POST') return response(session());
          if (invalidUtf8) {
            return http.StreamedResponse(Stream.value([0xff]), 200);
          }
          throw TimeoutException('$unsafeText $sessionToken ${request.url}');
        });
        final client = TricountClient(httpClient: transport);
        try {
          await expectLater(
            client.fetch(shareLink),
            throwsA(
              failure(
                invalidUtf8
                    ? TricountFailure.unreadableFormat
                    : TricountFailure.timeout,
              ),
            ),
          );
          expect(transport.requests, hasLength(2));
        } finally {
          client.close();
        }
      }
    },
  );

  test(
    'a provider echo of the link token is removed without dropping amounts',
    () async {
      final transport = FakeHttp((request) {
        if (request.method == 'POST') return response(session());
        return response(
          envelope({
            ...registry(rows: [entry(title: 'Copied $shareToken')]),
            'title': 'Trip $shareToken',
            'memberships': [member(10, 'Alice $shareToken'), member(11, 'Bob')],
          }),
        );
      });
      final client = TricountClient(httpClient: transport);
      addTearDown(client.close);
      final result = await client.fetch(shareLink);
      expect(result.title, 'Trip');
      expect(result.members['10']!.name, 'Alice');
      expect(result.rows.single.title, 'Copied');
      expect(result.rows.single.amount, BigInt.from(1000));
      expect(result.rows.single.labelAdjusted, isTrue);
    },
  );

  test('cancellation before and during key generation sends nothing', () async {
    final transport = FakeHttp((_) => throw StateError(unsafeText));
    final client = TricountClient(httpClient: transport);
    addTearDown(client.close);
    final cancel = TricountCancellation()..cancel();
    await expectLater(
      client.fetch(shareLink, cancellation: cancel),
      throwsA(failure(TricountFailure.cancelled)),
    );
    final later = TricountCancellation();
    final fetching = client.fetch(shareLink, cancellation: later);
    later.cancel();
    await expectLater(fetching, throwsA(failure(TricountFailure.cancelled)));
    expect(transport.requests, isEmpty);
  });

  test('reassembled link and echoed session capabilities never become display data', () async {
    final half = shareToken.length ~/ 2;
    final first = shareToken.substring(0, half);
    final last = shareToken.substring(half);
    final split = '$first$first\u200e$last$last';
    final transport = FakeHttp((request) {
      if (request.method == 'POST') return response(session());
      final sessionValue = request.headers['X-Bunq-Client-Authentication']!;
      return response(
        envelope({
          ...registry(rows: [entry(title: 'Copied $sessionValue')]),
          'title': split,
          'memberships': [member(10, 'Alice $sessionValue'), member(11, 'Bob')],
        }),
      );
    });
    final client = TricountClient(httpClient: transport);
    addTearDown(client.close);
    final result = await client.fetch(shareLink);
    final sent =
        transport.requests.last.headers['X-Bunq-Client-Authentication']!;
    expect(result.title, isNot(contains(shareToken)));
    expect(result.rows.single.title, isNot(contains(sent)));
    expect(result.members['10']!.name, isNot(contains(sent)));
    expect(result.rows.single.amount, BigInt.from(1000));
  });

  for (final method in ['POST', 'GET']) {
    for (final readingBody in [false, true]) {
      test('cancels $method ${readingBody ? 'body' : 'headers'}', () async {
        final entered = Completer<void>();
        final streamCancelled = Completer<void>();
        final body = StreamController<List<int>>(
          onListen: entered.complete,
          onCancel: streamCancelled.complete,
        );
        final transport = FakeHttp((request) async {
          if (request.method != method) return response(session());
          if (!readingBody) {
            entered.complete();
            await request.abortTrigger;
            throw http.ClientException(unsafeText, request.url);
          }
          unawaited(
            request.abortTrigger!.then((_) {
              body.addError(http.ClientException(unsafeText, request.url));
            }),
          );
          return http.StreamedResponse(body.stream, 200);
        });
        final client = TricountClient(httpClient: transport);
        addTearDown(client.close);
        final cancel = TricountCancellation();
        final result = client.fetch(shareLink, cancellation: cancel);
        final assertion = expectLater(
          result,
          throwsA(failure(TricountFailure.cancelled)),
        );
        await entered.future;
        cancel.cancel();
        if (readingBody) await streamCancelled.future;
        await assertion;
        expect(
          transport.requests.map((request) => request.method),
          method == 'POST' ? ['POST'] : ['POST', 'GET'],
        );
        unawaited(body.close());
      });
    }
  }

  test('deadline aborts a stalled body and no late GET is sent', () async {
    final entered = Completer<void>();
    final transport = FakeHttp((request) {
      final stream = StreamController<List<int>>(onListen: entered.complete);
      unawaited(request.abortTrigger!.then((_) => stream.close()));
      return http.StreamedResponse(stream.stream, 200);
    });
    final client = TricountClient(
      httpClient: transport,
      timeout: const Duration(seconds: 3),
    );
    addTearDown(client.close);
    final result = client.fetch(shareLink);
    final assertion = expectLater(
      result,
      throwsA(failure(TricountFailure.timeout)),
    );
    await entered.future;
    await assertion;
    await transport.requests.single.abortTrigger;
  });
}

Future<void> _verifyWithOpenSsl(String pem) async {
  expect(pem.startsWith('-----BEGIN RSA PUBLIC KEY-----\n'), isTrue);
  expect(pem.contains('PRIVATE'), isFalse);
  final parts = pem.trimRight().split('\n');
  final der = base64.decode(parts.sublist(1, parts.length - 1).join());
  final openssl = await Process.start('openssl', [
    'rsa',
    '-RSAPublicKey_in',
    '-RSAPublicKey_out',
    '-outform',
    'DER',
  ]);
  final output = openssl.stdout.expand((chunk) => chunk).toList();
  final errors = openssl.stderr.drain<void>();
  openssl.stdin.write(pem);
  await openssl.stdin.close();
  expect(await openssl.exitCode, 0);
  await errors;
  // OpenSSL must parse and independently encode the same canonical PKCS#1 DER.
  expect(await output, der);
}
