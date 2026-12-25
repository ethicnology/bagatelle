import 'package:flutter/widgets.dart';

import 'navigation.dart';
import 'src/route_native.dart'
    if (dart.library.js_interop) 'src/route_web.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  configurePlatformRoutes();
  runApp(const BagatelleApp());
}
