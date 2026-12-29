part of 'workspace.dart';

const _pendingImport = 'workspace.v1/tricountImportInProgress';

extension TricountWorkspaceImport on GroupWorkspace {
  Future<({GroupId group, int adjustedLabels})> importTricount(
    TricountPreview preview,
    String memberId, {
    required TricountImportCancellation cancellation,
    required void Function() onCommit,
  }) async {
    if (!_acceptImports) {
      throw const TricountImportException(TricountImportFailure.cancelled);
    }
    _preparingImports.add(cancellation);
    TricountBatch? batch;
    try {
      cancellation.check();
      batch = await buildImportOnWorker(
        preview,
        memberId,
        nowMinute,
        inviteBase,
        defaultRelays,
        cancellation,
      );
      cancellation.check();
      final ready = batch;
      return await _serial(() async {
        cancellation.check();
        // Readers share the startup future. Complete it before owning the
        // marker so a concurrent listGroups cannot reconcile an active import.
        await _ensureShareStartup();
        final release = await tryTricountLock(
          syncStore.nativePath,
          ledger.instanceUuid,
        );
        if (release == null) {
          throw const TricountImportException(TricountImportFailure.unknown);
        }
        try {
          await _reconcileTricountImport();
          final group = ready.group.groupId;
          if (await ledger.readLocalGroup(group) != null ||
              (await ledger.readOps(group, limit: 1)).isNotEmpty) {
            throw const TricountImportException(TricountImportFailure.failed);
          }
          cancellation.check();
          _preparingImports.remove(cancellation);
          onCommit();
          final claims = List.generate(
            ready.claimKeys.length,
            (i) => 'm${i + 1}',
          );
          final rng = Random.secure();
          final owner = encodeLowerHex(
            Uint8List.fromList(List.generate(16, (_) => rng.nextInt(256))),
          );
          final details = [
            ledger.instanceUuid,
            group.toHex(),
            owner,
            claims.length + 1,
            claims,
          ];
          final marker = utf8.encode(
            jsonEncode({
              'version': 2,
              'ledger': ledger.instanceUuid,
              'group': group.toHex(),
              'owner': owner,
              'seats': claims.length + 1,
              'claims': claims,
              'checksum': _importMarkerChecksum(details),
            }),
          );
          try {
            if (!await secrets.writeIfAbsent(_pendingImport, marker)) {
              throw const TricountImportException(
                TricountImportFailure.unknown,
              );
            }
            await keys.saveGroupSecret(group, ready.groupKey);
            await secrets.write(_entry(group, 'author/m0'), ready.authorKey);
            for (final claim in ready.claimKeys.entries) {
              await secrets.write(
                _entry(group, 'slotClaim/${claim.key.value}'),
                claim.value,
              );
            }
            await _write(group, 'me', 'm0');
            if (defaultRelays.isNotEmpty) {
              await _write(
                group,
                'relays',
                defaultRelays.map((url) => url.toString()).toList(),
              );
            }
            await _prepareLocalWrites(group);
            if (!temporary && !demo) {
              await syncStore.recordLocalWrites(
                ledger.instanceUuid,
                group,
                ready.entries.map((entry) => entry.op.opId),
              );
            }
            await ledger.mergeWithLocalGroup(ready.entries, group, (existing) {
              if (existing != null) {
                throw const TricountImportException(
                  TricountImportFailure.unknown,
                );
              }
              return ready.group;
            });
          } on Object {
            // A failed reply is not proof of rollback. Only an authoritative
            // absent group allows removing its keys and publication reservation.
            final LocalLedgerGroup? existing;
            try {
              existing = await ledger.readLocalGroup(group);
            } on Object {
              throw const TricountImportException(
                TricountImportFailure.unknown,
              );
            }
            if (existing == null) {
              try {
                if ((await ledger.readOps(group, limit: 1)).isNotEmpty) {
                  throw const TricountImportException(
                    TricountImportFailure.unknown,
                  );
                }
              } on Object {
                throw const TricountImportException(
                  TricountImportFailure.unknown,
                );
              }
              try {
                final pending = await secrets.read(_pendingImport);
                if (pending != null && _sameImportMarker(pending, marker)) {
                  await _reconcileTricountImport();
                }
              } on Object {
                // An uncommitted group's marker survives for the next startup.
              }
              throw const TricountImportException(TricountImportFailure.failed);
            }
            try {
              final ids = (await ledger.readOps(group))
                  .map((row) => row.op.opId)
                  .toSet();
              if (existing.localTitle != ready.group.localTitle ||
                  existing.charterJson != ready.group.charterJson ||
                  !ids.containsAll(
                    ready.entries.map((entry) => entry.op.opId),
                  )) {
                throw const TricountImportException(
                  TricountImportFailure.unknown,
                );
              }
            } on Object {
              throw const TricountImportException(
                TricountImportFailure.unknown,
              );
            }
          }
          try {
            final pending = await secrets.read(_pendingImport);
            if (pending != null && _sameImportMarker(pending, marker)) {
              await secrets.delete(_pendingImport);
            }
          } on Object {
            // The committed group owns its keys. Only the marker can be stale.
          }
          _localWriteChanged(group);
          return (group: group, adjustedLabels: ready.adjustedLabels);
        } finally {
          // A close error cannot change the outcome of a committed batch.
          try {
            await release();
          } on Object {
            // The OS also releases the lease on process exit.
          }
        }
      });
    } on TricountImportException {
      rethrow;
    } on Object {
      throw const TricountImportException(TricountImportFailure.failed);
    } finally {
      _preparingImports.remove(cancellation);
      batch?.clear();
    }
  }

  Future<void> _tryReconcileTricountImport() async {
    try {
      // Even reading the marker is part of the lease protocol. Never inspect
      // another process's marker while its writes are still in flight.
      final release = await tryTricountLock(
        syncStore.nativePath,
        ledger.instanceUuid,
      );
      if (release == null) return;
      try {
        await _reconcileTricountImport();
      } finally {
        await release();
      }
    } on Object {
      // Existing groups remain accessible. A subsequent import can proceed
      // only after strict reconciliation under the same exclusive lease.
    }
  }

  // Every caller must hold the native import lease.
  Future<void> _reconcileTricountImport() async {
    final raw = await secrets.read(_pendingImport);
    if (raw == null) return;
    try {
      final value = jsonDecode(utf8.decode(raw));
      if (value
          case {
            'version': 2,
            'ledger': final String uuid,
            'group': final String hex,
            'owner': final String owner,
            'seats': final int seats,
            'claims': final List<Object?> claims,
            'checksum': final String checksum,
          }
          when uuid == ledger.instanceUuid &&
              RegExp(r'^[a-f0-9]{32}$').hasMatch(owner) &&
              seats >= 1 &&
              seats <= 16 &&
              claims.length == seats - 1 &&
              claims.indexed.every((entry) => entry.$2 == 'm${entry.$1 + 1}') &&
              _importMarkerChecksum([uuid, hex, owner, seats, claims]) ==
                  checksum) {
        final group = GroupId.fromHex(hex);
        Future<void> checkOwner() async {
          final current = await secrets.read(_pendingImport);
          if (current == null || !_sameImportMarker(current, raw)) {
            throw const TricountImportException(TricountImportFailure.unknown);
          }
        }

        if (await ledger.readLocalGroup(group) == null) {
          if ((await ledger.readOps(group, limit: 1)).isNotEmpty) {
            throw const TricountImportException(TricountImportFailure.unknown);
          }
          await checkOwner();
          await syncStore.forgetUncommittedLocalWrites(
            ledger.instanceUuid,
            group,
          );
          for (final key in [
            'group.v1/$hex',
            _entry(group, 'author/m0'),
            _entry(group, 'me'),
            _entry(group, 'relays'),
            for (final id in claims) _entry(group, 'slotClaim/$id'),
          ]) {
            await checkOwner();
            await secrets.delete(key);
          }
        }
        await checkOwner();
        await secrets.delete(_pendingImport);
        return;
      }
    } on Object {
      // Fail closed rather than deleting keys based on uncertain state.
    }
    throw const TricountImportException(TricountImportFailure.unknown);
  }
}

String _importMarkerChecksum(List<Object?> fields) =>
    Bytes32.sha256(utf8.encode(jsonEncode(fields))).toHex();

bool _sameImportMarker(List<int> first, List<int> second) {
  if (first.length != second.length) return false;
  for (var i = 0; i < first.length; i++) {
    if (first[i] != second[i]) return false;
  }
  return true;
}
