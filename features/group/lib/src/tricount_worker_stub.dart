import 'package:tricount/tricount.dart';

import 'tricount_import.dart';

Future<TricountBatch> buildImportOnWorker(
  TricountPreview preview,
  String memberId,
  int minute,
  Uri base,
  List<Uri> relays,
  TricountImportCancellation cancellation,
) async => throw const TricountImportException(TricountImportFailure.failed);
