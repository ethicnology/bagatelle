import 'package:group/crypto_worker.dart';

// The dedicated worker handles all signing requests for the lifetime of its port.
void main() => startCryptoWorker();
