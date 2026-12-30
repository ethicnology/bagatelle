part of 'api.dart';

const _apiHost = 'api.tricount.bunq.com';
// Identify as the official Android client in every build. Keep its version
// and build number together; Tricount can refuse outdated versions.
const _userAgent =
    'com.bunq.tricount.android:RELEASE:14.10.1:500004160:ANDROID:13:C';
const _sessionBytes = 64 * 1024;
const _registryBytes = 4 * 1024 * 1024;
const _errorBytes = 4 * 1024;
final _linkPattern = RegExp(
  r'^https://(?:www\.)?tricount\.com/([A-Za-z0-9_-]{8,128})/?$',
);
final _headerToken = RegExp(r'^[\x21-\x7e]+$');

/// An opaque access capability, not a stable registry identifier.
final class TricountShareLink {
  const TricountShareLink._(this._token);

  factory TricountShareLink.parse(String text) {
    if (text.length <= 512) {
      final trimmed = text.trim();
      final match = _linkPattern.firstMatch(trimmed);
      if (match != null && match.end == trimmed.length) {
        return TricountShareLink._(match[1]!);
      }
    }
    throw const TricountException(TricountFailure.invalidLink);
  }

  final String _token;

  @override
  String toString() => 'TricountShareLink([redacted])';
}

/// Read-only source access, with no action on construction.
final class TricountClient {
  /// An injected client is trusted and caller-owned: it must honor redirect
  /// and abort settings and must not log URIs, credentials or bodies.
  TricountClient({
    http.Client? httpClient,
    Duration timeout = const Duration(seconds: 30),
  }) : _client = httpClient,
       _timeout = timeout {
    if (timeout <= Duration.zero || timeout > const Duration(minutes: 2)) {
      throw ArgumentError('Tricount timeout must be within (0, 2 minutes].');
    }
  }

  final http.Client? _client;
  final Duration _timeout;
  final _active = <_Operation>{};
  bool _closed = false;

  /// Opens one anonymous session, reads one registry and parses its preview.
  /// The deadline applies to the whole operation, including body streams.
  Future<TricountPreview> fetch(
    TricountShareLink link, {
    TricountCancellation? cancellation,
  }) async {
    if (_closed) throw const TricountException(TricountFailure.cancelled);
    final operation = _Operation(cancellation, _timeout);
    _active.add(operation);
    try {
      final preview = await operation.run(() => _fetch(link, operation));
      operation.check();
      return preview;
    } on TricountException {
      operation.check();
      rethrow;
    } on Object {
      operation.check();
      throw const TricountException(TricountFailure.unreadableFormat);
    } finally {
      _active.remove(operation);
      operation.dispose();
    }
  }

  void close() {
    _closed = true;
    for (final operation in _active) {
      operation.stop(TricountFailure.cancelled);
    }
  }

  Future<TricountPreview> _fetch(
    TricountShareLink link,
    _Operation operation,
  ) async {
    final publicKey = await runWorker(
      generatePublicPem,
      null,
      operation.abort.future,
    );
    operation.check();
    final client = _client ?? http.Client();
    if (_client == null) {
      unawaited(operation.abort.future.then((_) => client.close()));
    }
    final installation = _uuid();
    final headers = <String, String>{
      'User-Agent': _userAgent,
      'app-id': installation,
      'Content-Type': 'application/json',
    };
    final sessionBytes = await _request(
      client,
      operation,
      'POST',
      Uri.https(_apiHost, '/v1/session-registry-installation'),
      {...headers, 'X-Bunq-Client-Request-Id': _uuid()},
      _sessionBytes,
      body: jsonEncode({
        'app_installation_uuid': installation,
        'client_public_key': publicKey,
        'device_description': 'Android',
      }),
    );
    final (user, authentication) = _session(sessionBytes);
    final registry = await _request(
      client,
      operation,
      'GET',
      Uri.https(_apiHost, '/v1/user/$user/registry', {
        'public_identifier_token': link._token,
      }),
      {
        ...headers,
        'X-Bunq-Client-Request-Id': _uuid(),
        'X-Bunq-Client-Authentication': authentication,
      },
      _registryBytes,
    );
    operation.check();
    return runWorker(_parse, (
      registry,
      true,
      _transactionFormatsConfirmed,
      [link._token, authentication],
    ), operation.abort.future);
  }

  Future<Uint8List> _request(
    http.Client client,
    _Operation operation,
    String method,
    Uri uri,
    Map<String, String> headers,
    int limit, {
    String? body,
  }) async {
    try {
      operation.check();
      final request =
          http.AbortableRequest(
              method,
              uri,
              abortTrigger: operation.abort.future,
            )
            ..followRedirects = false
            ..persistentConnection = false
            ..headers.addAll(headers);
      if (body != null) request.body = body;
      final response = await client.send(request);
      operation.check();
      final status = response.statusCode;
      if (status != 200) {
        if (status == 422 && await _appVersionRefused(response, operation)) {
          throw const TricountException(TricountFailure.appVersionRefused);
        }
        throw TricountException(switch (status) {
          >= 300 && < 400 => TricountFailure.redirectRefused,
          404 => TricountFailure.notFound,
          408 || 504 => TricountFailure.timeout,
          _ => TricountFailure.refused,
        });
      }
      return await _readResponse(response, operation, limit);
    } on TricountException {
      rethrow;
    } on TimeoutException {
      operation.check();
      throw const TricountException(TricountFailure.timeout);
    } on Object {
      operation.check();
      // The browser may hide the reason for a failed Fetch (including
      // redirect rejection or CORS). Never infer a redirect from its text.
      throw const TricountException(TricountFailure.offline);
    }
  }
}

Future<Uint8List> _readResponse(
  http.StreamedResponse response,
  _Operation operation,
  int limit,
) async {
  if ((response.contentLength ?? 0) > limit) {
    throw const TricountException(TricountFailure.tooLarge);
  }
  final bytes = BytesBuilder(copy: true);
  await for (final chunk in response.stream) {
    operation.check();
    if (chunk.length > limit - bytes.length) {
      throw const TricountException(TricountFailure.tooLarge);
    }
    if (chunk is! Uint8List && chunk.any((byte) => byte < 0 || byte > 255)) {
      throw const TricountException(TricountFailure.unreadableFormat);
    }
    bytes.add(chunk);
  }
  operation.check();
  return bytes.takeBytes();
}

Future<bool> _appVersionRefused(
  http.StreamedResponse response,
  _Operation operation,
) async {
  bool matches(Object? value) => switch (value) {
    final String message => switch (message.trim().toLowerCase()) {
      'please update your app' || 'please update your app.' => true,
      _ => false,
    },
    _ => false,
  };

  try {
    final bytes = await _readResponse(response, operation, _errorBytes);
    if (matches(utf8.decode(bytes))) return true;
    final document = decodeTricountObject(bytes);
    bool errorMatches(Object? error) =>
        error is JsonMap &&
        (matches(error['error_description']) || matches(error['message']));
    return errorMatches(document) ||
        switch (document['Error']) {
          final List<Object?> errors => errors.any(errorMatches),
          _ => false,
        };
  } on FormatException {
    return false;
  } on TricountException {
    operation.check();
    return false;
  }
}

(int, String) _session(Uint8List bytes) {
  final response = decodeTricountObject(bytes)['Response'];
  if (response is! List<Object?> || response.length > 64) _badRegistry();
  String? authentication;
  int? user;
  for (final value in response) {
    if (value is! JsonMap) _badRegistry();
    if (value.containsKey('Token')) {
      if (authentication != null) _badRegistry();
      final token = switch (value['Token']) {
        {'token': final String token} => token,
        _ => _badRegistry(),
      };
      final match = token.length <= 4096
          ? _headerToken.firstMatch(token)
          : null;
      if (match == null || match.end != token.length) _badRegistry();
      authentication = token;
    }
    if (value.containsKey('UserPerson')) {
      if (user != null) _badRegistry();
      final id = switch (value['UserPerson']) {
        {'id': final int id} => id,
        _ => _badRegistry(),
      };
      if (id < 0) _badRegistry();
      user = id;
    }
  }
  if (authentication == null || user == null) _badRegistry();
  return (user, authentication);
}

String _uuid() {
  final random = Random.secure();
  final bytes = List.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}
