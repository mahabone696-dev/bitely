import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/models.dart';

const csvHeader = 'date,meal,name,serving,calories,protein_g,carbs_g,fat_g,source';

/// Quotes a text cell. Cells that start with = + - @ (or a tab / carriage return) are prefixed with an apostrophe so
/// Excel / Sheets show them as text instead of running them as formulas (CSV injection). Food names can come from
/// untrusted places: Open Food Facts, imported recipe pages and AI replies.
String _q(String s) {
  final safe = RegExp(r'^[=+\-@\t\r]').hasMatch(s) ? "'$s" : s;
  return '"${safe.replaceAll('"', '""')}"';
}
String _iso(int day) {
  final d = dateOfEpochDay(day);
  String two(int x) => x.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)}';
}

/// Pro: the whole food log as CSV, oldest first.
String buildFoodCsv(List<FoodEntry> entries) {
  final rows = [...entries]..sort((a, b) => a.epochDay != b.epochDay ? a.epochDay.compareTo(b.epochDay) : a.createdAtMillis.compareTo(b.createdAtMillis));
  final b = StringBuffer('$csvHeader\n');
  for (final e in rows) {
    b.writeln([
      _iso(e.epochDay),
      e.mealType.label,
      _q(e.name),
      _q(e.servingDescription),
      e.calories,
      e.proteinG,
      e.carbsG,
      e.fatG,
      e.source.name.replaceAllMapped(RegExp('[A-Z]'), (m) => '_${m[0]}').toUpperCase(),
    ].join(','));
  }
  return b.toString();
}

/// Writes the CSV to the temp dir and opens the system share sheet. Returns the row count.
Future<int> exportAndShare(List<FoodEntry> entries) async {
  final dir = Directory(p.join((await getTemporaryDirectory()).path, 'exports'));
  await dir.create(recursive: true);
  final f = File(p.join(dir.path, 'kcalora-food-log-${_iso(todayEpochDay())}.csv'));
  await f.writeAsString(buildFoodCsv(entries));
  await SharePlus.instance.share(ShareParams(files: [XFile(f.path, mimeType: 'text/csv')], subject: 'KCALORA food log'));
  return entries.length;
}
