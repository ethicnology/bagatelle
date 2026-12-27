import 'package:group/group.dart';
import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';
import 'package:test/test.dart';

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
        in summary.split('\n').where((line) => line.contains(' : '))) {
      expect(line, matches(RegExp(r': [−+]?\d+(?:\u202F\d{3})* sats$')));
    }
  });
}
