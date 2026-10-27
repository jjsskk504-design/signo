import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:sign_swipe/community/location_env.dart';
import 'package:sign_swipe/community/region_locator.dart';

/// Each way finding the region can end, told apart.
void main() {
  Position at(double lat, double lng) => Position(
        latitude: lat, longitude: lng, timestamp: DateTime(2026), accuracy: 500, altitude: 0,
        altitudeAccuracy: 0, heading: 0, headingAccuracy: 0, speed: 0, speedAccuracy: 0);

  late int asked;
  Geo geo({
    bool on = true,
    LocationPermission before = LocationPermission.denied,
    LocationPermission answer = LocationPermission.whileInUse,
    Future<Position> Function()? position,
  }) =>
      (
        serviceEnabled: () async => on,
        checkPermission: () async => before,
        requestPermission: () async {
          asked++;
          return answer;
        },
        position: position ?? () async => at(37.4563, 126.7052),
      );
  setUp(() => asked = 0);
  const web = LocationEnv();

  test('allowed: asked once, then the region of the position, with the position', () async {
    final (found, error) = await locateRegion(env: web, geo: geo());
    expect(error, isNull);
    expect(found!.region, '인천');
    expect((found.lat, found.lng), (37.4563, 126.7052));
    expect(asked, 1);
  });

  test('the person says no', () async {
    final (found, error) = await locateRegion(env: web, geo: geo(answer: LocationPermission.denied));
    expect((found, error), (null, LocateError.denied));
  });

  test('refused inside the Claude artifact: the frame, not the person', () async {
    const artifact = LocationEnv(embedded: true, artifact: true);
    expect((await locateRegion(env: artifact, geo: geo(answer: LocationPermission.denied))).$2, LocateError.blocked);
    expect((await locateRegion(env: artifact, geo: geo(position: () => throw const PermissionDeniedException('denied')))).$2,
        LocateError.blocked);
  });

  test("a frame whose policy forbids location isn't asked at all", () async {
    expect((await locateRegion(env: const LocationEnv(policyAllows: false, embedded: true), geo: geo())).$2, LocateError.blocked);
    expect(asked, 0);
  });

  test('no location API, or not https: said so before asking', () async {
    expect((await locateRegion(env: const LocationEnv(supported: false), geo: geo())).$2, LocateError.unsupported);
    expect((await locateRegion(env: const LocationEnv(secure: false), geo: geo())).$2, LocateError.insecure);
    expect(asked, 0);
  });

  test('services off, too slow, outside Korea, anything else', () async {
    expect((await locateRegion(env: web, geo: geo(on: false))).$2, LocateError.off);
    expect((await locateRegion(env: web, geo: geo(position: () => throw TimeoutException('slow')))).$2, LocateError.timeout);
    expect((await locateRegion(env: web, geo: geo(position: () async => at(35.68, 139.76)))).$2, LocateError.outside);
    expect((await locateRegion(env: web, geo: geo(position: () => throw StateError('x')))).$2, LocateError.failed);
  });
}
