import 'dart:convert';

typedef JsonMap = Map<String, Object?>;

/// Do not allow duplicate keys or implementation-dependent integer coercion
/// in identities. Bound nesting even in fields the registry ignores.
JsonMap decodeTricountObject(List<int> bytes) {
  if (bytes.any((byte) => byte < 0 || byte > 255)) _invalid();
  final reader = _Reader(utf8.decode(bytes));
  final object = reader.value(0);
  reader.space();
  if (object is! JsonMap || reader.offset != reader.text.length) _invalid();
  return object;
}

final class JsonNonInteger {
  const JsonNonInteger(this.isFinite);
  final bool isFinite;
}

Never _invalid() => throw const FormatException('Invalid JSON document');

final _jsonNumber = RegExp(
  r'-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?',
);
final _integerToken = RegExp(r'^-?[0-9]+$');

final class _Reader {
  _Reader(this.text);
  final String text;
  int offset = 0;

  int get peek => offset == text.length ? -1 : text.codeUnitAt(offset);

  void space() {
    while (peek == 32 || peek == 9 || peek == 10 || peek == 13) {
      offset++;
    }
  }

  bool take(int token) {
    space();
    if (peek != token) return false;
    offset++;
    return true;
  }

  Object? value(int depth) {
    if (depth > 32) _invalid();
    space();
    return switch (peek) {
      123 => object(depth + 1),
      91 => list(depth + 1),
      34 => string(),
      116 => literal('true', true),
      102 => literal('false', false),
      110 => literal('null', null),
      45 || >= 48 && <= 57 => number(),
      _ => _invalid(),
    };
  }

  JsonMap object(int depth) {
    offset++;
    final map = <String, Object?>{};
    if (take(125)) return map;
    do {
      space();
      if (peek != 34) _invalid();
      final key = string();
      if (map.containsKey(key) || !take(58)) _invalid();
      map[key] = value(depth);
    } while (take(44));
    if (!take(125)) _invalid();
    return map;
  }

  List<Object?> list(int depth) {
    offset++;
    final list = <Object?>[];
    if (take(93)) return list;
    do {
      list.add(value(depth));
    } while (take(44));
    if (!take(93)) _invalid();
    return list;
  }

  String string() {
    final start = offset++;
    var escaped = false;
    while (peek != 34) {
      if (peek < 32) _invalid();
      if (peek == 92) {
        escaped = true;
        offset++;
        if (peek < 32) _invalid();
      }
      offset++;
    }
    offset++;
    return escaped
        ? jsonDecode(text.substring(start, offset)) as String
        : text.substring(start + 1, offset - 1);
  }

  Object? literal(String word, Object? result) {
    if (!text.startsWith(word, offset)) _invalid();
    offset += word.length;
    return result;
  }

  Object number() {
    final match = _jsonNumber.matchAsPrefix(text, offset);
    if (match == null) _invalid();
    offset = match.end;
    final token = match[0]!;
    if (token.length <= 17 && _integerToken.hasMatch(token)) {
      final integer = int.tryParse(token);
      if (integer != null &&
          integer >= -9007199254740991 &&
          integer <= 9007199254740991) {
        return integer;
      }
    }
    return JsonNonInteger(
      token.length <= 64 && (double.tryParse(token)?.isFinite ?? false),
    );
  }
}
