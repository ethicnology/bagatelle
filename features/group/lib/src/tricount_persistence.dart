part of 'workspace.dart';

const _pendingImport = 'workspace.v1/tricountImportInProgress';

extension TricountWorkspaceImport on GroupWorkspace {
  Future<({GroupId group, int adjustedLabels})> importTricount(
    TricountPreview preview,
    String memberId, {
    required TricountImportCancellation cancellation,
    required void Function() onCommit,
  }) async {
    TricountBatch? batch;
    try {
      cancellation.check();
      final plan = TricountCreationPlan.fromPreview(preview, memberId);
      batch = await buildImportOnWorker(
        plan,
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
        await _reconcileTricountImport();
        final group = ready.group.groupId;
        if (await ledger.readLocalGroup(group) != null) {
          throw const TricountImportException(TricountImportFailure.failed);
        }
        cancellation.check();
        onCommit();
        final marker = utf8.encode(
          jsonEncode({
            'ledger': ledger.instanceUuid,
            'group': group.toHex(),
            'claims': ready.claimKeys.keys.map((id) => id.value).toList(),
          }),
        );
        try {
          if (!await secrets.writeIfAbsent(_pendingImport, marker)) {
            throw const TricountImportException(TricountImportFailure.unknown);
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
            throw const TricountImportException(TricountImportFailure.unknown);
          }
          if (existing == null) {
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
                !ids.containsAll(ready.entries.map((entry) => entry.op.opId))) {
              throw const TricountImportException(
                TricountImportFailure.unknown,
              );
            }
          } on Object {
            throw const TricountImportException(TricountImportFailure.unknown);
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
        return (group: group, adjustedLabels: plan.adjustedLabels);
      });
    } on TricountImportException {
      rethrow;
    } on Object {
      throw const TricountImportException(TricountImportFailure.failed);
    } finally {
      batch?.clear();
    }
  }

  Future<void> _reconcileTricountImport() async {
    final raw = await secrets.read(_pendingImport);
    if (raw == null) return;
    try {
      final value = jsonDecode(utf8.decode(raw));
      if (value
          case {
            'ledger': final String uuid,
            'group': final String hex,
            'claims': final List<Object?> claims,
          }
          when uuid == ledger.instanceUuid &&
              claims.length <= 15 &&
              claims.every(
                (id) =>
                    id is String && RegExp(r'^m(?:[1-9]|1[0-5])$').hasMatch(id),
              )) {
        final group = GroupId.fromHex(hex);
        if (await ledger.readLocalGroup(group) == null) {
          await syncStore.forgetUncommittedLocalWrites(group);
          for (final key in [
            'group.v1/$hex',
            _entry(group, 'author/m0'),
            _entry(group, 'me'),
            _entry(group, 'relays'),
            for (final id in claims) _entry(group, 'slotClaim/$id'),
          ]) {
            await secrets.delete(key);
          }
        }
        await secrets.delete(_pendingImport);
        return;
      }
    } on Object {
      // Fail closed rather than deleting keys based on uncertain state.
    }
    throw const TricountImportException(TricountImportFailure.unknown);
  }
}

bool _sameImportMarker(List<int> first, List<int> second) {
  if (first.length != second.length) return false;
  for (var i = 0; i < first.length; i++) {
    if (first[i] != second[i]) return false;
  }
  return true;
}
