import 'dart:async';
import 'dart:math';

import 'package:geolocator/geolocator.dart';

import 'location_env.dart';

/// Regions to tag posts with, matching the server's list.
const regions = ['서울', '부산', '대구', '인천', '광주', '대전', '울산', '세종', '경기', '강원', '충북', '충남', '전북', '전남', '경북', '경남', '제주'];

/// Rough centre of each region, to pick the nearest one on the phone.
const _centres = <String, (double, double)>{
  '서울': (37.566, 126.978),
  '부산': (35.180, 129.075),
  '대구': (35.871, 128.601),
  '인천': (37.456, 126.705),
  '광주': (35.160, 126.851),
  '대전': (36.350, 127.385),
  '울산': (35.539, 129.311),
  '세종': (36.480, 127.289),
  '경기': (37.275, 127.009),
  '강원': (37.885, 127.730),
  '충북': (36.635, 127.491),
  '충남': (36.659, 126.673),
  '전북': (35.820, 127.109),
  '전남': (34.816, 126.463),
  '경북': (36.576, 128.506),
  '경남': (35.238, 128.692),
  '제주': (33.499, 126.531),
};

/// The region nearest to a position (within about 150 km of a region
/// centre, else null: outside Korea).
String? nearestRegion(double lat, double lng) {
  String? best;
  var bestKm = double.infinity;
  for (final e in _centres.entries) {
    final km = _distanceKm(lat, lng, e.value.$1, e.value.$2);
    if (km < bestKm) {
      bestKm = km;
      best = e.key;
    }
  }
  return bestKm <= 150 ? best : null;
}

double _distanceKm(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371.0;
  double rad(double d) => d * pi / 180;
  final dLat = rad(lat2 - lat1), dLng = rad(lng2 - lng1);
  final a = sin(dLat / 2) * sin(dLat / 2) + cos(rad(lat1)) * cos(rad(lat2)) * sin(dLng / 2) * sin(dLng / 2);
  return 2 * r * asin(sqrt(a));
}

/// Why no region was found, each told apart for the message shown.
enum LocateError {
  /// The phone's location services are off.
  off,

  /// The person said no (or said no before).
  denied,

  /// The page can't ask at all: the frame it is shown in (a Claude
  /// artifact) is given no location access. No code in the page changes that.
  blocked,

  /// The browser has no location API.
  unsupported,

  /// Not HTTPS: browsers give positions only to secure pages.
  insecure,

  /// No position in time.
  timeout,

  /// A position, but not in Korea.
  outside,

  /// Any other failure.
  failed,
}

/// The ways to find the position, as the geolocator plugin gives them;
/// replaced in tests.
typedef Geo = ({
  Future<bool> Function() serviceEnabled,
  Future<LocationPermission> Function() checkPermission,
  Future<LocationPermission> Function() requestPermission,
  Future<Position> Function() position,
});

final Geo _geolocator = (
  serviceEnabled: Geolocator.isLocationServiceEnabled,
  checkPermission: Geolocator.checkPermission,
  requestPermission: Geolocator.requestPermission,
  position: () => Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.low, timeLimit: Duration(seconds: 15)),
      ),
);

/// Finds the user's region from one coarse position fix, after asking for
/// permission. The region comes from the position on the phone; the
/// position is returned too, for naming the district, and is not kept.
Future<(({String region, double lat, double lng})?, LocateError?)> locateRegion({LocationEnv? env, Geo? geo}) async {
  final e = env ?? locationEnv();
  final g = geo ?? _geolocator;
  if (!e.supported) return (null, LocateError.unsupported);
  if (!e.secure) return (null, LocateError.insecure);
  if (e.policyAllows == false) return (null, LocateError.blocked);
  // A refusal inside the artifact is the frame's, not the person's: the
  // Claude artifact runtime has no location permission to give.
  final refused = e.artifact && e.embedded ? LocateError.blocked : LocateError.denied;
  try {
    if (!await g.serviceEnabled()) return (null, LocateError.off);
    var perm = await g.checkPermission();
    if (perm == LocationPermission.denied) perm = await g.requestPermission();
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return (null, refused);
    final pos = await g.position();
    final region = nearestRegion(pos.latitude, pos.longitude);
    return region == null ? (null, LocateError.outside) : ((region: region, lat: pos.latitude, lng: pos.longitude), null);
  } on PermissionDeniedException {
    return (null, refused);
  } on LocationServiceDisabledException {
    return (null, LocateError.off);
  } on TimeoutException {
    return (null, LocateError.timeout);
  } catch (_) {
    return (null, LocateError.failed);
  }
}
