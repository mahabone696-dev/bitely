/// Pure helpers for the Add food / Edit entry form: portion scaling and sanity limits. Unit-tested.
library;

/// Per-entry sanity limits. Anything above these is almost certainly a typo (an extra zero) or a model hallucination.
class EntryLimits {
  static const maxCalories = 10000;
  static const maxMacroG = 1000.0;
}

/// Nutrition values for one food entry.
class Nutrition {
  final int kcal;
  final double proteinG, carbsG, fatG;
  const Nutrition(this.kcal, this.proteinG, this.carbsG, this.fatG);

  /// Scales every value by [factor] (macros rounded to 0.1 g, kcal to a whole number).
  Nutrition scaled(double factor) {
    double r1(double x) => (x * factor * 10).round() / 10.0;
    return Nutrition((kcal * factor).round(), r1(proteinG), r1(carbsG), r1(fatG));
  }

  @override
  bool operator ==(Object other) =>
      other is Nutrition && other.kcal == kcal && other.proteinG == proteinG && other.carbsG == carbsG && other.fatG == fatG;
  @override
  int get hashCode => Object.hash(kcal, proteinG, carbsG, fatG);
  @override
  String toString() => 'Nutrition($kcal kcal, P $proteinG, C $carbsG, F $fatG)';
}

/// Portion presets offered under the draft form.
const portionPresets = [0.5, 1.0, 1.5, 2.0];

/// "×1.5" style label.
String portionLabel(double f) => '×${f == f.roundToDouble() ? f.toInt() : f}';

/// Serving text after scaling. Plain gram/ml/oz amounts are rewritten ("100 g" × 1.5 → "150 g"); anything else gets a
/// "× 1.5" suffix ("2 slices" → "2 slices × 1.5"), replacing a previous suffix rather than stacking them.
String scaledServing(String base, double factor) {
  final b = base.replaceAll(RegExp(r'\s*×\s*\d+(?:\.\d+)?$'), '').trim();
  if (factor == 1.0) return b;
  final m = RegExp(r'^(\d+(?:[.,]\d+)?)\s*(g|ml|oz)$', caseSensitive: false).firstMatch(b);
  if (m != null) {
    final v = double.parse(m.group(1)!.replaceAll(',', '.')) * factor;
    final s = v == v.roundToDouble() ? '${v.toInt()}' : v.toStringAsFixed(1);
    return '$s ${m.group(2)}';
  }
  final f = factor == factor.roundToDouble() ? '${factor.toInt()}' : '$factor';
  return b.isEmpty ? '× $f' : '$b × $f';
}

/// Validates a draft entry. Returns a user-facing problem, or null when it can be saved.
String? entryProblem({required String name, required String kcalText, required List<String> macroTexts}) {
  if (name.trim().isEmpty) return 'Add a name';
  final kcal = int.tryParse(kcalText.trim());
  if (kcal == null || kcal < 0) return 'Add the calories';
  if (kcal > EntryLimits.maxCalories) return 'That is over ${EntryLimits.maxCalories} kcal for one entry. Check for an extra zero.';
  for (final t in macroTexts) {
    if (t.trim().isEmpty) continue;
    final v = double.tryParse(t.trim().replaceAll(',', '.'));
    if (v == null || v.isNaN || v < 0) return 'Macros must be numbers like 12 or 12.5';
    if (v > EntryLimits.maxMacroG) return 'A macro over ${EntryLimits.maxMacroG.toInt()} g looks like a typo';
  }
  return null;
}
