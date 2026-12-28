import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';
import 'package:test/test.dart';

import 'fixtures.dart';

void main() {
  for (final pocket in [eur, Pocket.sats]) {
    test(
      '${pocket.currency} concurrent requests only count causally linked repayments',
      () async {
        final firstPeer = MemoryLedgerStore();
        final secondPeer = MemoryLedgerStore();
        addTearDown(firstPeer.close);
        addTearDown(secondPeer.close);
        final root = genesis();
        final bill = sign(
          root,
          expense(amount: BigInt.from(7950), pocket: pocket),
        );
        final a = opaqueId(1);
        final b = opaqueId(2);
        SettlementRequested request(String id) => SettlementRequested(
          requestId: id,
          debtorId: bob,
          creditorId: alice,
          pocket: pocket,
          amount: BigInt.from(7950),
        );
        final requestA = sign(root, request(a), parents: [bill]);
        final requestB = sign(root, request(b), parents: [bill]);
        for (final (peer, op) in [
          (firstPeer, requestA),
          (secondPeer, requestB),
        ]) {
          await peer.merge([root, bill, op].map(LedgerOpEntry.new));
        }
        final linked = sign(
          root,
          settlement(3, amount: 2000, pocket: pocket, requestId: a),
          author: 4,
          parents: [requestA],
        );
        final unlinked = sign(
          root,
          settlement(4, amount: 1000, pocket: pocket),
          author: 4,
          parents: [requestB],
        );
        final unseen = sign(
          root,
          settlement(5, amount: 100, pocket: pocket, requestId: b),
          author: 4,
          parents: [linked],
        );
        await firstPeer.merge([linked, unseen].map(LedgerOpEntry.new));
        await secondPeer.append(unlinked);
        await firstPeer.merge(
          (await secondPeer.readOps(root.groupId)).map((row) => row.entry),
        );
        await secondPeer.merge(
          (await firstPeer.readOps(root.groupId)).map((row) => row.entry),
        );
        for (final peer in [firstPeer, secondPeer]) {
          final projection = await peer.project(root.groupId);
          expect(
            projection.openSettlementRequests[a]?.remainingAmount,
            BigInt.from(5950),
          );
          expect(
            projection.openSettlementRequests[b]?.remainingAmount,
            BigInt.from(7950),
          );
          expect(balance(projection, alice, pocket), BigInt.from(4850));
          expect(projection.settlements, hasLength(3));
        }
      },
    );
  }
}
