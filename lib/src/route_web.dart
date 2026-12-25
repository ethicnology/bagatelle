import 'package:flutter_web_plugins/url_strategy.dart';

void configurePlatformRoutes() {
  // Keep ordinary path links while allowing explicit hash deep links.
  // The pre-Flutter capability scrubber has already run.
  if (!Uri.base.fragment.startsWith('/')) usePathUrlStrategy();
}
