import 'package:intl/intl.dart';

import '../data/models.dart';

final _thousands = NumberFormat.decimalPattern('en_US');

String formatDuration(int ms, {bool seconds = true}) {
  final total = ms < 0 ? 0 : ms ~/ 1000;
  final h = total ~/ 3600, m = (total % 3600) ~/ 60, s = total % 60;
  String two(int x) => x.toString().padLeft(2, '0');
  return seconds ? '$h:${two(m)}:${two(s)}' : '${h}h ${two(m)}m';
}

String formatClock(int millis) => DateFormat('EEE HH:mm').format(DateTime.fromMillisecondsSinceEpoch(millis));
String formatDay(DateTime d, [String pattern = 'EEE d MMM']) => DateFormat(pattern).format(d);
String formatEpochDay(int day, [String pattern = 'EEE d MMM']) => formatDay(dateOfEpochDay(day), pattern);
String formatMl(int ml) => ml >= 1000 ? _thousands.format(ml) : '$ml';
String formatKg(double kg) => kg.toStringAsFixed(1);
String thousands(num n) => _thousands.format(n);

String friendlyDay(int day) {
  final today = todayEpochDay();
  if (day == today) return 'Today';
  if (day == today - 1) return 'Yesterday';
  return formatEpochDay(day, 'EEE, d MMM');
}

String greeting([DateTime? now]) {
  final h = (now ?? DateTime.now()).hour;
  if (h >= 5 && h <= 11) return 'Good morning';
  if (h >= 12 && h <= 17) return 'Good afternoon';
  return 'Good evening';
}
