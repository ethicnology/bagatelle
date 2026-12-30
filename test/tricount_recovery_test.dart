import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:group/group.dart';
import 'package:group/src/tricount_import.dart';
import 'package:group/src/tricount_lock_native.dart';
import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';
import 'package:secrets/secrets.dart';
import 'package:sync/sync.dart';

import '../features/group/test/tricount_fixture.dart';
import '../tool/native_database.dart';
import 'support/tricount_shared_workspace.dart';

const _marker = 'workspace.v1/tricountImportInProgress';
final _relay = Uri.parse('wss://fixture.invalid');

void main() {
  for (final kind in ['group.v1/', '/author/m0', '/slotClaim/m1', '/relays']) {
    for (final missing in [false, true]) {
      test('import rejects a bad durable $kind (missing=$missing)', () async {
        final fixture = await _Fixture.create();
        final opened = await fixture.open();
        addTearDown(opened.close);
        fixture.secrets.stageWrites = true;
        fixture.secrets.afterFlush = (pending) {
          final key = pending.where((key) => key.contains(kind)).firstOrNull;
          if (key == null) return;
          final bytes = fixture.secrets.values.remove(key)!;
          bytes.fillRange(0, bytes.length, 0);
          if (!missing) {
            fixture.secrets.values[key] = Uint8List(32)..[31] = 7;
          }
        };
        await expectLater(
          _import(opened.workspace),
          throwsA(
            isA<TricountImportException>().having(
              (error) => error.reason,
              'reason',
              TricountImportFailure.failed,
            ),
          ),
        );
        expect(await opened.ledger.listGroups(), isEmpty);
        expect(fixture.secrets.values.keys, everyElement(startsWith('db.v1/')));
        if (kind == '/relays') {
          fixture.secrets.afterFlush = null;
          await _import(opened.workspace);
          final group = (await opened.workspace.listGroups()).single.groupId;
          expect(await opened.workspace.relays(group), [_relay]);
          expect(await opened.ledger.readOps(group), hasLength(3));
        }
      });
    }
  }

  for (final entry in ['author/m0', 'slotClaim/m1']) {
    test(
      'committed import retains all keys and marker for wrong $entry',
      () async {
        final fixture = await _Fixture.create();
        final opened = await fixture.open();
        fixture.secrets.blockCleanup = true;
        try {
          await _import(opened.workspace);
        } finally {
          await opened.close();
        }
        fixture.secrets.blockCleanup = false;
        final key = fixture.secrets.values.keys.singleWhere(
          (key) => key.endsWith('/$entry'),
        );
        await fixture.secrets.delete(key);
        await fixture.secrets.write(key, Uint8List(32)..[31] = 7);
        final inventory = fixture.secrets.values.keys.toSet();
        final reopened = await fixture.open();
        addTearDown(reopened.close);
        expect(await reopened.workspace.listGroups(), hasLength(1));
        expect(fixture.secrets.values.containsKey(_marker), isTrue);
        expect(fixture.secrets.values.keys.toSet(), inventory);
      },
    );
  }

  test('ordinary create and join also reject a dropped durable key', () async {
    final fixture = await _Fixture.create();
    final device = await fixture.open();
    addTearDown(device.close);
    final peer = await (await _Fixture.create()).open();
    addTearDown(peer.close);
    Future<GroupId> create(GroupWorkspace workspace) => workspace.create(
      title: 'Durable fixture',
      members: [(name: 'Camille', weight: 1), (name: 'Lou', weight: 1)],
      currency: Currency.eur,
      policy: AccountingPolicy.twoPocketFiatPreserved,
      reserveSlots: true,
    );
    fixture.secrets.stageWrites = true;
    fixture.secrets.afterFlush = (written) {
      for (final key in written.where((key) => key.endsWith('/slotClaim/m1'))) {
        fixture.secrets.values.remove(key)?.fillRange(0, 32, 0);
      }
    };
    await expectLater(create(device.workspace), throwsStateError);
    expect(await device.ledger.listGroups(), isEmpty);

    final id = await create(peer.workspace);
    final invite = await peer.workspace.inviteLink(id);
    fixture.secrets.afterFlush = (written) {
      final key = 'group.v1/${id.toHex()}';
      if (written.contains(key)) {
        fixture.secrets.values.remove(key)?.fillRange(0, 32, 0);
      }
    };
    await expectLater(
      device.workspace.join(invite.toString()),
      throwsStateError,
    );
    expect(await device.ledger.readOps(id), isEmpty);
    expect(await device.ledger.listGroups(), isEmpty);
  });

  for (final operation in ['create', 'join', 'claim', 'import']) {
    test('$operation does not commit when secret durability fails', () async {
      final fixture = await _Fixture.create();
      final opened = await fixture.open();
      final peer = await (await _Fixture.create()).open();
      try {
        Future<GroupId> create(GroupWorkspace workspace) => workspace.create(
          title: 'Durable fixture',
          members: [(name: 'Camille', weight: 1), (name: 'Lou', weight: 1)],
          currency: Currency.eur,
          policy: AccountingPolicy.twoPocketFiatPreserved,
        );
        GroupId? joining;
        Uri? invite;
        if (operation == 'join' || operation == 'claim') {
          joining = await create(peer.workspace);
          invite = await peer.workspace.inviteLink(joining);
          if (operation == 'claim') {
            await opened.workspace.join(invite.toString());
          }
        }
        fixture.secrets.stageWrites = true;
        fixture.secrets.failFlush = true;
        await expectLater(switch (operation) {
          'create' => create(opened.workspace),
          'join' => opened.workspace.join(invite.toString()),
          'claim' => opened.workspace.claim(joining!, MemberId('m1')),
          _ => _import(opened.workspace),
        }, throwsA(anything));
        fixture.secrets.stageWrites = false;
        fixture.secrets.failFlush = false;
        fixture.secrets.pending
            .clear(); // Simulated process loss of acknowledged writes.
        expect(
          await opened.ledger.listGroups(),
          hasLength(operation == 'claim' ? 1 : 0),
        );
        if (operation == 'claim') {
          expect(await opened.ledger.readOps(joining!), hasLength(1));
        }
      } finally {
        await peer.close();
        await opened.close();
      }
    });
  }

  test(
    'a committed group with a missing secret keeps its recovery marker',
    () async {
      final fixture = await _Fixture.create();
      final opened = await fixture.open();
      fixture.secrets.blockCleanup = true;
      await _import(opened.workspace);
      final id = (await opened.ledger.listGroups()).single.groupId;
      fixture.secrets.blockCleanup = false;
      await fixture.secrets.delete('group.v1/${id.toHex()}');
      await opened.close();
      final reopened = await fixture.open();
      try {
        expect(await reopened.workspace.listGroups(), hasLength(1));
        expect(fixture.secrets.values.containsKey(_marker), isTrue);
        await expectLater(
          _import(reopened.workspace),
          throwsA(isA<TricountImportException>()),
        );
      } finally {
        await reopened.close();
      }
    },
  );

  test(
    'an import waits for its workspace reader to finish reconciliation',
    () async {
      final fixture = await _Fixture.create();
      final opened = await fixture.open();
      try {
        await opened.workspace.listGroups();
        final entered = Completer<void>();
        final release = Completer<void>();
        fixture.secrets.beforeMarkerRead = () async {
          if (entered.isCompleted) return;
          entered.complete();
          await release.future;
        };
        final listing = opened.workspace.listGroups();
        await entered.future;
        final importing = _import(opened.workspace);
        final timer = Timer(
          const Duration(milliseconds: 750),
          release.complete,
        );
        try {
          await importing;
          await listing;
          expect(await opened.workspace.listGroups(), hasLength(1));
        } finally {
          timer.cancel();
          if (!release.isCompleted) release.complete();
          await listing;
        }
      } finally {
        await opened.close();
      }
    },
  );
  for (final afterCommit in [false, true]) {
    test(
      'killed importing process is reconciled only after lease release (committed=$afterCommit)',
      () async {
        final root = await Directory.systemTemp.createTemp('tricount-process-');
        addTearDown(() => root.delete(recursive: true));
        await Directory('${root.path}/secrets').create();
        final peer = await openSharedFixture(root);
        addTearDown(() async {
          await peer.workspace.dispose();
          await peer.ledger.close();
          await peer.sync.close();
        });
        final engine = File(Platform.resolvedExecutable).parent;
        final flutter = '${engine.parent.parent.parent.parent.path}/flutter';
        final runner = await Process.start(
          flutter,
          [
            'test',
            '--no-pub',
            '-r',
            'expanded',
            'test/support/tricount_import_process.dart',
          ],
          environment: {
            'BAGATELLE_TEST_IMPORT_ROOT': root.path,
            'BAGATELLE_TEST_IMPORT_AFTER_COMMIT': afterCommit ? 'yes' : 'no',
          },
        );
        final output = runner.stdout.transform(utf8.decoder).join();
        final errors = runner.stderr.transform(utf8.decoder).join();
        final ready = File('${root.path}/ready');
        int? holder;
        late GroupId group;
        try {
          for (var i = 0; i < 1000 && !await ready.exists(); i++) {
            await Future<void>.delayed(const Duration(milliseconds: 25));
          }
          expect(
            await ready.exists(),
            isTrue,
            reason: 'The child must actually reach the SQL commit boundary',
          );
          final state = jsonDecode(await ready.readAsString()) as List;
          holder = state[0] as int;
          group = GroupId.fromHex(state[1] as String);
          expect(
            (await peer.workspace.listGroups()).length,
            afterCommit ? 1 : 0,
          );
          final activeKey = await peer.workspace.keys.loadGroupSecret(group);
          expect(activeKey, isNotNull);
          activeKey?.fillRange(0, activeKey.length, 0);
          expect(
            (await peer.sync.readLocalShareProgress(
              peer.ledger.instanceUuid,
              group,
            )).pending,
            hasLength(3),
          );
          expect(Process.killPid(holder, ProcessSignal.sigkill), isTrue);
          holder = null;
          expect(
            await runner.exitCode.timeout(const Duration(seconds: 12)),
            isNot(0),
          );
          final visible = await peer.workspace.listGroups();
          expect(visible, hasLength(afterCommit ? 1 : 0));
          final finalKey = await peer.workspace.keys.loadGroupSecret(group);
          expect(finalKey != null, afterCommit);
          finalKey?.fillRange(0, finalKey.length, 0);
          expect(
            (await peer.sync.readLocalShareProgress(
              peer.ledger.instanceUuid,
              group,
            )).pending,
            hasLength(afterCommit ? 3 : 0),
          );
          expect(await SharedFixtureSecrets(root).read(_marker), isNull);
        } finally {
          if (holder != null) Process.killPid(holder, ProcessSignal.sigkill);
          runner.kill();
          await runner.exitCode;
          printOnFailure(await output);
          printOnFailure(await errors);
        }
      },
      skip: !Platform.isLinux,
      timeout: const Timeout(Duration(minutes: 2)),
    );
  }

  test('workspace shutdown cancels preparation before any commit', () async {
    final fixture = await _Fixture.create();
    final opened = await fixture.open();
    final source = await tricountFixture(rows: 20);
    final pending = opened.workspace.importTricount(
      source,
      '0',
      cancellation: TricountImportCancellation(),
      onCommit: () => fail('closed workspace must not enter commit'),
    );
    final cancelled = expectLater(
      pending,
      throwsA(
        isA<TricountImportException>().having(
          (error) => error.reason,
          'reason',
          TricountImportFailure.cancelled,
        ),
      ),
    );
    await opened.close();
    await cancelled;
    expect(fixture.secrets.values.containsKey(_marker), isFalse);
  });
  test(
    'a second isolate in the same app process cannot open the leased file',
    () async {
      final fixture = await _Fixture.create();
      final opened = await fixture.open();
      final path = opened.sync.nativePath!;
      final ledger = opened.ledger.instanceUuid;
      final release = (await tryTricountLock(path, ledger))!;
      try {
        final denied = await Isolate.run(() async {
          final second = await tryTricountLock(path, ledger);
          await second?.call();
          return second == null;
        });
        expect(denied, isTrue);
      } finally {
        await release();
        await opened.close();
      }
    },
  );
  for (final committed in [false, true]) {
    test(
      'an external process excludes marker access until killed (committed=$committed)',
      () async {
        final fixture = await _Fixture.create();
        final opened = await fixture.open();
        final initial = fixture.secrets.values.keys.toSet();
        fixture.secrets.blockCleanup = true;
        if (committed) {
          await _import(opened.workspace);
        } else {
          fixture.secrets.failAfter = 7;
          await expectLater(
            _import(opened.workspace),
            throwsA(isA<TricountImportException>()),
          );
        }
        final expected = committed
            ? (fixture.secrets.values.keys.toSet()..remove(_marker))
            : initial;
        final marker = fixture.secrets.values[_marker]!;
        final keysBeforeKill = fixture.secrets.values.keys.toSet();
        await opened.close();
        fixture.secrets.blockCleanup = false;
        final engine = File(Platform.resolvedExecutable).parent;
        final dart = '${engine.parent.parent.parent.path}/dart-sdk/bin/dart';
        final child = await Process.start(dart, [
          'test/support/tricount_lock_holder.dart',
          '${fixture.root.path}/sync.sqlite.tricount-lock',
        ]);
        try {
          expect(
            await child.stdout
                .transform(utf8.decoder)
                .transform(const LineSplitter())
                .first,
            'held',
          );
          final blocked = await fixture.open();
          try {
            fixture.secrets.markerReads = 0;
            expect(
              await blocked.workspace.listGroups(),
              hasLength(committed ? 1 : 0),
            );
            expect(
              fixture.secrets.markerReads,
              0,
              reason: 'The lease covers even the first marker read',
            );
            expect(fixture.secrets.values[_marker], marker);
            expect(fixture.secrets.values.keys.toSet(), keysBeforeKill);
          } finally {
            await blocked.close();
          }
        } finally {
          child.kill(ProcessSignal.sigkill);
          await child.exitCode;
        }
        final recovered = await fixture.open();
        try {
          final groups = await recovered.workspace.listGroups();
          expect(groups, hasLength(committed ? 1 : 0));
          expect(fixture.secrets.values.keys.toSet(), expected);
          if (committed) {
            final group = groups.single.groupId;
            expect(
              await recovered.workspace.inviteLink(
                group,
                targetMemberId: MemberId('m1'),
              ),
              isA<Uri>(),
            );
            expect(
              (await recovered.sync.readLocalShareProgress(
                recovered.ledger.instanceUuid,
                group,
              )).pending,
              hasLength(3),
            );
          }
        } finally {
          await recovered.close();
        }
      },
      skip: !Platform.isLinux,
    );
  }

  for (final corruption in [
    'repeated claim',
    'missing seat',
    'journal exists',
  ]) {
    test('retains secrets of an uncertain marker ($corruption)', () async {
      final fixture = await _Fixture.create();
      final opened = await fixture.open();
      fixture.secrets.failAfter = 7;
      fixture.secrets.blockCleanup = true;
      await expectLater(
        _import(opened.workspace),
        throwsA(isA<TricountImportException>()),
      );
      final marker = jsonDecode(
        utf8.decode(fixture.secrets.values[_marker]!),
      ) as Map<String, Object?>;
      final group = GroupId.fromHex(marker['group'] as String);
      if (corruption == 'journal exists') {
        // A structurally valid journal row without local metadata must never
        // be interpreted as proof that the group's keys are unowned.
        await fixture.sql(
          DatabaseSlot.ledger,
          "INSERT INTO ops(group_id, op_id, unsigned_core, signature) "
          "VALUES ('${group.toHex()}', '${'1' * 64}', X'00', X'00')",
        );
      } else {
        final claims = corruption == 'repeated claim' ? ['m1', 'm1'] : ['m1'];
        marker['claims'] = claims;
        final fields = [
          marker['ledger'],
          marker['group'],
          marker['owner'],
          marker['seats'],
          claims,
        ];
        marker['checksum'] = Bytes32.sha256(utf8.encode(jsonEncode(fields)))
            .toHex();
        await fixture.secrets.write(_marker, utf8.encode(jsonEncode(marker)));
      }
      final baseline = fixture.secrets.values.keys.toSet();
      await opened.close();
      fixture.secrets.blockCleanup = false;
      final reopened = await fixture.open();
      try {
        expect(await reopened.workspace.listGroups(), isEmpty);
        expect(fixture.secrets.values.keys.toSet(), baseline);
        await expectLater(
          _import(reopened.workspace),
          throwsA(isA<TricountImportException>()),
        );
      } finally {
        await reopened.close();
      }
    });
  }

  test(
    'cold encrypted read of 220 expenses leaves the event loop responsive',
    () async {
      final fixture = await _Fixture.create();
      final seeded = await fixture.open();
      final result = await seeded.workspace.importTricount(
        await tricountFixture(
          rows: 220,
          members: 12,
          everyone: true,
          amount: '120',
        ),
        '0',
        cancellation: TricountImportCancellation(),
        onCommit: () {},
      );
      await seeded.close();
      final reopened = await fixture.open();
      try {
        final clock = Stopwatch()..start();
        var last = 0;
        var worst = 0;
        final timer = Timer.periodic(const Duration(milliseconds: 10), (_) {
          final now = clock.elapsedMilliseconds;
          if (now - last > worst) worst = now - last;
          last = now;
        });
        final rows = await reopened.ledger.readOps(result.group);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        timer.cancel();
        stdout.writeln(
          'Cold journal read: largest 10 ms timer gap = ${worst}ms',
        );
        expect(rows, hasLength(221));
        expect(worst, lessThan(500));
        await fixture.sql(DatabaseSlot.ledger, '''
        UPDATE ops SET signature = zeroblob(64)
         WHERE local_seq IN (SELECT local_seq FROM ops ORDER BY local_seq LIMIT 8)
      ''');
        await expectLater(
          reopened.ledger.readOps(result.group),
          throwsFormatException,
        );
      } finally {
        await reopened.close();
      }
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test(
    'another workspace cannot reconcile an import paused before SQL merge',
    () async {
      final fixture = await _Fixture.create();
      final atMerge = Completer<void>();
      final merge = Completer<void>();
      final first = await fixture.open(
        beforeMerge: () async {
          atMerge.complete();
          await merge.future;
        },
      );
      final second = await fixture.open();
      final pending = _import(first.workspace);
      try {
        await atMerge.future;
        final marker =
            jsonDecode(utf8.decode(fixture.secrets.values[_marker]!)) as Map;
        final id = GroupId.fromHex(marker['group'] as String);
        var remained = false;
        try {
          expect(await second.workspace.listGroups(), isEmpty);
          remained = fixture.secrets.values.containsKey(_marker);
        } finally {
          merge.complete();
          await pending;
        }
        expect(
          fixture.secrets.values.containsKey('group.v1/${id.toHex()}'),
          isTrue,
        );
        expect(
          (await first.sync.readLocalShareProgress(
            first.ledger.instanceUuid,
            id,
          )).pending,
          hasLength(3),
        );
        expect(remained, isTrue);
      } finally {
        await second.close();
        await first.close();
      }
    },
  );

  for (final marker in [
    'broken',
    '{"ledger":"wrong","group":"wrong","claims":[]}',
  ]) {
    test(
      'ordinary groups remain available with uncertain import marker $marker',
      () async {
        final fixture = await _Fixture.create();
        final opened = await fixture.open();
        final existing = await opened.workspace.create(
          title: 'Existing',
          members: [(name: 'Alex', weight: 1)],
          currency: Currency.eur,
          policy: AccountingPolicy.twoPocketFiatPreserved,
        );
        await fixture.secrets.write(_marker, utf8.encode(marker));
        final baseline = fixture.secrets.values.keys.toSet();
        await opened.close();
        final reopened = await fixture.open();
        try {
          expect(
            (await reopened.workspace.listGroups()).single.groupId,
            existing,
          );
          expect(await reopened.workspace.inviteLink(existing), isA<Uri>());
          await expectLater(
            _import(reopened.workspace),
            throwsA(isA<TricountImportException>()),
          );
          expect(fixture.secrets.values.keys.toSet(), baseline);
        } finally {
          await reopened.close();
        }
      },
    );
  }
  test(
    'the first concurrent group listing cannot clean up an active import',
    () async {
      final fixture = await _Fixture.create();
      final opened = await fixture.open();
      final markerWritten = Completer<void>();
      final resume = Completer<void>();
      fixture.secrets.afterMarkerWrite = () {
        markerWritten.complete();
        return resume.future;
      };
      final importing = _import(opened.workspace);
      try {
        await markerWritten.future;
        expect(await opened.workspace.listGroups(), isEmpty);
        expect(fixture.secrets.values.containsKey(_marker), isTrue);
      } finally {
        resume.complete();
        try {
          await importing;
          expect(await opened.workspace.listGroups(), hasLength(1));
        } finally {
          await opened.close();
        }
      }
    },
  );

  for (final number in List.generate(7, (i) => i + 1)) {
    test('restart reconciles after secret write $number', () async {
      final fixture = await _Fixture.create();
      final opened = await fixture.open();
      final baseline = fixture.secrets.values.keys.toSet();
      fixture.secrets.failAfter = number;
      fixture.secrets.blockCleanup = true;
      await expectLater(
        _import(opened.workspace),
        throwsA(isA<TricountImportException>()),
      );
      expect(fixture.secrets.values.containsKey(_marker), isTrue);
      fixture.secrets.blockCleanup = false;
      await opened.close();
      final reopened = await fixture.open();
      try {
        expect(await reopened.workspace.listGroups(), isEmpty);
        expect(fixture.secrets.values.keys.toSet(), baseline);
        await _import(reopened.workspace);
        final retried = (await reopened.ledger.listGroups()).single.groupId;
        expect(await reopened.ledger.readOps(retried), hasLength(3));
        expect(await reopened.workspace.relays(retried), [_relay]);
      } finally {
        await reopened.close();
      }
    });
  }

  for (final (name, database, trigger) in [
    (
      'baseline',
      DatabaseSlot.sync,
      "BEFORE INSERT ON sync_meta WHEN NEW.key LIKE 'local-writes/%'",
    ),
    (
      'reservation',
      DatabaseSlot.sync,
      "BEFORE INSERT ON sync_meta WHEN NEW.key LIKE 'local-writes/%' AND EXISTS "
          '(SELECT 1 FROM sync_meta WHERE key = NEW.key)',
    ),
    (
      'after genesis',
      DatabaseSlot.ledger,
      'BEFORE INSERT ON ops WHEN (SELECT COUNT(*) FROM ops) = 1',
    ),
    ('openings', DatabaseSlot.ledger, 'BEFORE UPDATE OF openings_json ON ops'),
    ('local metadata', DatabaseSlot.ledger, 'BEFORE INSERT ON groups'),
  ]) {
    test('encrypted restart rolls back failure at $name', () async {
      final fixture = await _Fixture.create();
      final opened = await fixture.open();
      final baseline = fixture.secrets.values.keys.toSet();
      await fixture.sql(
        database,
        "CREATE TRIGGER fixture_failure $trigger "
        "BEGIN SELECT RAISE(ABORT, 'synthetic failure'); END;",
      );
      fixture.secrets.blockCleanup = true;
      await expectLater(
        _import(opened.workspace),
        throwsA(isA<TricountImportException>()),
      );
      final pending =
          jsonDecode(utf8.decode(fixture.secrets.values[_marker]!)) as Map;
      final group = GroupId.fromHex(pending['group'] as String);
      fixture.secrets.blockCleanup = false;
      await opened.close();
      final reopened = await fixture.open();
      try {
        expect(await reopened.workspace.listGroups(), isEmpty);
        expect(await reopened.ledger.readOps(group), isEmpty);
        expect(
          (await reopened.sync.readLocalShareProgress(
            reopened.ledger.instanceUuid,
            group,
          )).pending,
          isEmpty,
        );
        expect(fixture.secrets.values.keys.toSet(), baseline);
        await fixture.sql(database, 'DROP TRIGGER fixture_failure');
        await _import(reopened.workspace);
        final retried = (await reopened.ledger.listGroups()).single.groupId;
        expect(await reopened.ledger.readOps(retried), hasLength(3));
        expect(await reopened.workspace.relays(retried), [_relay]);
      } finally {
        await reopened.close();
      }
    });
  }

  for (final failedRead in [false, true]) {
    test(
      'lost commit reply never deletes committed keys (failedRead=$failedRead)',
      () async {
        final fixture = await _Fixture.create();
        final opened = await fixture.open(
          loseReply: true,
          failRead: failedRead,
        );
        if (failedRead) {
          await expectLater(
            _import(opened.workspace),
            throwsA(
              isA<TricountImportException>().having(
                (error) => error.reason,
                'reason',
                TricountImportFailure.unknown,
              ),
            ),
          );
          expect(fixture.secrets.values.containsKey(_marker), isTrue);
        } else {
          await _import(opened.workspace);
        }
        await opened.close();
        final reopened = await fixture.open();
        try {
          final group = (await reopened.workspace.listGroups()).single.groupId;
          expect(await reopened.ledger.readOps(group), hasLength(3));
          expect(await reopened.workspace.currentMember(group), MemberId('m0'));
          expect(await reopened.workspace.relays(group), [_relay]);
          expect(
            await reopened.workspace.shareState(group),
            GroupShareState.unsharedLocalWrites,
          );
          expect(
            await reopened.workspace.inviteLink(
              group,
              targetMemberId: MemberId('m1'),
            ),
            isA<Uri>(),
          );
          expect(fixture.secrets.values.containsKey(_marker), isFalse);
          expect(
            fixture.secrets.values.values.any(
              (value) => String.fromCharCodes(value).contains(fixtureToken),
            ),
            isFalse,
          );
        } finally {
          await reopened.close();
        }
      },
    );
  }

  test('cancellation before commit cannot leave a journal or marker', () async {
    final fixture = await _Fixture.create();
    final opened = await fixture.open();
    try {
      final source = await tricountFixture();
      final cancel = TricountImportCancellation();
      final outcome = opened.workspace.importTricount(
        source,
        '0',
        cancellation: cancel,
        onCommit: () => fail('cancelled work must not enter commit'),
      );
      cancel.cancel();
      await expectLater(
        outcome,
        throwsA(
          isA<TricountImportException>().having(
            (error) => error.reason,
            'reason',
            TricountImportFailure.cancelled,
          ),
        ),
      );
      expect(await opened.workspace.listGroups(), isEmpty);
      expect(fixture.secrets.values.containsKey(_marker), isFalse);
    } finally {
      await opened.close();
    }
  });

  test(
    'cancellation at the commit boundary cannot discard a committed group',
    () async {
      final fixture = await _Fixture.create();
      final opened = await fixture.open();
      try {
        final cancel = TricountImportCancellation();
        var enteredCommit = false;
        final result = await opened.workspace.importTricount(
          await tricountFixture(),
          '1',
          cancellation: cancel,
          onCommit: () {
            enteredCommit = true;
            cancel.cancel();
          },
        );
        expect(enteredCommit, isTrue);
        expect(
          (await opened.workspace.listGroups()).single.groupId,
          result.group,
        );
        expect(await opened.ledger.readOps(result.group), hasLength(3));
        expect(fixture.secrets.values.containsKey(_marker), isFalse);
      } finally {
        await opened.close();
      }
    },
  );
}

Future<Object> _import(GroupWorkspace workspace) async =>
    workspace.importTricount(
      await tricountFixture(),
      '1',
      cancellation: TricountImportCancellation(),
      onCommit: () {},
    );

final class _Fixture {
  _Fixture(this.root);
  final Directory root;
  final secrets = _FixtureSecrets();
  BagatelleKeyManager get keys => BagatelleKeyManager(secrets);
  static Future<_Fixture> create() async {
    final dir = await Directory.systemTemp.createTemp('tricount-recovery-');
    addTearDown(() => dir.delete(recursive: true));
    final fixture = _Fixture(dir);
    addTearDown(fixture.secrets.close);
    return fixture;
  }

  Future<void> sql(DatabaseSlot slot, String statement) async {
    final key = (await keys.getOrCreateDatabaseKey(slot)).copyBytes();
    final db = openNativeEncryptedDatabase(
      '${root.path}/${slot.name}.sqlite',
      key,
    );
    try {
      db.execute(statement);
    } finally {
      key.fillRange(0, key.length, 0);
      db.close();
    }
  }

  Future<_Opened> open({
    bool loseReply = false,
    bool failRead = false,
    Future<void> Function()? beforeMerge,
  }) async {
    final key = (await keys.getOrCreateDatabaseKey(DatabaseSlot.ledger))
        .copyBytes();
    final ledger = LedgerRepository(
      await LedgerDatabase.openNative('${root.path}/ledger.sqlite', key),
    );
    key.fillRange(0, key.length, 0);
    final sync = await SyncStore.openNative('${root.path}/sync.sqlite', keys);
    final workspace = GroupWorkspace(
      ledger: loseReply || beforeMerge != null
          ? _LostReply(
              ledger,
              failRead,
              loseReply: loseReply,
              beforeMerge: beforeMerge,
            )
          : ledger,
      secrets: secrets,
      keys: keys,
      syncStore: sync,
      historicalQuote: (_, _) async => null,
      spotQuote: (_) async => null,
      inviteBase: Uri.parse('bagatelle://invite'),
      defaultRelays: [_relay],
      syncDebounce: const Duration(hours: 1),
    );
    return _Opened(workspace, ledger, sync);
  }
}

final class _Opened {
  _Opened(this.workspace, this.ledger, this.sync);
  final GroupWorkspace workspace;
  final LedgerRepository ledger;
  final SyncStore sync;
  Future<void> close() async {
    await workspace.dispose();
    await ledger.close();
    await sync.close();
  }
}

final class _FixtureSecrets extends SecretsStore {
  final values = <String, Uint8List>{};
  final pending = <String, Uint8List>{};
  bool stageWrites = false;
  bool failFlush = false;
  void Function(List<String> pending)? afterFlush;
  Future<void> Function()? beforeMarkerRead;
  int markerReads = 0;
  Future<void> Function()? afterMarkerWrite;
  int? failAfter;
  bool blockCleanup = false;
  @override
  bool get isPersistent => true;
  @override
  Future<Uint8List?> read(String key) async {
    if (key == _marker) {
      markerReads++;
      await beforeMarkerRead?.call();
    }
    return (pending[key] ?? values[key])?.sublist(0);
  }

  @override
  Future<void> write(String key, Uint8List value) async {
    (stageWrites ? pending : values)[key] = value.sublist(0);
    if (key == _marker) await afterMarkerWrite?.call();
    if (failAfter case final n?) {
      failAfter = n - 1;
      if (n == 1) throw StateError('Synthetic interruption after write');
    }
  }

  @override
  Future<bool> writeIfAbsent(String key, Uint8List value) async {
    if (values.containsKey(key) || pending.containsKey(key)) return false;
    await write(key, value);
    return true;
  }

  @override
  Future<void> delete(String key) async {
    if (blockCleanup) throw StateError('Synthetic interruption during cleanup');
    pending.remove(key);
    final value = values.remove(key);
    value?.fillRange(0, value.length, 0);
  }

  @override
  Future<void> flush() async {
    if (failFlush) throw StateError('Synthetic durability failure');
    values.addAll(pending);
    final written = pending.keys.toList();
    pending.clear();
    afterFlush?.call(written);
  }

  @override
  void close() {
    for (final value in values.values) {
      value.fillRange(0, value.length, 0);
    }
    values.clear();
  }
}

final class _LostReply implements GroupLedgerStore {
  _LostReply(
    this.inner,
    this.failRead, {
    required this.loseReply,
    this.beforeMerge,
  });
  final LedgerRepository inner;
  final bool failRead;
  final bool loseReply;
  final Future<void> Function()? beforeMerge;
  bool _pending = false;
  @override
  String get instanceUuid => inner.instanceUuid;
  @override
  Future<List<LocalLedgerGroup>> listGroups() => inner.listGroups();
  @override
  Future<List<StoredLedgerOp>> readOps(
    GroupId id, {
    int afterLocalSeq = 0,
    int? limit,
  }) => inner.readOps(id, afterLocalSeq: afterLocalSeq, limit: limit);
  @override
  Future<LocalLedgerGroup?> readLocalGroup(GroupId id) async {
    if (_pending) {
      _pending = false;
      throw StateError('Synthetic unavailable read');
    }
    return inner.readLocalGroup(id);
  }

  @override
  Future<void> mergeWithLocalGroup(
    Iterable<LedgerOpEntry> entries,
    GroupId group,
    LocalLedgerGroup Function(LocalLedgerGroup?) update,
  ) async {
    await beforeMerge?.call();
    await inner.mergeWithLocalGroup(entries, group, update);
    if (loseReply) {
      _pending = failRead;
      throw StateError('Synthetic lost commit reply');
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
