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
import '../services/portion.dart';
import '../state/providers.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';
import '../widgets/pro.dart';
import '../widgets/skills.dart';
import '../services/skills.dart';
import '../widgets/glass.dart';
import '../services/companion.dart';
import '../widgets/companion.dart';
import '../widgets/entry_actions.dart';

enum LogMode { photo, manual, barcode }

class LogScreen extends ConsumerStatefulWidget {
  const LogScreen({super.key, required this.day, this.meal, this.picker, this.editId});
  final int day;
  final MealType? meal;
  /// Set to edit an existing log entry instead of adding a new one.
  final int? editId;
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

  /// The entry being edited (edit mode), once loaded.
  FoodEntry? editing;
  bool get isEdit => widget.editId != null;

  /// Portion scaling: the values the current draft was filled with (scan, barcode, recent food) at ×1, and the factor
  /// applied on top. Typing into the numbers by hand drops the base so scaling never fights manual edits.
  Nutrition? _base;
  String _baseServing = '';
  double portion = 1.0;
  bool _programmatic = false;

  @override
  void initState() {
    super.initState();
    for (final c in [name, calories, barcode, protein, carbs, fat]) {
      c.addListener(() => setState(() {}));
    }
    for (final c in [calories, protein, carbs, fat]) {
      c.addListener(() {
        // A hand edit becomes the new ×1: the next portion tap scales what is on screen now.
        if (!_programmatic && _base != null) {
          _base = null;
          portion = 1.0;
        }
      });
    }
    if (isEdit) _loadEdit();
  }

  Future<void> _loadEdit() async {
    final e = await ref.read(foodRepoProvider).byId(widget.editId!);
    if (!mounted) return;
    if (e == null) {
      setState(() => error = 'That entry no longer exists.');
      return;
    }
    _fill(n: e.name, s: e.servingDescription, kcal: e.calories, pr: e.proteinG, cb: e.carbsG, ft: e.fatG);
    setState(() {
      editing = e;
      meal = e.mealType;
      mode = LogMode.manual;
    });
  }

  @override
  void dispose() {
    for (final c in [name, serving, calories, protein, carbs, fat, barcode]) {
      c.dispose();
    }
    super.dispose();
  }

  String? get problem => entryProblem(name: name.text, kcalText: calories.text, macroTexts: [protein.text, carbs.text, fat.text]);
  bool get valid => problem == null && (!isEdit || editing != null);

  void _fill({required String n, required String s, required int kcal, required double pr, required double cb, required double ft}) {
    _programmatic = true;
    name.text = n;
    serving.text = s;
    calories.text = '$kcal';
    protein.text = fmtNum(pr);
    carbs.text = fmtNum(cb);
    fat.text = fmtNum(ft);
    _programmatic = false;
    _base = Nutrition(kcal, pr, cb, ft);
    _baseServing = s;
    portion = 1.0;
  }

  /// Applies a portion factor to the draft. Without a base yet, the numbers typed so far become the ×1 base.
  void setPortion(double f) {
    double d(TextEditingController c) => double.tryParse(c.text.replaceAll(',', '.')) ?? 0;
    final base = _base ?? Nutrition(int.tryParse(calories.text) ?? 0, d(protein), d(carbs), d(fat));
    final baseServing = _base == null ? serving.text : _baseServing;
    final v = base.scaled(f);
    _programmatic = true;
    calories.text = '${v.kcal}';
    protein.text = fmtNum(v.proteinG);
    carbs.text = fmtNum(v.carbsG);
    fat.text = fmtNum(v.fatG);
    serving.text = scaledServing(baseServing, f);
    _programmatic = false;
    setState(() {
      _base = base;
      _baseServing = baseServing;
      portion = f;
    });
  }

  Future<Uint8List?> _pick(ImageSource src) async {
    if (widget.picker != null) return widget.picker!(src);
    return ref.read(photoPickerProvider)(src);
  }

  Future<void> analyze(ImageSource src) async {
    // One free lifetime photo scan (camera or gallery) for free users; the second photo scan attempt opens the
    // paywall. Silent: no message about the free scan.
    if (!ref.read(photoScanAllowedProvider)) {
      openPaywall(context, 'scan');
      return;
    }
    setState(() => error = null);
    Uint8List? bytes;
    try {
      bytes = await _pick(src);
    } catch (e) {
      if (mounted) setState(() => error = 'Could not open the ${src == ImageSource.camera ? 'camera' : 'gallery'}: $e');
      return;
    }
    if (bytes == null || !mounted) return;
    setState(() {
      busy = true;
      estimate = null;
    });
    try {
      final prepared = await ImagePrep.prepare(bytes);
      if (!mounted) return;
      setState(() => photo = prepared);
      final r = await ref.read(estimatorProvider).estimate(prepared.jpeg, prepared.fingerprint);
      if (!mounted) return;
      setState(() => estimate = r);
      // The free scan counts once a photo (camera or gallery) has been analysed and the result is shown.
      if (!ref.read(isProProvider)) {
        await ref.read(freeScanUsedProvider.notifier).markUsed();
      }
      if (!mounted) return;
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
      if (!mounted) return;
      _fill(n: r.name, s: r.serving, kcal: r.calories, pr: r.proteinG, cb: r.carbsG, ft: r.fatG);
      barcode.text = r.barcode;
    } on BarcodeException catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (e) {
      if (mounted) setState(() => error = 'Lookup failed. Check your connection and try again.');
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
    final pb = problem;
    if (pb != null) {
      setState(() => error = pb);
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    double d(TextEditingController c) => double.tryParse(c.text.replaceAll(',', '.')) ?? 0;
    try {
      final ed = editing;
      if (ed != null) {
        final ok = await ref.read(foodRepoProvider).update(ed.copyWith(
              name: name.text.trim(),
              servingDescription: serving.text.trim(),
              calories: int.parse(calories.text.trim()),
              proteinG: d(protein),
              carbsG: d(carbs),
              fatG: d(fat),
              mealType: meal,
            ));
        if (!mounted) return;
        if (!ok) {
          setState(() => error = 'That entry no longer exists.');
          return;
        }
        showSnack(context, 'Updated ${name.text.trim()}');
        context.canPop() ? context.pop() : context.go('/today');
        return;
      }
      final source = switch (mode) {
        LogMode.photo => estimate == null ? EntrySource.manual : (estimate!.isMock ? EntrySource.photoMock : EntrySource.photoAi),
        LogMode.barcode => EntrySource.barcode,
        LogMode.manual => EntrySource.manual,
      };
      final thumb = mode == LogMode.photo ? await _saveThumb() : null;
      await ref.read(foodRepoProvider).add(FoodEntry(
            name: name.text.trim(),
            servingDescription: serving.text.trim(),
            calories: int.parse(calories.text.trim()),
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
    } catch (e) {
      if (mounted) setState(() => error = 'Could not save: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> deleteEditing() async {
    final ed = editing;
    if (ed == null) return;
    await deleteEntryWithUndo(context, ref, ed);
    if (!mounted) return;
    context.canPop() ? context.pop() : context.go('/today');
  }

  @override
  Widget build(BuildContext context) {
    final kcal = int.tryParse(calories.text);
    return Scaffold(
      body: PageList(gap: 16, padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
        ScreenHeader(
          eyebrow: isEdit ? 'Logged on ${friendlyDay(editing?.epochDay ?? widget.day)}' : 'Adding to ${friendlyDay(widget.day)}',
          title: isEdit ? 'Edit food' : 'Add food',
          onBack: () => context.canPop() ? context.pop() : context.go('/today'),
        ),
        if (!isEdit && nightCutoffPassed(ref, widget.day)) NightCutoffNotice(day: widget.day),
        if (!isEdit) Row(children: [
          for (final (i, (label, icon)) in const [
            ('Scan', Icons.center_focus_strong_rounded),
            ('Manual', Icons.edit_note_rounded),
            ('Barcode', Icons.qr_code_scanner_rounded),
          ].indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: _ModeChip(
                label: label,
                icon: icon,
                selected: mode.index == i,
                onTap: () => setState(() {
                  mode = LogMode.values[i];
                  error = null;
                }),
              ),
            ),
          ],
        ]),
        if (!isEdit) switch (mode) {
          LogMode.photo => _photoSection(),
          LogMode.manual => ref.watch(activeSkillProvider) == CompanionSkill.quickLogDeck
              ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const SkillMedallion(CompanionSkill.quickLogDeck, size: 28),
                    const SizedBox(width: 8),
                    Text('Quick-Log Deck', style: context.tt.titleMedium),
                  ]),
                  const SizedBox(height: 10),
                  QuickLogDeck(day: widget.day),
                  const SizedBox(height: 16),
                  _recent(),
                ])
              : _recent(),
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
        if (problem != null && name.text.trim().isNotEmpty && calories.text.trim().isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(problem!, style: context.tt.bodySmall?.copyWith(color: C.danger)),
          ),
        GradientButton(
            isEdit ? 'Save changes${kcal != null ? ' · $kcal kcal' : ''}' : 'Save to ${meal.label}${kcal != null ? ' · $kcal kcal' : ''}',
            onPressed: valid && !busy ? save : null),
        if (isEdit && editing != null)
          SecondaryButton('Delete entry', icon: Icons.delete_outline_rounded, onPressed: busy ? null : deleteEditing),
      ]),
    );
  }

  Widget _photoSection() {
    final ai = ref.watch(settingsProvider).aiConfigured;
    final ph = photo;
    final est = estimate;
    final radius = BorderRadius.circular(28);
    final zone = Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(color: C.glassBorder),
        gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x14FFFFFF), Color(0x08FFFFFF)]),
        boxShadow: const [BoxShadow(color: Color(0x73000000), blurRadius: 28, offset: Offset(0, 14), spreadRadius: -12)],
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: busy ? null : () => analyze(ImageSource.camera),
          child: SizedBox(
            height: 260,
            width: double.infinity,
            child: Stack(fit: StackFit.expand, children: [
              if (ph != null) ...[
                Image.memory(ph.jpeg, fit: BoxFit.cover, semanticLabel: 'Meal photo'),
                if (busy) Container(color: Colors.black.withValues(alpha: 0.45)),
              ] else ...[
                const CustomPaint(painter: GlowScenery(seed: 2, intensity: 0.8)),
                Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Container(
                    width: 92,
                    height: 92,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: C.lime.withValues(alpha: 0.35), width: 1.5),
                      boxShadow: neonGlow(C.lime, strength: 0.6, blur: 24),
                    ),
                    child: Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF101318),
                        border: Border.all(color: C.lime, width: 2),
                      ),
                      child: const Icon(Icons.photo_camera_rounded, size: 32, color: Colors.white),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text('Scan Food',
                      style: context.tt.headlineSmall?.copyWith(color: C.lime, shadows: [Shadow(color: C.lime.withValues(alpha: 0.5), blurRadius: 14)])),
                  const SizedBox(height: 4),
                  Text('Point the camera at your plate to log it instantly.',
                      style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
                ]),
              ],
              // Neon viewfinder brackets.
              const Padding(padding: EdgeInsets.all(18), child: CustomPaint(painter: _Viewfinder())),
              if (busy)
                const Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    CircularProgressIndicator(color: C.lime, strokeWidth: 3),
                    SizedBox(height: 10),
                    Text('Analysing…', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                  ]),
                ),
            ]),
          ),
        ),
      ),
    );
    return Column(children: [
      zone,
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
              const TintedIcon(Icons.auto_awesome_rounded, C.lime, size: 36, circle: true),
              const SizedBox(width: 12),
              Expanded(
                  child: Text(est.isMock ? 'Demo estimate' : 'AI estimate',
                      style: context.tt.labelLarge?.copyWith(color: context.cs.onSurfaceVariant))),
              if (est.isMock)
                const Tag('MOCK · not real AI')
              else if (est.confidence != null)
                Tag('${(est.confidence! * 100).round()}% sure', color: C.lime),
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
      Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 10),
        child: Row(children: [
          Expanded(child: Text('Quick add', style: context.tt.titleLarge)),
          Text('Recent', style: context.tt.labelLarge?.copyWith(color: C.lime)),
        ]),
      ),
      for (final e in recent.take(5))
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Material(
            color: const Color(0x0DFFFFFF),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: C.glassBorder)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => prefill(e),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 10, 8),
                child: Row(children: [
                  FoodAvatar(e, size: 46),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(e.name, style: context.tt.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                      Text(e.servingDescription,
                          style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant), maxLines: 1, overflow: TextOverflow.ellipsis),
                    ]),
                  ),
                  Text('${e.calories} kcal', style: context.tt.titleSmall),
                  const SizedBox(width: 4),
                  Icon(Icons.chevron_right_rounded, color: context.cs.onSurfaceVariant),
                ]),
              ),
            ),
          ),
        ),
    ]);
  }

  Widget _barcodeSection() {
    final enabled = !busy && barcode.text.length >= 6;
    return BitelyCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const TintedIcon(Icons.qr_code_scanner_rounded, C.teal, circle: true),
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
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: enabled ? Brushes.accent : null,
              color: enabled ? null : const Color(0x14FFFFFF),
              boxShadow: enabled ? neonGlow(C.lime, blur: 14) : null,
            ),
            child: Material(
              type: MaterialType.transparency,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: enabled ? lookup : null,
                child: SizedBox(
                  width: 52,
                  height: 52,
                  child: busy
                      ? const Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator(strokeWidth: 2, color: C.bg))
                      : Icon(Icons.search_rounded, semanticLabel: 'Look up', color: enabled ? C.bg : context.cs.onSurfaceVariant),
                ),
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
          if (int.tryParse(calories.text) != null) ...[
            const SizedBox(height: 12),
            Row(children: [
              Text('Portion', style: context.tt.labelLarge?.copyWith(color: context.cs.onSurfaceVariant)),
              const SizedBox(width: 10),
              Expanded(
                child: Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final f in portionPresets)
                    PillChip(portionLabel(f), selected: portion == f, onTap: () => setPortion(f)),
                ]),
              ),
            ]),
          ],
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
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                color: selected == m ? m.tint.withValues(alpha: 0.14) : const Color(0x0AFFFFFF),
                border: Border.all(color: selected == m ? m.tint.withValues(alpha: 0.75) : C.glassBorder),
                boxShadow: selected == m ? [BoxShadow(color: m.tint.withValues(alpha: 0.25), blurRadius: 14, spreadRadius: -4)] : null,
              ),
              child: Material(
                type: MaterialType.transparency,
                borderRadius: BorderRadius.circular(16),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => onSelect(m),
                  child: SizedBox(
                    height: 68,
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(m.icon, size: 20, color: selected == m ? m.tint : context.cs.onSurfaceVariant),
                      const SizedBox(height: 4),
                      FittedBox(
                        child: Text(m.label,
                            style: context.tt.labelMedium?.copyWith(
                                color: selected == m ? context.cs.onSurface : context.cs.onSurfaceVariant,
                                fontWeight: selected == m ? FontWeight.w700 : FontWeight.w500)),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ],
      ]);
}

class _ModeChip extends StatelessWidget {
  const _ModeChip({required this.label, required this.icon, required this.selected, required this.onTap});
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 46,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: selected ? C.lime.withValues(alpha: 0.12) : const Color(0x0AFFFFFF),
          border: Border.all(color: selected ? C.lime.withValues(alpha: 0.8) : C.glassBorder, width: selected ? 1.4 : 1),
          boxShadow: selected ? neonGlow(C.lime, strength: 0.5, blur: 14) : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, size: 18, color: selected ? C.lime : context.cs.onSurfaceVariant),
              const SizedBox(width: 6),
              Text(label, style: context.tt.labelLarge?.copyWith(color: selected ? C.lime : context.cs.onSurface)),
            ]),
          ),
        ),
      );
}

/// Neon corner brackets and a dotted frame, like a camera viewfinder.
class _Viewfinder extends CustomPainter {
  const _Viewfinder();
  @override
  void paint(Canvas canvas, Size size) {
    const len = 26.0, r = 10.0;
    final glow = Paint()
      ..color = C.lime.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
    final line = Paint()
      ..color = C.lime
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    Path corner(Offset o, double sx, double sy) => Path()
      ..moveTo(o.dx, o.dy + sy * len)
      ..lineTo(o.dx, o.dy + sy * r)
      ..quadraticBezierTo(o.dx, o.dy, o.dx + sx * r, o.dy)
      ..lineTo(o.dx + sx * len, o.dy);
    for (final p in [
      corner(Offset.zero, 1, 1),
      corner(Offset(size.width, 0), -1, 1),
      corner(Offset(0, size.height), 1, -1),
      corner(Offset(size.width, size.height), -1, -1),
    ]) {
      canvas.drawPath(p, glow);
      canvas.drawPath(p, line);
    }
    final dot = Paint()..color = Colors.white.withValues(alpha: 0.18);
    const inset = 14.0;
    for (var x = inset + len; x < size.width - inset - len; x += 9) {
      canvas.drawCircle(Offset(x, inset), 1, dot);
      canvas.drawCircle(Offset(x, size.height - inset), 1, dot);
    }
    for (var y = inset + len; y < size.height - inset - len; y += 9) {
      canvas.drawCircle(Offset(inset, y), 1, dot);
      canvas.drawCircle(Offset(size.width - inset, y), 1, dot);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
