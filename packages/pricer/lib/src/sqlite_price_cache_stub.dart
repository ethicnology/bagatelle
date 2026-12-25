import 'package:primitives/primitives.dart';

import 'price_cache.dart';

/// Browser builds use [InMemoryPriceCache] or an injected web cache.
NativePriceCache openNativePricerCache(String path, DatabaseKey32 key) =>
    throw UnsupportedError('Native encrypted pricer.sqlite is unavailable');
