import 'package:flutter_test/flutter_test.dart';
import 'package:group/group.dart';
import 'package:group/src/amounts.dart';
import 'package:kit/kit.dart';
import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';
import 'package:secrets/secrets.dart';
import 'package:sync/sync.dart';

GroupWorkspace _workspace() {
  final secrets = InMemorySecretsStore();
  return GroupWorkspace(
    ledger: MemoryLedgerStore(),
    secrets: secrets,
    keys: BagatelleKeyManager(secrets),
    syncStore: SyncStore.memory(),
    historicalQuote: (_, _) async => null,
    spotQuote: (_) async => null,
    inviteBase: Uri.https('bagatelle.app'),
    demo: false,
  );
}

Future<void> _disposeWorkspace(GroupWorkspace workspace) async {
  await workspace.dispose();
  await workspace.ledger.close();
  await workspace.syncStore.close();
  workspace.secrets.close();
}

void main() {
  test(
    'lossless Bitcoin draft conversion and exact BigInt op creation in BTC mode',
    () async {
      final workspace = _workspace();
      addTearDown(() => _disposeWorkspace(workspace));
      final group = await workspace.create(
        title: 'Lisbonne',
        currency: Currency.eur,
        policy: AccountingPolicy.twoPocketFiatPreserved,
        members: const [(name: 'Alice', weight: 1), (name: 'Bob', weight: 1)],
        startInSats: true,
      );
      final projection = await workspace.project(group);
      final alice = projection.members.keys.first;
      final cubit = ExpensesCubit(
        workspace,
        group,
        fiat: Currency.eur,
        pocket: Pocket.sats,
        payer: alice,
        members: projection.members,
      );
      addTearDown(cubit.close);

      cubit.setDigits('2300');
      expect(cubit.state.digits, '2300');

      cubit.setBitcoinUnit(BitcoinUnit.btc);
      expect(cubit.state.digits, '0,000023');

      cubit.setBitcoinUnit(BitcoinUnit.sats);
      expect(cubit.state.digits, '2300');

      cubit.setBitcoinUnit(BitcoinUnit.btc);
      expect(cubit.state.digits, '0,000023');
      expect(await cubit.save('Espresso'), isNotNull);

      final updated = await workspace.project(group);
      expect(updated.expenses, hasLength(1));
      expect(updated.expenses.single.expense.pocket, Pocket.sats);
      expect(updated.expenses.single.expense.amount, BigInt.from(2300));
    },
  );

  test(
    'GroupSettingsCubit persists brightness and bitcoinUnit across reloads',
    () async {
      final workspace = _workspace();
      addTearDown(() => _disposeWorkspace(workspace));

      final first = GroupSettingsCubit(workspace);
      expect(first.state.brightness, KitBrightness.oled);
      expect(first.state.bitcoinUnit, BitcoinUnit.sats);

      first.toggleTheme();
      first.toggleBitcoinUnit();
      expect(first.state.brightness, KitBrightness.paper);
      expect(first.state.bitcoinUnit, BitcoinUnit.btc);
      await Future<void>.delayed(Duration.zero);
      await first.close();

      final second = GroupSettingsCubit(workspace);
      addTearDown(second.close);
      await second.loadPreferences();
      expect(second.state.brightness, KitBrightness.paper);
      expect(second.state.bitcoinUnit, BitcoinUnit.btc);
    },
  );

  test('convertBitcoinDraft preserves invalid drafts without wiping to zero', () {
    expect(
      convertBitcoinDraft('abc', from: BitcoinUnit.sats, to: BitcoinUnit.btc),
      'abc',
    );
    expect(
      convertBitcoinDraft('', from: BitcoinUnit.sats, to: BitcoinUnit.btc),
      '',
    );
    expect(
      convertBitcoinDraft('2300', from: BitcoinUnit.sats, to: BitcoinUnit.btc),
      '0,000023',
    );
    expect(
      convertBitcoinDraft(
        '0,000023',
        from: BitcoinUnit.btc,
        to: BitcoinUnit.sats,
      ),
      '2300',
    );
  });

  test(
    'a unit toggle neither loses Int64 precision nor reinterprets overflow',
    () {
      const maximumSats = '9223372036854775807';
      const maximumBtc = '92233720368,54775807';
      expect(
        convertBitcoinDraft(
          maximumSats,
          from: BitcoinUnit.sats,
          to: BitcoinUnit.btc,
        ),
        maximumBtc,
      );
      expect(
        convertBitcoinDraft(
          maximumBtc,
          from: BitcoinUnit.btc,
          to: BitcoinUnit.sats,
        ),
        maximumSats,
      );
      // This is out of range as BTC, but would be a valid and unrelated
      // amount if the original draft were simply copied to the sats field.
      expect(
        convertBitcoinDraft(
          '100000000000',
          from: BitcoinUnit.btc,
          to: BitcoinUnit.sats,
        ),
        isEmpty,
      );
    },
  );
}
