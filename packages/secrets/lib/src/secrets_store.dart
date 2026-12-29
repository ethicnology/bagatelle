import 'dart:typed_data';

import 'package:primitives/primitives.dart';

abstract class SecretsStore {
  const SecretsStore();

  bool get isPersistent;
  DurabilityState get durability => isPersistent
      ? DurabilityState.savedLocally
      : DurabilityState.temporaryBrowserSession;

  Future<Uint8List?> read(String key);
  Future<void> write(String key, Uint8List value);

  /// Inserts atomically if the key has no value. Returns false if it exists.
  Future<bool> writeIfAbsent(String key, Uint8List value);
  Future<void> delete(String key);

  /// Wait for acknowledged mutations before making dependent state durable.
  /// Stores whose own operations already provide their backend's durability
  /// guarantee do not require an extra barrier.
  Future<void> flush() async {}

  void close();
}

final class InMemorySecretsStore extends SecretsStore {
  final _values = <String, Uint8List>{};

  @override
  bool get isPersistent => false;

  @override
  Future<Uint8List?> read(String key) async => _values[key]?.sublist(0);

  @override
  Future<void> write(String key, Uint8List value) async {
    _values[key] = Uint8List.fromList(value);
  }

  @override
  Future<bool> writeIfAbsent(String key, Uint8List value) async {
    if (_values.containsKey(key)) return false;
    _values[key] = Uint8List.fromList(value);
    return true;
  }

  @override
  Future<void> delete(String key) async {
    _values.remove(key);
  }

  @override
  void close() => _values.clear();
}
