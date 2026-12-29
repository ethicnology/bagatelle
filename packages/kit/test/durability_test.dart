import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart';
import 'package:primitives/primitives.dart';

import 'fixtures.dart';

void main() {
  const labels = {
    'fr': (
      'Session temporaire',
      'Enregistré sur cet appareil',
      'Accepté par les relais',
      'Sauvegarde exportée',
    ),
    'en': (
      'Temporary session',
      'Saved on this device',
      'Accepted by relays',
      'Backup exported',
    ),
    'es': (
      'Sesión temporal',
      'Guardado en este dispositivo',
      'Aceptado por los relés',
      'Copia exportada',
    ),
    'ru': (
      'Временная сессия',
      'Сохранено на устройстве',
      'Принято реле',
      'Резервная копия экспортирована',
    ),
    'uk': (
      'Тимчасова сесія',
      'Збережено на пристрої',
      'Прийнято реле',
      'Резервну копію експортовано',
    ),
    'hy': (
      'Ժամանակավոր սեսիա',
      'Պահված է սարքում',
      'Ընդունվել է ռելեների կողմից',
      'Պահուստային պատճենը արտահանված է',
    ),
  };
  for (final MapEntry(key: locale, value: expected) in labels.entries) {
    testWidgets('Storage labels match the durability evidence in $locale', (
      tester,
    ) async {
      await pumpKit(
        tester,
        KitTheme(
          strings: KitStrings.forLocale(Locale(locale)),
          child: Builder(
            builder: (context) {
              String label(DurabilityState state) =>
                  KitDurabilityPill.describe(context, state).label;
              expect((
                label(DurabilityState.temporaryBrowserSession),
                label(DurabilityState.savedLocally),
                label(DurabilityState.relayed),
                label(DurabilityState.backupExported),
              ), expected);
              expect(label(DurabilityState.syncedWithPeers), expected.$3);
              expect(
                KitDurabilityPill.describe(
                  context,
                  DurabilityState.temporaryBrowserSession,
                ).hint,
                isNotEmpty,
              );
              return const SizedBox.shrink();
            },
          ),
        ),
      );
    });
  }
}
