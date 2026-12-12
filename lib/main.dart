import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'data/database.dart';
import 'services/photo_sweep.dart';
import 'state/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final db = await AppDatabase.open();
  final prefs = await SharedPreferences.getInstance();
  // Fire and forget: reclaim space from photos of deleted entries.
  unawaited(sweepOrphanPhotos(FoodRepository(db)));
  runApp(ProviderScope(
    overrides: [databaseProvider.overrideWithValue(db), prefsProvider.overrideWithValue(prefs)],
    child: const BitelyApp(),
  ));
}
