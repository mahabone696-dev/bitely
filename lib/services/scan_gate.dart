import 'package:shared_preferences/shared_preferences.dart';

/// Free users get one lifetime camera food scan (per install). After it has been used, further scan attempts open
/// the Pro paywall. Pro users are unlimited. The free scan is silent: nothing in the UI mentions it.
bool cameraScanAllowed({required bool isPro, required bool freeScanUsed}) => isPro || !freeScanUsed;

/// Persists whether the one free lifetime scan has been used.
class ScanGateStore {
  ScanGateStore(this._p);
  final SharedPreferences _p;
  static const key = 'free_camera_scan_used';

  bool get freeScanUsed => _p.getBool(key) ?? false;
  Future<void> markFreeScanUsed() => _p.setBool(key, true);
}
