import 'package:shared_preferences/shared_preferences.dart';

/// Free users get ONE lifetime photo food scan (per install), shared by the camera and the gallery. After it has been
/// used, further photo scan attempts (camera or gallery) open the Pro paywall. Pro users are unlimited. The free scan
/// is silent: nothing in the UI mentions it.
bool photoScanAllowed({required bool isPro, required bool freeScanUsed}) => isPro || !freeScanUsed;

/// Persists whether the one free lifetime photo scan has been used.
class ScanGateStore {
  ScanGateStore(this._p);
  final SharedPreferences _p;
  static const key = 'free_scan_used';
  /// Key used when only camera scans counted; still honoured so an already-used free scan stays used.
  static const legacyKey = 'free_camera_scan_used';

  bool get freeScanUsed => _p.getBool(key) ?? _p.getBool(legacyKey) ?? false;
  Future<void> markFreeScanUsed() => _p.setBool(key, true);
}
