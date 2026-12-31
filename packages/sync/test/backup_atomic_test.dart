import 'dart:convert';
import 'dart:typed_data';

import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';
import 'package:secrets/secrets.dart';
import 'package:sync/sync.dart';
import 'package:test/test.dart';

import 'doubles.dart';

void main() {
  for (final version in [1, 2]) {
    test('restores an exported v$version invite charter with a null name', () async {
      final root = genesis();
      final source = MemoryLedgerStore();
      final destination = MemoryLedgerStore();
      final secrets = InMemorySecretsStore();
      addTearDown(source.close);
      addTearDown(destination.close);
      addTearDown(secrets.close);
      final fragment = version == 1
          ? '#bagatelle=v1.${encodeBase64Url(Uint8List.fromList(utf8.encode(jsonEncode([
              encodeBase64Url(seed),
              LedgerWireCodec.encodeEntry(LedgerOpEntry(root)),
              ['Incoming', 'Alice', null],
              <Object?>[],
            ]))))}'
          : InviteFragmentCodec.encode(
              GroupInvite(
                groupSecret32: seed,
                groupTitle: 'Incoming',
                members: [
                  MemberCharterEntry(id: alice, localDisplayName: 'Alice'),
                  MemberCharterEntry(id: bob, defaultWeight: 2),
                ],
                genesis: root,
                relays: [],
              ),
            );
      final invite = InviteFragmentCodec.decode(fragment);
      await invite.join(source, BagatelleKeyManager(secrets));
      await source.merge([LedgerOpEntry(sign(root, expense(amount: 11)))]);
      final codec = BagatelleBackupCodec(seed);
      final backup = await codec.export(source, root.groupId);
      await codec.importAndMerge(
        backup.bytes,
        groupId: root.groupId,
        ledger: destination,
      );
      final restored = await destination.readLocalGroup(root.groupId);
      expect(jsonDecode(restored!.charterJson), {
        'members': [
          ['m0', 1, 'Alice'],
          ['m1', 2, null],
        ],
      });
      expect(await destination.readOps(root.groupId), hasLength(2));
    });
  }

  for (final (invalid, charter, refs) in [
    ('charter', '[', '{}'),
    ('private references', '{}', '['),
    ('charter member data', '{"members":[["wrong",1,"Name"]]}', '{}'),
    ('charter member name', '{"members":[["m0",1,42]]}', '{}'),
    ('private reference value', '{}', '{"ref":42}'),
  ]) {
    test(
      'authenticated backup with malformed $invalid changes nothing',
      () async {
        final root = genesis();
        final ledger = MemoryLedgerStore();
        addTearDown(ledger.close);
        final before = ledger.snapshot();
        final exportId = Uint8List(16);
        final metadata = [
          'Incoming',
          charter,
          refs,
          root.hlc.physicalUtcMinute,
        ];
        final frame = await EnvelopeCodec(seed).sealBackupFrame(
          Uint8List.fromList(
            utf8.encode(
              jsonEncode([
                root.groupId.toHex(),
                metadata,
                [LedgerWireCodec.encodeEntry(LedgerOpEntry(root))],
              ]),
            ),
          ),
          exportId: exportId,
          index: 0,
          count: 1,
        );
        final bytes =
            (BytesBuilder()
                  ..add(utf8.encode('bagatelle-backup-v1'))
                  ..add(exportId)
                  ..add((ByteData(4)..setUint32(0, 1)).buffer.asUint8List())
                  ..add(
                    (ByteData(
                      4,
                    )..setUint32(0, frame.length)).buffer.asUint8List(),
                  )
                  ..add(frame))
                .takeBytes();
        await expectLater(
          BagatelleBackupCodec(seed)
              .importAndMerge(bytes, groupId: root.groupId, ledger: ledger),
          throwsA(isA<SyncAuthException>()),
        );
        expect(ledger.snapshot(), before);
      },
    );
  }

  test(
    'metadata persistence failure rolls back the journal and allows reimport',
    () async {
      final root = genesis();
      final source = MemoryLedgerStore();
      var rejectMetadata = true;
      final failure = StateError('Metadata unavailable');
      final destination = MemoryLedgerStore(
        persist: (snapshot) async {
          if (rejectMetadata && snapshot.contains('Incoming')) throw failure;
        },
      );
      addTearDown(source.close);
      addTearDown(destination.close);
      await source.merge([
        LedgerOpEntry(root),
        LedgerOpEntry(sign(root, expense(amount: 11))),
      ]);
      await destination.merge([LedgerOpEntry(root)]);
      await source.saveLocalGroup(
        LocalLedgerGroup(
          groupId: root.groupId,
          localTitle: 'Incoming',
          charterJson: '{}',
          localPrivateRefsJson: '{}',
          createdAtUtcMinute: root.hlc.physicalUtcMinute,
        ),
      );
      final codec = BagatelleBackupCodec(seed);
      final backup = await codec.export(source, root.groupId);
      Future<void> import() => codec.importAndMerge(
        backup.bytes,
        groupId: root.groupId,
        ledger: destination,
      );
      final before = destination.snapshot();
      await expectLater(import(), throwsA(same(failure)));
      expect(destination.snapshot() == before, isTrue);
      rejectMetadata = false;
      await import();
      final after = destination.snapshot();
      expect((await destination.readOps(root.groupId)).length, 2);
      expect(
        (await destination.readLocalGroup(root.groupId))?.localTitle,
        'Incoming',
      );
      await import();
      expect(destination.snapshot() == after, isTrue);
    },
  );
}
