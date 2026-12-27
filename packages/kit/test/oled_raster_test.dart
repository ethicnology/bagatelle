import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart';

import 'fixtures.dart';

Future<void> auditRaster(
  WidgetTester tester,
  String name,
  double threshold, {
  Size viewport = const Size(390, 844),
  Rect? crop,
}) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(captureKey),
  );
  final counts = await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    try {
      expect(
        (image.width, image.height),
        (viewport.width.toInt(), viewport.height.toInt()),
      );
      final data = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      final pixels = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      var black = 0;
      var smear = 0;
      var smearBlocks = 0;
      bool inSmearRange(int i) =>
          pixels[i] >= 5 &&
          pixels[i] <= 42 &&
          pixels[i + 1] >= 5 &&
          pixels[i + 1] <= 42 &&
          pixels[i + 2] >= 5 &&
          pixels[i + 2] <= 42;

      final top = crop?.top.round() ?? 0;
      final bottom = crop?.bottom.round() ?? image.height;
      final left = crop?.left.round() ?? 0;
      final right = crop?.right.round() ?? image.width;
      for (var row = top; row < bottom; row++) {
        for (var col = left; col < right; col++) {
          final i = (row * image.width + col) * 4;
          final r = pixels[i];
          final g = pixels[i + 1];
          final b = pixels[i + 2];
          if (r == 0 && g == 0 && b == 0 && pixels[i + 3] == 255) black++;
          // Includes antialiasing on warm ink, where channels need not match.
          if (inSmearRange(i)) {
            smear++;
            if (col > right - 4 || row > bottom - 4) {
              continue;
            }
            // A filled block is not a one-pixel antialiased edge.
            var block = true;
            for (var y = 0; y < 4 && block; y++) {
              for (var x = 0; x < 4 && block; x++) {
                block = inSmearRange(i + (y * image.width + x) * 4);
              }
            }
            if (block) smearBlocks++;
          }
        }
      }
      final total = (right - left) * (bottom - top);
      return (black / total, smear / total, smearBlocks);
    } finally {
      image.dispose();
    }
  });
  final (black, smear, smearBlocks) = counts!;
  // Keep the exact audit output available to reviewers without keeping images.
  debugPrint(
    '$name: ${(black * 100).toStringAsFixed(4)}% black; '
    '${(smear * 100).toStringAsFixed(4)}% in smear interval; '
    '$smearBlocks 4×4 smear blocks',
  );
  expect(black, greaterThanOrEqualTo(threshold));
  expect(smear, lessThan(.02));
  expect(smearBlocks, 0);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader('packages/kit/GolosText')
          ..addFont(rootBundle.load('packages/kit/assets/fonts/GolosText.ttf')))
        .load();
  });

  for (final size in [const Size(360, 780), const Size(390, 844)]) {
    for (final tab in KitTab.values) {
      testWidgets('OLED raster: ${tab.name} at $size', (tester) async {
        await pumpKit(
          tester,
          AdaptiveScaffold(
            groupName: 'Lisbonne',
            expenses: sampleExpenses(),
            balances: sampleSoldes(),
            activeTab: tab,
            onTabChanged: (_) {},
            onAddExpense: () {},
            onOpenGroups: () {},
            onOpenMenu: () {},
          ),
          size: size,
        );
        await auditRaster(tester, '${tab.name} / $size', .91, viewport: size);
      });
    }

    testWidgets('OLED raster: expense entry at $size', (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      final height = (size.height * .92).roundToDouble();
      await pumpKit(
        tester,
        Align(
          alignment: Alignment.bottomCenter,
          child: SizedBox(height: height, child: sampleEntry(controller)),
        ),
        size: size,
      );
      await auditRaster(
        tester,
        'entry / $size',
        .76,
        viewport: size,
        crop: Rect.fromLTWH(0, size.height - height, size.width, height),
      );
    });
  }

  testWidgets('Outlined fields and a compact sats pill keep OLED black', (
    tester,
  ) async {
    final controllers = List.generate(2, (_) => TextEditingController());
    addTearDown(() {
      for (final controller in controllers) {
        controller.dispose();
      }
    });
    await pumpKit(
      tester,
      ColoredBox(
        color: const KitColors(KitBrightness.oled).field,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const KitPocketLabel(
                KitPocket.sats,
                style: TextStyle(fontSize: 14),
              ),
              KitTextInput(
                controller: controllers[0],
                label: 'Ton prénom',
                outlined: true,
              ),
              KitTextInput(
                controller: controllers[1],
                label: 'Ajouter un participant',
                outlined: true,
              ),
            ],
          ),
        ),
      ),
    );
    await auditRaster(tester, 'sats and outlined inputs', .90);
  });

  for (final count in [1, 2, 3, 4, 5, 6, 9]) {
    testWidgets('Sculpture: $count bars leave at least 50% pure field', (
      tester,
    ) async {
      const viewport = Size(320, 640);
      await pumpKit(
        tester,
        Center(
          child: KitTotemSculpture(
            balances: sampleBalances(count),
            onExplain: (_) {},
          ),
        ),
        size: viewport,
      );
      final position = tester.getTopLeft(find.byType(KitTotemSculpture));
      await auditRaster(
        tester,
        'stage / $count',
        .50,
        viewport: viewport,
        crop: position & const Size(320, KitTotemSculpture.stageHeight),
      );
    });
  }
}
