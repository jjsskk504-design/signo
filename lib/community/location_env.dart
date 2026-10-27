export 'location_env_stub.dart' if (dart.library.js_interop) 'location_env_web.dart';

/// What the place the app runs in allows for finding the position, checked
/// before asking, so each refusal can be told apart.
class LocationEnv {
  const LocationEnv({
    this.supported = true,
    this.secure = true,
    this.policyAllows,
    this.embedded = false,
    this.artifact = false,
  });

  /// The browser has a location API (navigator.geolocation).
  final bool supported;

  /// HTTPS (or localhost): browsers give positions only to secure pages.
  final bool secure;

  /// Whether this frame's Permissions Policy lets it ask; null where the
  /// browser can't tell (Safari).
  final bool? policyAllows;

  /// Shown inside another page (an iframe).
  final bool embedded;

  /// The Claude artifact build, shown inside claude.ai, whose frame is given
  /// no location access.
  final bool artifact;
}
