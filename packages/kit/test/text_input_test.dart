import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart';

import 'fixtures.dart';

void main() {
  testWidgets('Android input focuses, keeps its hint and offers paste', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final controller = TextEditingController();
    final focus = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focus.dispose);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => switch (call.method) {
        'Clipboard.getData' => <String, dynamic>{'text': 'pasted text'},
        'Clipboard.hasStrings' => <String, dynamic>{'value': true},
        _ => null,
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await pumpKit(
      tester,
      Center(
        child: KitTextInput(
          controller: controller,
          focusNode: focus,
          label: 'Proof',
        ),
      ),
    );
    await tester.tap(find.byType(EditableText));
    await tester.pumpAndSettle();
    expect(focus.hasFocus, isTrue);
    expect(find.text('Proof'), findsOneWidget);
    await tester.longPressAt(
      tester.getTopLeft(find.byType(EditableText)) + const Offset(20, 8),
    );
    await tester.pumpAndSettle();
    expect(find.text('Paste'), findsOneWidget);
    await tester.tap(find.text('Paste'));
    await tester.pumpAndSettle();
    expect(controller.text, 'pasted text');
    await tester.enterText(find.byType(EditableText), 'manual entry');
    expect(controller.text, 'manual entry');
    await tester.longPressAt(
      tester.getTopLeft(find.byType(EditableText)) + const Offset(20, 8),
    );
    await tester.pumpAndSettle();
    expect(find.text('Copy'), findsOneWidget);
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).selectionControls,
      isNotNull,
    );
    expect(tester.takeException(), isNull);
  });
}
