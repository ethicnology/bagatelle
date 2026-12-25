import 'package:flutter/widgets.dart';
import 'package:kit/kit.dart';

import 'navigation.dart';
import 'src/route_native.dart'
    if (dart.library.js_interop) 'src/route_web.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  configurePlatformRoutes();
  runApp(const BagatelleApp(storageError: _storageError));
}

Widget _storageError(VoidCallback continueTemporarily) => KitTheme(
  brightness: KitBrightness.oled,
  child: Builder(
    builder: (context) {
      final theme = KitTheme.typeOf(context);
      return ColoredBox(
        color: theme.colors.field,
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Impossible d’ouvrir l’espace Bagatelle.',
                    style: theme.body,
                    textAlign: TextAlign.center,
                  ),
                  KitTextControl(
                    'Continuer en session temporaire',
                    primary: true,
                    onTap: continueTemporarily,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  ),
);
