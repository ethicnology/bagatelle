import 'dart:convert';

import 'package:bagatelle/bootstrap.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group/group.dart';
import 'package:kit/kit.dart';
import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';
import 'package:secrets/secrets.dart';
import 'package:sync/sync.dart';

const _legacy = [
  'wss://relay.damus.io',
  'wss://nos.lol',
  'wss://relay.primal.net',
];

void main() {
  test('in-memory and demo bootstrap do not use public defaults', () async {
    for (final demo in [false, true]) {
      final app = await AppDependencies.open(inMemory: !demo, demo: demo);
      try {
        expect(app.workspace.defaultRelays, isEmpty);
      } finally {
        await app.dispose();
      }
    }
  });

  testWidgets('five stored defaults round-trip in a large targeted invite QR', (
    tester,
  ) async {
    final links = (await tester.runAsync(_targetedInvites))!;
    expect(links.$2.toString().length, greaterThan(links.$1.toString().length));
    // Log only the lengths; neither fixture capability should be printed.
    // ignore: avoid_print
    print(
      'Targeted invite length: ${links.$1.toString().length} (3) → '
      '${links.$2.toString().length} (5) characters',
    );
    for (final link in [links.$1, links.$2]) {
      await _renderInvite(tester, link);
      final qr = find.byType(KitQrCode);
      expect(qr, findsOneWidget);
      expect(
        find.descendant(of: qr, matching: find.byType(CustomPaint)),
        findsOneWidget,
      );
    }
  });

  testWidgets('oversized targeted invites still offer copying', (tester) async {
    final links = (await tester.runAsync(
      () => _targetedInvites(oversized: true),
    ))!;
    for (final link in [links.$1, links.$2]) {
      var copied = false;
      await _renderInvite(tester, link, onCopy: (uri) => copied = uri == link);
      final qr = find.byType(KitQrCode);
      expect(qr, findsOneWidget);
      expect(
        find.descendant(of: qr, matching: find.byType(CustomPaint)),
        findsNothing,
      );
      expect(find.text('QR unavailable · copy the link'), findsOneWidget);
      await tester.tap(find.text('Copy link'));
      expect(copied, isTrue);
    }
  });

  testWidgets('oversized QR captions contrast against their actual surface', (
    tester,
  ) async {
    final link = Uri.parse('bagatelle://invite#${'a' * 3000}');
    for (final brightness in KitBrightness.values) {
      for (final compact in [true, false]) {
        await _renderInvite(
          tester,
          link,
          brightness: brightness,
          compact: compact,
        );
        final caption = tester.widget<Text>(
          find.text('QR unavailable · copy the link'),
        );
        final surface = compact
            ? KitColors(brightness).field
            : const Color(0xFFEFECE4);
        final a = caption.style!.color!.computeLuminance();
        final b = surface.computeLuminance();
        final contrast = a > b ? (a + .05) / (b + .05) : (b + .05) / (a + .05);
        expect(
          contrast,
          greaterThanOrEqualTo(4.5),
          reason: '$brightness, compact=$compact',
        );
      }
    }
  });
}

Future<void> _renderInvite(
  WidgetTester tester,
  Uri link, {
  ValueChanged<Uri>? onCopy,
  KitBrightness brightness = KitBrightness.paper,
  bool compact = false,
}) => tester.pumpWidget(
  WidgetsApp(
    color: const Color(0xFFFFFFFF),
    pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
      settings: settings,
      pageBuilder: (context, _, _) => builder(context),
    ),
    home: KitTheme(
      brightness: brightness,
      strings: const KitStrings.en(),
      child: Center(
        child: KitInvitePass(
          group: 'Large charter',
          invite: KitGroupInvite(link),
          compact: compact,
          onCopyLink: onCopy ?? (_) {},
          summary: '',
        ),
      ),
    ),
  ),
);

Future<(Uri, Uri)> _targetedInvites({bool oversized = false}) async {
  final ledger = MemoryLedgerStore();
  final secrets = InMemorySecretsStore();
  final sync = SyncStore.memory();
  final relays = defaultGroupRelayUrls.map(Uri.parse).toList();
  expect(relays.toSet(), hasLength(5));
  final title = 'Synthetic group ${'T' * 28}';
  final members = [
    for (var i = 0; i < (oversized ? 32 : 2); i++)
      (name: 'Member $i ${'n' * (oversized ? 9 : 190)}', weight: 1),
  ];
  final charterBytes = utf8
      .encode(jsonEncode([title, for (final member in members) member.name]))
      .length;
  expect(charterBytes, greaterThanOrEqualTo(oversized ? 730 : 440));
  final target = MemberId('m1');
  GroupWorkspace open() => GroupWorkspace(
    ledger: ledger,
    secrets: secrets,
    keys: BagatelleKeyManager(secrets),
    syncStore: sync,
    historicalQuote: (_, _) async => null,
    spotQuote: (_) async => null,
    inviteBase: Uri.parse('bagatelle://invite'),
    defaultRelays: relays,
    syncDebounce: const Duration(hours: 1),
  );
  GroupWorkspace? workspace;
  try {
    final first = workspace = open();
    final group = await first.create(
      title: title,
      members: members,
      currency: Currency.eur,
      policy: AccountingPolicy.twoPocketFiatPreserved,
      reserveSlots: true,
    );
    expect(await first.relays(group), relays);
    final stored = (await secrets.read(
      'workspace.v1/${group.toHex()}/relays',
    ))!;
    expect(jsonDecode(utf8.decode(stored)), defaultGroupRelayUrls);
    final expanded = await first.inviteLink(group, targetMemberId: target);
    final invite = InviteFragmentCodec.decode(expanded.fragment);
    try {
      expect(invite.relays, relays);
      expect(invite.targetMemberId, target);
      expect(invite.groupId, group);
      expect(invite.groupTitle, title);
      expect(
        invite.members.map((member) => member.localDisplayName),
        members.map((member) => member.name),
      );
      expect(
        InviteFragmentCodec.encode(invite) == '#${expanded.fragment}',
        isTrue,
        reason: 'Round-tripping must preserve the full targeted invitation',
      );
    } finally {
      final claim = invite.takeSlotClaimSecret32()!;
      claim.fillRange(0, claim.length, 0);
    }
    await first.configureRelays(group, _legacy.map(Uri.parse).toList());
    await first.dispose();
    final reopened = workspace = open();
    expect(await reopened.relays(group), _legacy.map(Uri.parse));
    final legacy = await reopened.inviteLink(group, targetMemberId: target);
    return (legacy, expanded);
  } finally {
    await workspace?.dispose();
    await sync.close();
    await ledger.close();
    secrets.close();
  }
}
