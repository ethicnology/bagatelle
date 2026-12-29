import 'dart:io';

import 'package:yaml/yaml.dart';

const _banned = {
  'pointycastle',
  'bip340',
  'cryptography',
  'cryptography_flutter',
  'sodium_libs',
  'freezed',
  'json_serializable',
  'get_it',
  'injectable',
  'dio',
  'flutter_webrtc',
  'bip21_uri',
  'nostr',
  'dart_nostr',
  'ndk',
};

// Build tools may resolve these transitively; workspace code cannot use them.
const _bannedAnnotations = {'json_annotation', 'freezed_annotation'};

const _members = {
  'packages/primitives': <String>{},
  'packages/pay': {'primitives'},
  'packages/pricer': {'primitives'},
  'packages/secrets': {'primitives'},
  'packages/kit': {'primitives'},
  'packages/ledger': {'pay', 'primitives'},
  'packages/sync': {'ledger', 'secrets', 'primitives'},
  'packages/tricount': {'primitives'},
  'features/group': {
    'kit',
    'ledger',
    'pay',
    'pricer',
    'secrets',
    'sync',
    'primitives',
    'tricount',
  },
};
const _ignored = {
  '.git',
  '.dart_tool',
  '.fvm',
  '.gradle',
  '.idea',
  '.symlinks',
  '.plugin_symlinks',
  'build',
  'coverage',
  'ephemeral',
  'Pods',
};
const _adapter = 'packages/primitives/lib/src/secp256k1_adapter.dart';

Never _fail(String message) => throw FormatException(message);

Map<String, Object?> _map(Object? value, String name) {
  if (value is! YamlMap) _fail('$name must be a YAML map');
  final result = <String, Object?>{};
  for (final Object? key in value.keys) {
    if (key is! String) _fail('$name contains a non-string key');
    result[key] = value[key];
  }
  return result;
}

Map<String, Object?> _read(String path) =>
    _map(loadYaml(File(path).readAsStringSync()), path);

void _exact(Set<String> actual, Set<String> expected, String name) {
  final extra = actual.difference(expected);
  final missing = expected.difference(actual);
  if (extra.isNotEmpty || missing.isNotEmpty) {
    _fail('$name: unexpected $extra; missing $missing');
  }
}

void _lock() {
  final resolved = _map(
    _read('pubspec.lock')['packages'],
    'pubspec.lock packages',
  );
  final banned = _banned.intersection(resolved.keys.toSet());
  if (banned.isNotEmpty) _fail('Banned locked packages: $banned');
  final test = _map(resolved['test'], 'locked test')['version'];
  final version = test is String
      ? RegExp(r'^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$')
            .firstMatch(test)
      : null;
  if (version == null || version.end != (test as String).length) {
    _fail('Expected a stable resolved test version, got $test');
  }
  final major = BigInt.parse(version[1]!);
  final minor = BigInt.parse(version[2]!);
  final patch = BigInt.parse(version[3]!);
  // PLAN.md v3.1 pins the maximum for the Flutter SDK on this branch.
  if (major > BigInt.one ||
      (major == BigInt.one &&
          (minor > BigInt.from(32) ||
              (minor == BigInt.from(32) && patch > BigInt.zero)))) {
    _fail('Locked test $test exceeds 1.32.0');
  }
}

Map<String, Object?> _dependencies(Map<String, Object?> manifest, String key) =>
    manifest.containsKey(key) ? _map(manifest[key], key) : const {};

void _workspace() {
  final root = _read('pubspec.yaml');
  if (root['name'] != 'bagatelle') _fail('Unexpected workspace root name');
  final hooks = _map(root['hooks'], 'hooks');
  final userDefines = _map(hooks['user_defines'], 'hooks.user_defines');
  final sqlite = _map(userDefines['sqlite3'], 'hooks.user_defines.sqlite3');
  if (sqlite['source'] != 'sqlite3mc') _fail('Expected the sqlite3mc hook');
  final members = root['workspace'];
  if (members is! YamlList ||
      members.any((Object? path) => path is! String) ||
      members.length != _members.length) {
    _fail('Expected ${_members.length} exact workspace paths');
  }
  _exact(members.cast<String>().toSet(), _members.keys.toSet(), 'workspace');
  final localNames = {
    for (final path in _members.keys) path.split('/').last,
    'bagatelle',
  };
  for (final (path, expected) in [
    ('', localNames.difference({'bagatelle', 'tricount'})),
    ..._members.entries.map((entry) => ('${entry.key}/', entry.value)),
  ]) {
    final manifest = path.isEmpty ? root : _read('${path}pubspec.yaml');
    final name = path.isEmpty
        ? 'bagatelle'
        : path.split('/').reversed.skip(1).first;
    if (manifest['name'] != name ||
        (path.isNotEmpty && manifest['resolution'] != 'workspace')) {
      _fail('${path}pubspec.yaml: unexpected name or resolution');
    }
    final dependencies = _dependencies(manifest, 'dependencies');
    final devDependencies = _dependencies(manifest, 'dev_dependencies');
    final declared = {...dependencies, ...devDependencies};
    _exact(
      localNames.intersection(declared.keys.toSet()),
      expected,
      '$name dependency edges',
    );
    if (name == 'tricount') {
      _exact(dependencies.keys.toSet(), const {
        'primitives',
        'http',
        'webcrypto',
      }, 'tricount dependencies');
      _exact(devDependencies.keys.toSet(), const {'test'}, 'tricount tests');
    }
    if (expected.any(
      (dep) => dependencies[dep] is! String || devDependencies.containsKey(dep),
    )) {
      _fail('$name: workspace edges must be ordinary version dependencies');
    }
    if (name == 'primitives'
        ? dependencies['blockchain_utils'] != '^8.0.1' ||
              devDependencies.containsKey('blockchain_utils')
        : declared.containsKey('blockchain_utils')) {
      _fail('$name: blockchain_utils belongs only in primitives dependencies');
    }
  }
}

Iterable<String> _files(Directory directory) sync* {
  for (final entry in directory.listSync(followLinks: false)) {
    final path = entry.path.substring(2);
    if (entry is Directory) {
      if (!_ignored.contains(path.split('/').last)) yield* _files(entry);
    } else if (entry is File) {
      yield path;
    } else if (entry is Link) {
      _fail('Unexpected symlink in audited tree: $path');
    }
  }
}

final _material = ['package:flutter', 'material.dart'].join('/');
final _deprecatedIgnore = RegExp(
  r'(?://|/\*).*\bignore(?:_for_file)?\s*:.*\bdeprecated_member_use(?:_from_same_package)?\b',
);
final _generatedSuffix = RegExp(
  r'\.(?:g|gr|freezed|gen|generated|config|mocks|mapper|pb|pbenum|pbjson|pbgrpc)\.dart$',
);
final _generatedHeader = RegExp(
  r'^//\s*(?:GENERATED CODE|This file is (?:auto-?)?generated|Code generated|DO NOT EDIT)',
  caseSensitive: false,
  multiLine: true,
);
final _drift = RegExp(
  r'^packages/(?:ledger|pricer|sync)/lib/(?:[^/]+/)*[^/]+\.g\.dart$',
);
final _l10n = RegExp(
  r'^features/group/lib/src/l10n/app_localizations(?:_[a-zA-Z0-9_]+)?\.dart$',
);
final _dao = RegExp(r'\b(?:\w*DaoMixin|DatabaseAccessor|DriftAccessor)\b');
final _importUri = RegExp(r'''(?:import|export|part)\s+['"]([^'"]+)['"]''');
final _packageUri = RegExp(r'''['"]package:([^/'"]+)/''');
final _relativeUri = RegExp(r'''['"](\.\.?/[^'"]+)['"]''');

void _sources() {
  for (final path in _files(Directory('.'))) {
    if (path == 'melos.yaml' || path.endsWith('/melos.yaml')) {
      _fail('Legacy Melos configuration: $path');
    }
    if (path != 'pubspec.lock' && path.endsWith('/pubspec.lock')) {
      _fail('Unexpected nested lockfile: $path');
    }
    if (path.endsWith('pubspec_overrides.yaml')) _fail('Overrides file: $path');
    if (path.endsWith('.drift')) {
      _fail('Drift SQL generation is forbidden: $path');
    }
    if (path == 'pubspec.yaml' || path.endsWith('/pubspec.yaml')) {
      final manifest = _read(path);
      if (manifest.containsKey('dependency_overrides')) {
        _fail('Overrides in $path');
      }
      final isMember = _members.keys.any(
        (member) => path == '$member/pubspec.yaml',
      );
      if (!isMember && path != 'pubspec.yaml') {
        _fail('Unexpected manifest: $path');
      }
      for (final section in ['dependencies', 'dev_dependencies']) {
        final banned = _bannedAnnotations.intersection(
          _dependencies(manifest, section).keys.toSet(),
        );
        if (banned.isNotEmpty) {
          _fail(
            'Forbidden annotation dependencies in $path ($section): $banned',
          );
        }
      }
    }
    if (!path.endsWith('.dart')) continue;
    final contents = File(path).readAsStringSync();
    if (path.startsWith('packages/tricount/')) {
      final allowed = {
        'tricount',
        'primitives',
        'http',
        'webcrypto',
        if (path.startsWith('packages/tricount/test/')) 'test',
      };
      for (final match in _packageUri.allMatches(contents)) {
        if (!allowed.contains(match[1])) {
          _fail('Tricount package boundary: $path');
        }
      }
      for (final match in _importUri.allMatches(contents)) {
        final target = Uri.parse(match[1]!);
        if (target.scheme == 'file' ||
            (!target.hasScheme &&
                !Uri.parse(path)
                    .resolveUri(target)
                    .path
                    .startsWith('packages/tricount/'))) {
          _fail('Tricount relative import outside package: $path');
        }
      }
      for (final match in _relativeUri.allMatches(contents)) {
        if (!Uri.parse(path)
            .resolve(match[1]!)
            .path
            .startsWith('packages/tricount/')) {
          _fail('Tricount conditional path outside package: $path');
        }
      }
    }
    for (final annotation in _bannedAnnotations) {
      if (contents.contains('package:$annotation/')) {
        _fail('Forbidden annotation package URI in $path: $annotation');
      }
    }
    if (contents.contains(_material)) {
      _fail('Forbidden Material import in $path');
    }
    if (_deprecatedIgnore.hasMatch(contents)) {
      _fail('Forbidden deprecation ignore in $path');
    }
    if (path != _adapter &&
        contents.contains(['package:', 'blockchain_utils/'].join())) {
      _fail('Vendor curve import outside the adapter: $path');
    }
    if (_drift.hasMatch(path) &&
        _generatedHeader.hasMatch(contents) &&
        contents.contains('with TableInfo<') &&
        contents.contains('extends GeneratedDatabase') &&
        !_dao.hasMatch(contents)) {
      continue;
    }
    if (_l10n.hasMatch(path) &&
        (contents.contains(
              "import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;",
            ) ||
            contents.contains("import 'app_localizations.dart';"))) {
      continue;
    }
    if (_generatedSuffix.hasMatch(path) ||
        _generatedHeader.hasMatch(contents)) {
      _fail('Unauthorized generated Dart file: $path');
    }
  }
}

void main() {
  for (final (label, check) in [
    ('Lockfile', _lock),
    ('Workspace DAG', _workspace),
    ('Sources', _sources),
  ]) {
    try {
      check();
      stdout.writeln('$label audit passed');
    } on Object catch (error) {
      stderr.writeln('$label audit failed: $error');
      exitCode = 1;
    }
  }
}
