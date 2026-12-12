import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../state/providers.dart';

/// Deletes a log entry and offers Undo, which puts it back with the same id and photo. The photo file itself is left
/// on disk so Undo can restore it; the start-up sweep (services/photo_sweep.dart) removes it later if it stays unused.
Future<void> deleteEntryWithUndo(BuildContext context, WidgetRef ref, FoodEntry e) async {
  final repo = ref.read(foodRepoProvider);
  final messenger = ScaffoldMessenger.maybeOf(context);
  await repo.delete(e);
  messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text('Removed ${e.name}', maxLines: 1, overflow: TextOverflow.ellipsis),
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 104),
      duration: const Duration(seconds: 5),
      action: SnackBarAction(label: 'Undo', onPressed: () => repo.restore(e)),
    ));
}

/// Copies yesterday's [meal] onto [day] and tells the user how many items came across.
Future<void> copyMealFromPreviousDay(BuildContext context, WidgetRef ref, int day, MealType meal) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final n = await ref.read(foodRepoProvider).copyMeal(day - 1, day, meal);
  messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(n == 0 ? 'Nothing logged for ${meal.label.toLowerCase()} the day before' : 'Copied $n item${n > 1 ? 's' : ''} to ${meal.label}'),
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 104),
    ));
}
