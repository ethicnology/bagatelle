import 'dart:convert';

import 'package:tricount/tricount.dart';

const fixtureToken = 'fake_tricount_capability_123';

Future<TricountPreview> tricountFixture({
  int members = 3,
  int rows = 2,
  String currency = 'EUR',
  String amount = '10',
  List<String>? names,
  String title = 'Estuary weekend',
  String label = 'Night train',
  bool partial = false,
  bool cancelOut = false,
  bool everyone = false,
}) {
  Map<String, Object> member(int i) => {
    'RegistryMembershipNonUser': {
      'id': i,
      'uuid': 'm$i',
      'alias': {'display_name': names?[i] ?? (i < 2 ? 'Camille' : 'Idris $i')},
      'status': i == members - 1 ? 'INACTIVE' : 'ACTIVE',
    },
  };
  final money = {'currency': currency, 'value': '-$amount'};
  Map<String, Object> row(int i, String type) => {
    'RegistryEntry': {
      'id': i,
      'uuid': 'r$i',
      'description': label,
      'status': 'ACTIVE',
      'type': 'MANUAL',
      'category': 'TRANSPORT',
      'type_transaction': type,
      'date': '2026-10-11',
      'membership_owned': member(cancelOut ? i % 2 : 0),
      'amount': money,
      'amount_local': money,
      'allocations': [
        for (final memberId
            in everyone
                ? List<int>.generate(members, (index) => index)
                : [cancelOut ? (i + 1) % 2 : 1])
          {
            'membership': member(memberId),
            'type': 'AMOUNT',
            'amount': everyone ? {'currency': currency, 'value': '-10'} : money,
            'amount_local': everyone
                ? {'currency': currency, 'value': '-10'}
                : money,
          },
      ],
    },
  };
  return parseTricountRegistry(
    utf8.encode(
      jsonEncode({
        'title': title,
        'id': 1,
        'uuid': 'fixture-registry',
        'currency': currency,
        'memberships': [for (var i = 0; i < members; i++) member(i)],
        'all_registry_entry': [
          for (var i = 0; i < rows; i++) row(i, 'NORMAL'),
          if (partial) row(rows, 'BALANCE'),
          if (partial) row(rows + 1, 'INCOME'),
        ],
      }),
    ),
  );
}
