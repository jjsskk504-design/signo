/// What can go wrong outside the domain, in words the app can act on.
/// Adapters turn SDK errors into one of these; screens choose their message
/// from the kind alone, never from an SDK's error text.
sealed class Failure {
  const Failure();

  /// No network, or the service could not be reached.
  const factory Failure.offline() = Offline;

  /// A usage limit was reached (e.g. 100 translations a day).
  const factory Failure.quota() = Quota;

  /// This device or platform cannot do [feature] (e.g. "torch").
  const factory Failure.unsupported(String feature) = Unsupported;

  /// [what] does not exist (e.g. "card:food-bibimbap").
  const factory Failure.notFound(String what) = NotFound;

  /// Anything else; [cause] is kept for logs only.
  factory Failure.unexpected(Object cause) = Unexpected;
}

final class Offline extends Failure {
  const Offline();

  @override
  bool operator ==(Object other) => other is Offline;

  @override
  int get hashCode => (Offline).hashCode;
}

final class Quota extends Failure {
  const Quota();

  @override
  bool operator ==(Object other) => other is Quota;

  @override
  int get hashCode => (Quota).hashCode;
}

final class Unsupported extends Failure {
  const Unsupported(this.feature);

  final String feature;

  @override
  bool operator ==(Object other) => other is Unsupported && other.feature == feature;

  @override
  int get hashCode => Object.hash(Unsupported, feature);
}

final class NotFound extends Failure {
  const NotFound(this.what);

  final String what;

  @override
  bool operator ==(Object other) => other is NotFound && other.what == what;

  @override
  int get hashCode => Object.hash(NotFound, what);
}

final class Unexpected extends Failure {
  Unexpected(this.cause);

  final Object cause;

  @override
  String toString() => 'Unexpected($cause)';
}
