import 'dart:math';

import 'package:geolocator/geolocator.dart';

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

enum LocateError { off, denied, outside, failed }

/// Finds the user's region from one coarse position fix, after asking for
/// permission. Only the region name is used; the position is not kept or
/// sent anywhere.
Future<(String?, LocateError?)> locateRegion() async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) return (null, LocateError.off);
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return (null, LocateError.denied);
    final pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.low, timeLimit: Duration(seconds: 15)),
    );
    final region = nearestRegion(pos.latitude, pos.longitude);
    return region == null ? (null, LocateError.outside) : (region, null);
  } catch (_) {
    return (null, LocateError.failed);
  }
}
