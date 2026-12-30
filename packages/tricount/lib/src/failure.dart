enum TricountFailure {
  invalidLink,
  offline,
  timeout,
  refused,
  appVersionRefused,
  notFound,
  tooLarge,
  unreadableFormat,
  unsupportedCurrency,
  redirectRefused,
  cancelled,
}

/// Contains only a safe failure category, never underlying exception details.
final class TricountException implements Exception {
  const TricountException(this.failure);

  final TricountFailure failure;

  @override
  String toString() => 'TricountException(${failure.name})';
}
