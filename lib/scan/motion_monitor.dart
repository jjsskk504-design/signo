import 'dart:async';
import 'dart:math';

/// Shaking and tilt from the phone's sensors (FR-CAM-01, FR-CAM-06).
///
/// Streams are injected so tests can feed values; the scan screen passes
/// sensors_plus' gyroscope and accelerometer streams.
class MotionMonitor {
  MotionMonitor({DateTime Function()? clock}) : _now = clock ?? DateTime.now;

  final DateTime Function() _now;
  StreamSubscription<List<double>>? _gyroSub;
  StreamSubscription<List<double>>? _accSub;

  double _rate = 0; // deg/s, smoothed
  double _peak = 0;
  DateTime? _rateAt;
  double? _roll;
  DateTime? _rollAt;

  static const stale = Duration(milliseconds: 600);

  /// [gyro] emits [x, y, z] in rad/s; [accelerometer] emits [x, y, z] in m/s²
  /// including gravity.
  void start({required Stream<List<double>> gyro, required Stream<List<double>> accelerometer}) {
    stop();
    _gyroSub = gyro.listen(addRotation, onError: (_) {});
    _accSub = accelerometer.listen(addGravity, onError: (_) {});
  }

  void stop() {
    _gyroSub?.cancel();
    _accSub?.cancel();
    _gyroSub = _accSub = null;
  }

  void addRotation(List<double> v) {
    final degPerSec = sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]) * 180 / pi;
    _rate = _rate * .6 + degPerSec * .4;
    _peak = max(_peak, degPerSec);
    _rateAt = _now();
  }

  void addGravity(List<double> v) {
    final r = rollFromGravity(v[0], v[1], v[2]);
    _roll = r == null ? null : (_roll == null ? r : _roll! * .7 + r * .3);
    _rollAt = _now();
  }

  /// Smoothed rotation rate, or null when the gyroscope is not reporting.
  double? get rotationRate => _fresh(_rateAt) ? _rate : null;

  /// Smoothed roll in degrees, or null when unknown or the phone is flat.
  double? get roll => _fresh(_rollAt) ? _roll : null;

  /// Highest instantaneous rate since the last call (for the shutter check).
  double takePeak() {
    final p = _peak;
    _peak = 0;
    return p;
  }

  bool _fresh(DateTime? t) => t != null && _now().difference(t) < stale;

  /// Roll of a portrait-held phone from the gravity vector: 0 when upright.
  /// Works for either sign convention of the y axis. Returns null when the
  /// phone lies flat and roll is not meaningful.
  static double? rollFromGravity(double x, double y, double z) {
    if (z.abs() > 7) return null;
    var deg = atan2(x, y) * 180 / pi;
    deg = ((deg + 90) % 180 + 180) % 180 - 90;
    return deg;
  }
}
