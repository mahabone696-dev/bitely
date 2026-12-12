import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../data/database.dart';

/// Deletes meal thumbnails that no log entry points at any more (the entry was deleted, or the app was closed between
/// taking a photo and saving). Files younger than [minAge] are kept so an in-progress "Add food" or an Undo is never
/// raced. Runs once at start-up, off the critical path; failures are ignored.
Future<int> sweepOrphanPhotos(FoodRepository repo, {Directory? dir, Duration minAge = const Duration(hours: 1), DateTime? now}) async {
  try {
    final d = dir ?? Directory(p.join((await getApplicationDocumentsDirectory()).path, 'photos'));
    if (!await d.exists()) return 0;
    final keep = await repo.photoPaths();
    final cutoff = (now ?? DateTime.now()).subtract(minAge);
    var removed = 0;
    await for (final f in d.list()) {
      if (f is! File || keep.contains(f.path)) continue;
      if ((await f.lastModified()).isAfter(cutoff)) continue;
      await f.delete();
      removed++;
    }
    return removed;
  } catch (_) {
    return 0;
  }
}
