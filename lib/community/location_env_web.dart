import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'location_env.dart';

/// What this browser page allows before it asks for a position.
LocationEnv locationEnv() {
  final navigator = globalContext['navigator'] as JSObject?;
  final document = globalContext['document'] as JSObject?;
  // Permissions Policy (Chrome, Edge): whether this frame may ask at all.
  // Safari has no such check, so it stays unknown there.
  bool? allowed;
  try {
    final policy = (document?['permissionsPolicy'] ?? document?['featurePolicy']) as JSObject?;
    if (policy != null) allowed = (policy.callMethod<JSBoolean>('allowsFeature'.toJS, 'geolocation'.toJS)).toDart;
  } catch (_) {}
  bool embedded;
  try {
    embedded = !(globalContext['top']).strictEquals(globalContext['self']).toDart;
  } catch (_) {
    // A cross-origin parent can refuse even this look.
    embedded = true;
  }
  return LocationEnv(
    supported: navigator?.has('geolocation') ?? false,
    secure: (globalContext['isSecureContext'] as JSBoolean?)?.toDart ?? true,
    policyAllows: allowed,
    embedded: embedded,
    // The Claude artifact build answers the community API in the page.
    artifact: globalContext.has('signoCommunity'),
  );
}
