import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'data/database.dart';
import 'data/secrets.dart';
import 'data/settings.dart';
import 'services/photo_sweep.dart';
import 'state/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  // Rows written before per-account data (schema v2) belong to whoever was signed in when the app was upgraded.
  final db = await AppDatabase.open(legacyOwner: UserSettings.load(prefs).owner);
  final secrets = SecureSecretStore();
  var initialSecrets = const <String, String>{};
  try {
    initialSecrets = await secrets.readAll(UserSettings.secretKeys).timeout(const Duration(seconds: 3));
  } catch (_) {
    // Keystore unavailable or slow: start without the keys (the AI falls back to demo mode) rather than not at all.
  }
  // Fire and forget: reclaim space from photos of deleted entries.
  unawaited(sweepOrphanPhotos(FoodRepository(db)));
  runApp(ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(db),
      prefsProvider.overrideWithValue(prefs),
      secretStoreProvider.overrideWithValue(secrets),
      initialSecretsProvider.overrideWithValue(initialSecrets),
    ],
    child: const BitelyApp(),
  ));
}
