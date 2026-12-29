import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:primitives/primitives.dart';

import 'src/decimal.dart';
import 'src/failure.dart';
import 'src/rsa_pem.dart';
import 'src/strict_json.dart';
import 'src/worker_inline.dart' if (dart.library.io) 'src/worker_io.dart';

export 'src/failure.dart';

part 'src/client.dart';
part 'src/model.dart';
part 'src/registry.dart';

/// Set once to cancel the operations using this handle.
final class TricountCancellation {
  final _listeners = <void Function()>{};
  bool _cancelled = false;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    final listeners = _listeners.toList();
    _listeners.clear();
    for (final listener in listeners) {
      listener();
    }
  }
}

final class _Operation {
  _Operation(this.cancellation, Duration? timeout) {
    if (cancellation?._cancelled ?? false) {
      _cancel();
    } else {
      cancellation?._listeners.add(_cancel);
      if (timeout != null) {
        _timer = Timer(timeout, () => stop(TricountFailure.timeout));
      }
    }
  }

  final TricountCancellation? cancellation;
  final abort = Completer<void>();
  final _stopped = Completer<TricountFailure>();
  Timer? _timer;
  TricountFailure? _failure;

  void _cancel() => stop(TricountFailure.cancelled);

  void stop(TricountFailure failure) {
    if (_failure != null) return;
    _failure = failure;
    _stopped.complete(failure);
    if (!abort.isCompleted) abort.complete();
  }

  void check() {
    if (_failure case final failure?) throw TricountException(failure);
  }

  Future<T> run<T>(Future<T> Function() work) => Future.any([
    _stopped.future.then<T>((failure) => throw TricountException(failure)),
    Future<T>.sync(() {
      check();
      return work();
    }),
  ]);

  void dispose() {
    cancellation?._listeners.remove(_cancel);
    _timer?.cancel();
    if (!abort.isCompleted) abort.complete();
  }
}
