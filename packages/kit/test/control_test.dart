import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart';

import 'fixtures.dart';

void main() {
  testWidgets(
    'a control scales and vibrates on press, then guards async work',
    (tester) async {
      final haptics = <Object?>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          haptics.add(call.arguments);
        }
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      });
      final completion = Completer<void>();
      var calls = 0;
      await pumpKit(
        tester,
        Center(
          child: KitTextControl(
            'Enregistrer',
            onTap: () {
              calls++;
              return completion.future;
            },
          ),
        ),
      );
      final label = find.text('Enregistrer');
      final press = await tester.startGesture(tester.getCenter(label));
      await tester.pump(const Duration(milliseconds: 100));
      final transform = find.ancestor(
        of: label,
        matching: find.byType(Transform),
      );
      expect(
        tester.widget<Transform>(transform.first).transform.entry(0, 0),
        .98,
      );
      expect(haptics, ['HapticFeedbackType.lightImpact']);
      expect(calls, 0);
      await press.up();
      await tester.pump(const Duration(milliseconds: 101));
      expect(find.byType(KitActivity), findsOneWidget);
      await tester.tapAt(tester.getCenter(label, warnIfMissed: false));
      expect(calls, 1);
      completion.complete();
      await tester.pumpAndSettle();
      expect(find.byType(KitActivity), findsNothing);
      await tester.tap(label);
      expect(calls, 2);
    },
  );
}
