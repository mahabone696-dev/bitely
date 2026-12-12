import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'settings.dart';

/// Per-person settings on a shared phone.
///
/// The live SharedPreferences keys always hold the CURRENT person's body profile, goals, companion and skill data.
/// When the session switches to someone else, [switchOwner] stashes those keys as one JSON blob under the old owner
/// and loads the new owner's blob (or clears them, so a new person starts with the goal wizard). Device-wide settings
/// (AI endpoints, Pro, the free-scan flag, onboarding) are not touched.
class ProfileVault {
  ProfileVault(this._p);
  final SharedPreferences _p;

  /// Person-specific keys: the profile part of UserSettings, the chosen companion and the companion skills state.
  static const keys = [...UserSettings.profileKeys, 'companion_v1', 'companion_skills_v1'];

  static String vaultKey(int owner) => 'profile_vault_$owner';

  bool hasProfile(int owner) => _p.containsKey(vaultKey(owner));

  Map<String, Object> snapshot() => {
        for (final k in keys)
          if (_p.get(k) case final Object v) k: v,
      };

  Future<void> stash(int owner) => _p.setString(vaultKey(owner), jsonEncode(snapshot()));

  /// Replaces the live keys with [owner]'s saved copy (or clears them when there is none).
  Future<void> load(int owner) async {
    Map<String, Object?> saved = const {};
    final raw = _p.getString(vaultKey(owner));
    if (raw != null) {
      try {
        saved = (jsonDecode(raw) as Map).cast<String, Object?>();
      } catch (_) {}
    }
    for (final k in keys) {
      final v = saved[k];
      switch (v) {
        case bool b:
          await _p.setBool(k, b);
        case int i:
          await _p.setInt(k, i);
        case double d:
          await _p.setDouble(k, d);
        case String s:
          await _p.setString(k, s);
        default:
          await _p.remove(k);
      }
    }
  }

  /// Stash [from]'s profile and bring in [to]'s. No-op when they are the same person.
  Future<void> switchOwner(int from, int to) async {
    if (from == to) return;
    if (from >= 0) await stash(from);
    await load(to);
  }

  Future<void> forget(int owner) => _p.remove(vaultKey(owner));
}
