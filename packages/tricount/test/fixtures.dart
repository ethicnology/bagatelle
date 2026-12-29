import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:test/test.dart';
import 'package:tricount/tricount.dart';

const shareToken = 'synthetic_capability_123';
const sessionToken = 'synthetic-session-token';
const unsafeText = 'synthetic-provider-detail';
final shareLink = TricountShareLink.parse('https://tricount.com/$shareToken');

Future<TricountPreview> fetchCapabilityEchoFixture() async {
  final transport = _EchoSource();
  final client = TricountClient(httpClient: transport);
  try {
    return await client.fetch(shareLink);
  } finally {
    client.close();
    transport.close();
  }
}

final class _EchoSource extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final half = shareToken.length ~/ 2;
    final first = shareToken.substring(0, half);
    final last = shareToken.substring(half);
    final reply = request.method == 'POST'
        ? session()
        : envelope({
            ...registry(rows: [entry(title: 'Trip $sessionToken')]),
            'title': '$first$first\u200e$last$last',
            'memberships': [
              member(10, 'Alice $sessionToken'),
              member(11, 'Bob'),
            ],
          });
    return http.StreamedResponse(Stream.value(bytes(reply)), 200);
  }
}

Matcher failure(TricountFailure reason) => isA<TricountException>()
    .having((error) => error.failure, 'failure', reason)
    .having(
      (error) => error.toString(),
      'diagnostic',
      'TricountException(${reason.name})',
    );

Uint8List bytes(Object? value) => utf8.encode(jsonEncode(value));

typedef MapJson = Map<String, Object?>;

MapJson session({String token = sessionToken}) => {
  'Response': [
    {
      'Token': {'token': token},
    },
    {
      'UserPerson': {'id': 42},
    },
  ],
};

MapJson registry({
  List<Object?>? rows,
  List<Object?>? members,
  String currency = 'CAD',
}) => {
  'id': 1,
  'uuid': 'synthetic-registry',
  'title': 'Synthetic group',
  'currency': currency,
  'memberships': members ?? [member(10, 'Alice'), member(11, 'Bob')],
  'all_registry_entry': rows ?? [entry()],
};

MapJson envelope([MapJson? document]) => {
  'Response': [
    {'Registry': document ?? registry()},
  ],
};

MapJson ref(int id, {String? uuid}) => {
  'RegistryMembershipNonUser': {'id': id, 'uuid': uuid ?? 'm$id'},
};

MapJson member(int id, String name, {String status = 'ACTIVE'}) => {
  'RegistryMembershipNonUser': {
    'id': id,
    'uuid': 'm$id',
    'alias': {'display_name': name},
    'status': status,
  },
};

MapJson money(String amount, String currency) => {
  'currency': currency,
  'value': amount,
};

MapJson allocation(
  int id,
  String amount, {
  String currency = 'CAD',
  String type = 'AMOUNT',
  Object? ratio,
}) => {
  'amount': money(amount, currency),
  'amount_local': money(amount, currency),
  'membership': ref(id),
  'type': type,
  'share_ratio': ?ratio,
};

MapJson entry({
  int id = 20,
  String? uuid,
  String title = 'Synthetic dinner',
  String currency = 'CAD',
  String amount = '-10.00',
  String? localAmount,
  String? localCurrency,
  String status = 'ACTIVE',
  String transaction = 'NORMAL',
  String category = 'FOOD_AND_DRINK',
  String date = '2026-10-11',
  int payer = 10,
  String? payerUuid,
  List<Object?>? allocations,
}) => {
  'RegistryEntry': {
    'id': id,
    'uuid': uuid ?? 'e$id',
    'description': title,
    'status': status,
    'type': 'MANUAL',
    'type_transaction': transaction,
    'category': category,
    'date': date,
    'membership_owned': ref(payer, uuid: payerUuid),
    'amount': money(amount, currency),
    'amount_local': money(localAmount ?? amount, localCurrency ?? currency),
    'allocations': allocations ?? [allocation(11, amount, currency: currency)],
  },
};
