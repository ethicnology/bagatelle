import 'package:test/test.dart';
import 'package:tricount/tricount.dart';

import 'fixtures.dart';

void main() {
  test('unusable labels never discard valid accounting rows', () async {
    final original = entry(id: 21);
    final absent = {
      'RegistryEntry': <String, Object?>{
        ...original['RegistryEntry']! as MapJson,
        'description': null,
      },
    };
    final result = await parseTricountRegistry(
      bytes(
        registry(
          rows: [
            entry(title: '${'a' * 253}😀\u202e'),
            absent,
          ],
        ),
      ),
    );
    expect(result.rows, hasLength(2));
    expect(result.skipped, isEmpty);
    expect(result.balances['10'], BigInt.from(2000));
    expect(result.rows.map((row) => row.labelAdjusted), [true, true]);
  });
}
