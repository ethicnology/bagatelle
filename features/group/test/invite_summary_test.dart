import 'package:group/group.dart';
import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';
import 'package:test/test.dart';

import '../../../packages/ledger/test/fixtures.dart' as fixture;

void main() {
  test('the plain-text summary writes grouped amounts with one sats unit', () {
    final summary = formatGroupSummary(
      'Séjour Lisbonne',
      Pocket.sats,
      GroupProjector.project(LisbonDemoFixture.load()),
      const {},
    );

    expect(summary, contains('Total du groupe : 17\u202F500 sats'));
    expect(summary, isNot(contains('₿')));
    expect(summary, isNot(contains('sats sats')));
    for (final line
        in summary.split('\n').where((line) => line.contains('sats'))) {
      expect(line, matches(RegExp(r': [−+]?\d+(?:\u202F\d{3})* sats$')));
    }
  });

  test('sats standard summarizes finalized sats even from the EUR tab', () {
    final root = fixture.genesis(policy: AccountingPolicy.satsStandardAtT0);
    final expense = fixture.sign(
      root,
      fixture.expense(
        amount: BigInt.from(1000),
        pocket: fixture.eur,
        t0: fixture.rate(price: '50000'),
      ),
    );
    final summary = formatGroupSummary(
      'Voyage',
      fixture.eur,
      GroupProjector.project([root, expense]),
      const {},
    );
    expect(summary, contains('Total du groupe : 20\u202F000 sats'));
    expect(summary, contains('m1 → m0 : 20\u202F000 sats'));
    expect(summary, isNot(contains('0,00 €')));
  });

  test('sats standard counts expenses still waiting for a T0 rate', () {
    final root = fixture.genesis(policy: AccountingPolicy.satsStandardAtT0);
    final pending = [
      for (final amount in [100, 200])
        fixture.sign(
          root,
          fixture.expense(amount: BigInt.from(amount), pocket: fixture.eur),
        ),
    ];
    final summary = formatGroupSummary(
      'Voyage',
      fixture.eur,
      GroupProjector.project([root, ...pending]),
      const {},
    );
    expect(summary, contains('2 dépenses attendent un cours T0 définitif.'));
  });

  test('a settled EUR pocket does not hide debts in the sats pocket', () {
    final root = fixture.genesis();
    final eur = fixture.sign(
      root,
      fixture.expense(
        amount: BigInt.from(1000),
        pocket: fixture.eur,
        participants: [ExpenseShareSpec(memberId: fixture.alice)],
      ),
    );
    final sats = fixture.sign(
      root,
      fixture.expense(amount: BigInt.from(20000)),
    );
    final summary = formatGroupSummary(
      'Voyage',
      fixture.eur,
      GroupProjector.project([root, eur, sats]),
      const {},
    );
    expect(summary, contains('Total du groupe : 10,00 €'));
    expect(summary, contains('m1 → m0 : 20\u202F000 sats'));
    expect(summary, isNot(contains('Aucun remboursement')));
  });
}
