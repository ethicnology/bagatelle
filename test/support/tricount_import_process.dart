import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:group/group.dart';
import 'package:group/src/tricount_import.dart';
import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';

import '../../features/group/test/tricount_fixture.dart';
import 'tricount_shared_workspace.dart';

void main() {
  test(
    'child imports until the parent kills it at the requested boundary',
    () async {
      final root = Directory(
        Platform.environment['BAGATELLE_TEST_IMPORT_ROOT']!,
      );
      final after =
          Platform.environment['BAGATELLE_TEST_IMPORT_AFTER_COMMIT'] == 'yes';
      final opened = await openSharedFixture(
        root,
        wrap: (ledger) => _PauseAtCommit(ledger, root, after),
      );
      await opened.workspace.importTricount(
        await tricountFixture(),
        '0',
        cancellation: TricountImportCancellation(),
        onCommit: () {},
      );
      fail('child should have been killed');
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}

final class _PauseAtCommit implements GroupLedgerStore {
  _PauseAtCommit(this.inner, this.root, this.after);
  final LedgerRepository inner;
  final Directory root;
  final bool after;

  @override
  String get instanceUuid => inner.instanceUuid;
  @override
  Future<List<LocalLedgerGroup>> listGroups() => inner.listGroups();
  @override
  Future<LocalLedgerGroup?> readLocalGroup(GroupId id) =>
      inner.readLocalGroup(id);
  @override
  Future<List<StoredLedgerOp>> readOps(
    GroupId id, {
    int afterLocalSeq = 0,
    int? limit,
  }) => inner.readOps(id, afterLocalSeq: afterLocalSeq, limit: limit);

  @override
  Future<void> mergeWithLocalGroup(
    Iterable<LedgerOpEntry> entries,
    GroupId group,
    LocalLedgerGroup Function(LocalLedgerGroup?) update,
  ) async {
    if (after) await inner.mergeWithLocalGroup(entries, group, update);
    final temporary = File('${root.path}/ready.tmp');
    await temporary.writeAsString(
      jsonEncode([pid, group.toHex()]),
      flush: true,
    );
    await temporary.rename('${root.path}/ready');
    await Completer<void>().future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
