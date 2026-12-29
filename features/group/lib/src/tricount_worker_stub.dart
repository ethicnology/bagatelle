import 'tricount_import.dart';

Future<TricountBatch> buildImportOnWorker(
  TricountCreationPlan plan,
  int minute,
  Uri base,
  List<Uri> relays,
  TricountImportCancellation cancellation,
) async => throw const TricountImportException(TricountImportFailure.failed);
