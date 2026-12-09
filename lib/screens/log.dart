import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../services/barcode.dart';
import '../services/food_ai.dart';
import '../state/providers.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';
import '../services/companion.dart';
import '../widgets/companion.dart';

enum LogMode { photo, manual, barcode }

class LogScreen extends ConsumerStatefulWidget {
  const LogScreen({super.key, required this.day, this.meal, this.picker});
  final int day;
  final MealType? meal;
  /// Injected in tests; defaults to the platform camera/gallery.
  final Future<Uint8List?> Function(ImageSource source)? picker;
  @override
  ConsumerState<LogScreen> createState() => _LogState();
}

class _LogState extends ConsumerState<LogScreen> {
  LogMode mode = LogMode.photo;
  late MealType meal = widget.meal ?? MealType.forHour(DateTime.now().hour);
  final name = TextEditingController(),
      serving = TextEditingController(text: '1 serving'),
      calories = TextEditingController(),
      protein = TextEditingController(),
      carbs = TextEditingController(),
      fat = TextEditingController(),
      barcode = TextEditingController();
  PreparedImage? photo;
  FoodEstimate? estimate;
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    for (final c in [name, calories, barcode]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in [name, serving, calories, protein, carbs, fat, barcode]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get valid => name.text.trim().isNotEmpty && (int.tryParse(calories.text) ?? -1) >= 0;

  void _fill({required String n, required String s, required int kcal, required double pr, required double cb, required double ft}) {
    name.text = n;
    serving.text = s;
    calories.text = '$kcal';
    protein.text = fmtNum(pr);
    carbs.text = fmtNum(cb);
    fat.text = fmtNum(ft);
  }

  Future<Uint8List?> _pick(ImageSource src) async {
    if (widget.picker != null) return widget.picker!(src);
    final x = await ImagePicker().pickImage(source: src, maxWidth: 2048, maxHeight: 2048, imageQuality: 92);
    return x?.readAsBytes();
  }

  Future<void> analyze(ImageSource src) async {
    setState(() => error = null);
    Uint8List? bytes;
    try {
      bytes = await _pick(src);
    } catch (e) {
      setState(() => error = 'Could not open the ${src == ImageSource.camera ? 'camera' : 'gallery'}: $e');
      return;
    }
    if (bytes == null) return;
    setState(() {
      busy = true;
      estimate = null;
    });
    try {
      final prepared = await ImagePrep.prepare(bytes);
      setState(() => photo = prepared);
      final r = await ref.read(estimatorProvider).estimate(prepared.jpeg, prepared.fingerprint);
      if (!mounted) return;
      setState(() => estimate = r);
      _fill(n: r.dishName, s: r.portion.trim().isEmpty ? '1 serving' : r.portion, kcal: r.calories, pr: r.proteinG, cb: r.carbsG, ft: r.fatG);
    } catch (e) {
      if (mounted) setState(() => error = _msg(e, "Couldn't analyse that photo"));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String _msg(Object e, String fallback) {
    final s = e is StateError ? e.message : e is FormatException ? e.message : e.toString();
    return s.isEmpty ? fallback : s;
  }

  Future<void> lookup() async {
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final r = await ref.read(barcodeProvider).lookup(barcode.text);
      _fill(n: r.name, s: r.serving, kcal: r.calories, pr: r.proteinG, cb: r.carbsG, ft: r.fatG);
      barcode.text = r.barcode;
    } on BarcodeException catch (e) {
      setState(() => error = e.message);
    } catch (e) {
      setState(() => error = 'Lookup failed — check your connection ($e)');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void prefill(FoodEntry e) {
    _fill(n: e.name, s: e.servingDescription, kcal: e.calories, pr: e.proteinG, cb: e.carbsG, ft: e.fatG);
    setState(() => mode = LogMode.manual);
  }

  Future<String?> _saveThumb() async {
    final ph = photo;
    if (ph == null) return null;
    try {
      final dir = Directory(p.join((await getApplicationDocumentsDirectory()).path, 'photos'));
      await dir.create(recursive: true);
      final f = File(p.join(dir.path, 'meal_${DateTime.now().millisecondsSinceEpoch}.jpg'));
      await f.writeAsBytes(ph.thumbnail);
      return f.path;
    } catch (_) {
      return null;
    }
  }

  Future<void> save() async {
    if (!valid) {
      setState(() => error = 'Add a name and calories');
      return;
    }
    setState(() => busy = true);
    final source = switch (mode) {
      LogMode.photo => estimate == null ? EntrySource.manual : (estimate!.isMock ? EntrySource.photoMock : EntrySource.photoAi),
      LogMode.barcode => EntrySource.barcode,
      LogMode.manual => EntrySource.manual,
    };
    final thumb = mode == LogMode.photo ? await _saveThumb() : null;
    double d(TextEditingController c) => double.tryParse(c.text.replaceAll(',', '.')) ?? 0;
    await ref.read(foodRepoProvider).add(FoodEntry(
          name: name.text.trim(),
          servingDescription: serving.text.trim(),
          calories: int.parse(calories.text),
          proteinG: d(protein),
          carbsG: d(carbs),
          fatG: d(fat),
          mealType: meal,
          epochDay: widget.day,
          createdAtMillis: DateTime.now().millisecondsSinceEpoch,
          source: source,
          barcode: barcode.text.trim().isEmpty ? null : barcode.text.trim(),
          photoPath: thumb,
        ));
    if (!mounted) return;
    showCompanionSnack(context, ref, 'Saved to ${meal.label}', loggedLine(meal.label, ref.read(companionProvider)?.species ?? CompanionSpecies.sprig));
    context.canPop() ? context.pop() : context.go('/today');
  }

  @override
  Widget build(BuildContext context) {
    final kcal = int.tryParse(calories.text);
    return Scaffold(
      body: PageList(gap: 16, padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
        ScreenHeader(
          eyebrow: 'Adding to ${friendlyDay(widget.day)}',
          title: 'Log food',
          onBack: () => context.canPop() ? context.pop() : context.go('/today'),
        ),
        PillSegmented(
          options: const ['Photo', 'Manual', 'Barcode'],
          selected: mode.index,
          onSelect: (i) => setState(() {
            mode = LogMode.values[i];
            error = null;
          }),
        ),
        switch (mode) {
          LogMode.photo => _photoSection(),
          LogMode.manual => _recent(),
          LogMode.barcode => _barcodeSection(),
        },
        if (error != null)
          InfoBanner(
              title: 'Something went wrong',
              text: error!,
              container: context.cs.errorContainer,
              content: context.cs.onErrorContainer,
              accent: context.cs.error),
        _draftForm(),
        GradientButton('Save to ${meal.label}${kcal != null ? ' · $kcal kcal' : ''}', onPressed: valid && !busy ? save : null),
      ]),
    );
  }

  Widget _photoSection() {
    final ai = ref.watch(settingsProvider).aiConfigured;
    final ph = photo;
    final est = estimate;
    final radius = BorderRadius.circular(28);
    final zone = Material(
      color: context.cs.primaryContainer.withValues(alpha: 0.35),
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: busy ? null : () => analyze(ImageSource.camera),
        child: SizedBox(
          height: 232,
          width: double.infinity,
          child: Stack(fit: StackFit.expand, children: [
            if (ph != null) ...[
              Image.memory(ph.jpeg, fit: BoxFit.cover, semanticLabel: 'Meal photo'),
              if (busy) Container(color: Colors.black.withValues(alpha: 0.35)),
            ] else
              Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: const BoxDecoration(gradient: Brushes.accent, shape: BoxShape.circle),
                  child: const Icon(Icons.photo_camera_rounded, size: 32, color: Colors.white),
                ),
                const SizedBox(height: 16),
                Text('Snap your plate', style: context.tt.titleLarge),
                const SizedBox(height: 4),
                Text("We'll estimate calories and macros in seconds",
                    style: context.tt.bodyMedium?.copyWith(color: context.cs.onSurfaceVariant)),
              ]),
            if (busy)
              const Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  CircularProgressIndicator(color: Colors.white, strokeWidth: 3),
                  SizedBox(height: 8),
                  Text('Analysing…', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                ]),
              ),
          ]),
        ),
      ),
    );
    return Column(children: [
      ph == null ? DashedBorder(color: context.cs.primary.withValues(alpha: 0.45), radius: 28, child: zone) : zone,
      const SizedBox(height: 12),
      Row(children: [
        Expanded(
            child: GradientButton(ph == null ? 'Take photo' : 'Retake',
                icon: Icons.photo_camera_rounded, onPressed: busy ? null : () => analyze(ImageSource.camera))),
        const SizedBox(width: 12),
        Expanded(
            child: SecondaryButton('Gallery', icon: Icons.image_rounded, onPressed: busy ? null : () => analyze(ImageSource.gallery))),
      ]),
      if (!ai) ...[
        const SizedBox(height: 12),
        const InfoBanner(
          title: 'Demo mode',
          text: 'No AI key is set, so photos get a sample estimate from an on-device mock. Connect a model in Settings for real recognition.',
        ),
      ],
      if (est != null) ...[
        const SizedBox(height: 12),
        BitelyCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              TintedIcon(Icons.auto_awesome_rounded, context.cs.primary, size: 36),
              const SizedBox(width: 12),
              Expanded(
                  child: Text(est.isMock ? 'Demo estimate' : 'AI estimate',
                      style: context.tt.labelLarge?.copyWith(color: context.cs.onSurfaceVariant))),
              if (est.isMock)
                const Tag('MOCK · not real AI')
              else if (est.confidence != null)
                Tag('${(est.confidence! * 100).round()}% sure', color: context.cs.primary),
            ]),
            const SizedBox(height: 12),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(est.dishName, style: context.tt.titleLarge),
                  Text(est.portion, style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
                ]),
              ),
              ValueUnit('${est.calories}', 'kcal', style: context.tt.headlineMedium),
            ]),
            const SizedBox(height: 12),
            MacroSplitBar(p: est.proteinG, c: est.carbsG, f: est.fatG),
            const SizedBox(height: 8),
            MacroDots(est.proteinG, est.carbsG, est.fatG),
            if (est.notes != null) ...[
              const SizedBox(height: 8),
              Text(est.notes!, style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
            ],
            const SizedBox(height: 8),
            Text('Review the details below before saving.', style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
          ]),
        ),
      ],
    ]);
  }

  Widget _recent() {
    final recent = ref.watch(recentFoodsProvider).value ?? const <FoodEntry>[];
    if (recent.isEmpty) {
      return const InfoBanner(
          title: 'Type it in',
          text: 'Enter what you ate below. Foods you log show up here for one-tap re-adding.',
          icon: Icons.auto_awesome_rounded);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Quick add from recent', style: context.tt.titleSmall),
      const SizedBox(height: 8),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final e in recent)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Material(
                color: context.cs.surface,
                shape: StadiumBorder(side: BorderSide(color: context.cs.outlineVariant)),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => prefill(e),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
                    child: Row(children: [
                      Container(
                        width: 28,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(shape: BoxShape.circle, color: e.mealType.tint.withValues(alpha: 0.15)),
                        child: Text(e.name.characters.first.toUpperCase(), style: context.tt.labelLarge?.copyWith(color: e.mealType.tint)),
                      ),
                      const SizedBox(width: 8),
                      Text(e.name, style: context.tt.labelLarge),
                      Text('  ${e.calories}', style: context.tt.labelMedium?.copyWith(color: context.cs.onSurfaceVariant)),
                    ]),
                  ),
                ),
              ),
            ),
        ]),
      ),
    ]);
  }

  Widget _barcodeSection() {
    final enabled = !busy && barcode.text.length >= 6;
    return BitelyCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          TintedIcon(Icons.qr_code_scanner_rounded, context.cs.tertiary),
          const SizedBox(width: 12),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Look up a product', style: context.tt.titleMedium),
            Text('Type the digits under the barcode', style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
          ]),
        ]),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: BitelyTextField(controller: barcode, label: 'EAN / UPC', digitsOnly: true)),
          const SizedBox(width: 12),
          Material(
            color: enabled ? context.cs.primary : context.cs.surfaceContainerHighest,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: enabled ? lookup : null,
              child: SizedBox(
                width: 52,
                height: 52,
                child: busy
                    ? const Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Icon(Icons.search_rounded,
                        semanticLabel: 'Look up', color: enabled ? Colors.white : context.cs.onSurfaceVariant),
              ),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        Text(
            'Powered by Open Food Facts (free, no key). Per serving when available, otherwise per 100 g. Camera scanning is coming soon.',
            style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
      ]),
    );
  }

  Widget _draftForm() => BitelyCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Details', style: context.tt.titleLarge),
          const SizedBox(height: 16),
          BitelyTextField(controller: name, label: 'Food name'),
          const SizedBox(height: 12),
          BitelyTextField(controller: serving, label: 'Serving size'),
          const SizedBox(height: 12),
          BitelyTextField(controller: calories, label: 'Calories', digitsOnly: true, suffix: 'kcal'),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: BitelyTextField(controller: protein, label: 'Protein', decimal: true, suffix: 'g', accent: C.protein)),
            const SizedBox(width: 8),
            Expanded(child: BitelyTextField(controller: carbs, label: 'Carbs', decimal: true, suffix: 'g', accent: C.carbs)),
            const SizedBox(width: 8),
            Expanded(child: BitelyTextField(controller: fat, label: 'Fat', decimal: true, suffix: 'g', accent: C.fat)),
          ]),
          const SizedBox(height: 20),
          Text('Meal', style: context.tt.titleSmall),
          const SizedBox(height: 8),
          MealPicker(selected: meal, onSelect: (m) => setState(() => meal = m)),
        ]),
      );
}

class MealPicker extends StatelessWidget {
  const MealPicker({super.key, required this.selected, required this.onSelect});
  final MealType selected;
  final ValueChanged<MealType> onSelect;
  @override
  Widget build(BuildContext context) => Row(children: [
        for (final m in MealType.values) ...[
          if (m != MealType.values.first) const SizedBox(width: 8),
          Expanded(
            child: Material(
              color: selected == m ? m.tint : context.cs.surfaceContainerLow,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: selected == m ? BorderSide.none : BorderSide(color: context.cs.outlineVariant)),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => onSelect(m),
                child: SizedBox(
                  height: 68,
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(m.icon, size: 20, color: selected == m ? Colors.white : m.tint),
                    const SizedBox(height: 4),
                    FittedBox(
                      child: Text(m.label,
                          style: context.tt.labelMedium?.copyWith(
                              color: selected == m ? Colors.white : context.cs.onSurface,
                              fontWeight: selected == m ? FontWeight.w700 : FontWeight.w600)),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ],
      ]);
}
