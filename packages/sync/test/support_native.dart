import 'package:drift/native.dart';
import 'package:ledger/ledger.dart';

Future<LedgerDatabase> openTestLedger() =>
    LedgerDatabase.open(NativeDatabase.memory());
