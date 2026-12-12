import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../data/models.dart';
import '../services/goal_calculator.dart';
import '../state/providers.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';

const _steps = ['About you', 'Your body', 'Your goal', 'Activity', 'Your plan'];
final _thousands = NumberFormat.decimalPattern('en_US');

class GoalWizardScreen extends ConsumerStatefulWidget {
  const GoalWizardScreen({super.key, this.editing = false});
  final bool editing;
  @override
  ConsumerState<GoalWizardScreen> createState() => _GoalWizardState();
}

class _GoalWizardState extends ConsumerState<GoalWizardScreen> {
  int step = 0;
  bool? male;
  bool imperial = false;
  final birthYear = TextEditingController(),
      heightCm = TextEditingController(),
      heightFt = TextEditingController(),
      heightIn = TextEditingController(),
      weight = TextEditingController(),
      goalWeight = TextEditingController();
  GoalDirection direction = GoalDirection.lose;
  double rate = 0.5;
  ActivityLevel activity = ActivityLevel.light;
  String? error;
  bool saving = false;

  static String _fmt(double x) => x % 1 == 0 ? x.toInt().toString() : x.toStringAsFixed(1);
  static double? _num(String s) => double.tryParse(s.trim().replaceAll(',', '.'));

  @override
  void initState() {
    super.initState();
    final s = ref.read(settingsProvider);
    male = s.sex.isEmpty ? null : s.sex == 'male';
    if (s.birthYear > 0) birthYear.text = '${s.birthYear}';
    imperial = s.imperial;
    if (s.heightCm > 0) {
      heightCm.text = '${s.heightCm.round()}';
      final (f, i) = GoalCalculator.cmToFtIn(s.heightCm);
      heightFt.text = '$f';
      heightIn.text = '$i';
    }
    if (s.weightKg > 0) weight.text = _fmt(imperial ? GoalCalculator.kgToLb(s.weightKg) : s.weightKg);
    if (s.weightGoalKg > 0) goalWeight.text = _fmt(imperial ? GoalCalculator.kgToLb(s.weightGoalKg) : s.weightGoalKg);
    direction = GoalDirection.of(s.direction);
    rate = s.rateKgPerWeek > 0 ? s.rateKgPerWeek : 0.5;
    activity = ActivityLevel.values[s.activity.clamp(0, ActivityLevel.values.length - 1)];
    for (final c in [birthYear, heightCm, heightFt, heightIn, weight, goalWeight]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in [birthYear, heightCm, heightFt, heightIn, weight, goalWeight]) {
      c.dispose();
    }
    super.dispose();
  }

  int? get age {
    final y = int.tryParse(birthYear.text);
    return y == null ? null : DateTime.now().year - y;
  }

  double? kg(String s) {
    final v = _num(s);
    return v == null ? null : (imperial ? GoalCalculator.lbToKg(v) : v);
  }

  double? heightCmValue() {
    if (!imperial) return _num(heightCm.text);
    final f = int.tryParse(heightFt.text);
    if (f == null) return null;
    return GoalCalculator.ftInToCm(f, _num(heightIn.text) ?? 0);
  }

  void setUnits(bool imp) {
    if (imp == imperial) return;
    final w = _num(weight.text), g = _num(goalWeight.text);
    if (imp) {
      final h = _num(heightCm.text);
      weight.text = w == null ? '' : _fmt(GoalCalculator.kgToLb(w).roundToDouble());
      goalWeight.text = g == null ? '' : _fmt(GoalCalculator.kgToLb(g).roundToDouble());
      if (h != null) {
        final (f, i) = GoalCalculator.cmToFtIn(h);
        heightFt.text = '$f';
        heightIn.text = '$i';
      }
    } else {
      final h = heightCmValue();
      weight.text = w == null ? '' : _fmt(round1(GoalCalculator.lbToKg(w)));
      goalWeight.text = g == null ? '' : _fmt(round1(GoalCalculator.lbToKg(g)));
      if (h != null) heightCm.text = '${h.round()}';
    }
    setState(() => imperial = imp);
  }

  BodyProfile? profile() {
    final h = heightCmValue(), w = kg(weight.text), a = age, m = male;
    if (h == null || w == null || a == null || m == null) return null;
    final g = direction == GoalDirection.maintain ? w : kg(goalWeight.text);
    if (g == null) return null;
    return BodyProfile(
        male: m,
        age: a,
        heightCm: h,
        weightKg: w,
        goalWeightKg: g,
        activity: activity,
        direction: direction,
        rateKgPerWeek: direction == GoalDirection.maintain ? 0 : rate);
  }

  int? get restingBurn {
    final h = heightCmValue(), w = kg(weight.text), a = age, m = male;
    if (h == null || h < 120 || h > 230 || w == null || w < 30 || w > 300 || a == null || a < 13 || a > 100 || m == null) return null;
    return GoalCalculator.bmr(m, w, h, a).round();
  }

  void next() {
    final now = DateTime.now().year;
    String? e;
    switch (step) {
      case 0:
        if (male == null) {
          e = 'Choose the option that best matches your body for the calculation';
        } else if (age == null || age! < 13 || age! > 100) {
          e = 'Enter a birth year between ${now - 100} and ${now - 13}';
        }
      case 1:
        final h = heightCmValue(), w = kg(weight.text);
        if (h == null || h < 120 || h > 230) {
          e = 'Enter a height between ${imperial ? '4\'0" and 7\'6"' : '120 and 230 cm'}';
        } else if (w == null || w < 30 || w > 300) {
          e = 'Enter a weight between ${imperial ? '66 and 660 lb' : '30 and 300 kg'}';
        }
      case 2:
        final w = kg(weight.text) ?? 0, g = kg(goalWeight.text);
        if (direction != GoalDirection.maintain) {
          if (g == null || g < 30 || g > 300) {
            e = 'Enter your goal weight';
          } else if (direction == GoalDirection.lose && g >= w) {
            e = 'For losing weight, the goal should be below your current weight';
          } else if (direction == GoalDirection.gain && g <= w) {
            e = 'For gaining, the goal should be above your current weight';
          }
        }
    }
    FocusScope.of(context).unfocus();
    setState(() {
      error = e;
      if (e == null && step < _steps.length - 1) step++;
    });
  }

  void back() {
    if (step > 0) {
      setState(() {
        step--;
        error = null;
      });
    } else if (widget.editing) {
      context.pop();
    }
  }

  Future<void> save() async {
    final p = profile();
    if (p == null || saving) return;
    setState(() => saving = true);
    try {
      await _persist(p);
    } catch (e) {
      if (mounted) setState(() => error = 'Could not save your plan: $e');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _persist(BodyProfile p) async {
    final c = GoalCalculator.compute(p);
    final ctl = ref.read(settingsProvider.notifier);
    await ctl.update((s) => s.copyWith(
          goalsConfigured: true,
          sex: p.male ? 'male' : 'female',
          birthYear: int.parse(birthYear.text),
          heightCm: p.heightCm,
          weightKg: p.weightKg,
          weightGoalKg: p.goalWeightKg,
          activity: p.activity.index,
          direction: p.direction.key,
          rateKgPerWeek: p.rateKgPerWeek,
          imperial: imperial,
          calorieGoal: c.calories,
          proteinGoalG: c.proteinG,
          carbsGoalG: c.carbsG,
          fatGoalG: c.fatG,
        ));
    // Seed the weight log with today's weight if there's no entry for today yet.
    final repo = ref.read(weightRepoProvider);
    final today = todayEpochDay();
    if (!(await repo.list()).any((w) => w.epochDay == today)) {
      await repo.insert(WeightEntry(epochDay: today, weightKg: round1(p.weightKg), createdAtMillis: DateTime.now().millisecondsSinceEpoch));
    }
    if (!mounted) return;
    if (widget.editing) {
      showSnack(context, 'New targets saved');
      context.pop();
    } else {
      context.go('/today');
      // First run: offer the trial once, right after the plan is built.
      if (!ref.read(isProProvider)) context.push('/paywall?from=onboarding');
    }
  }

  @override
  Widget build(BuildContext context) {
    final last = step == _steps.length - 1;
    return PopScope(
      canPop: step == 0 && widget.editing,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && step > 0) back();
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(children: [
                ScreenHeader(
                    eyebrow: 'Step ${step + 1} of ${_steps.length}',
                    title: _steps[step],
                    onBack: step > 0 || widget.editing ? back : null),
                const SizedBox(height: 14),
                TweenAnimationBuilder<double>(
                  tween: Tween(end: (step + 1) / _steps.length),
                  duration: const Duration(milliseconds: 350),
                  builder: (_, v, _) => ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: Container(
                      height: 8,
                      color: context.cs.surfaceContainerHighest,
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                          widthFactor: v,
                          child: Container(decoration: BoxDecoration(gradient: Brushes.accent, borderRadius: BorderRadius.circular(4)))),
                    ),
                  ),
                ),
              ]),
            ),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                transitionBuilder: (c, a) => FadeTransition(
                    opacity: a,
                    child: SlideTransition(position: Tween(begin: const Offset(0.08, 0), end: Offset.zero).animate(a), child: c)),
                child: ListView(
                  key: ValueKey(step),
                  padding: const EdgeInsets.all(20),
                  children: [
                    ..._stepBody(),
                    if (error != null) ...[
                      const SizedBox(height: 14),
                      InfoBanner(
                          title: 'Check this step',
                          text: error!,
                          container: context.cs.errorContainer,
                          content: context.cs.onErrorContainer,
                          accent: context.cs.error),
                    ],
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: last
                  ? Row(children: [
                      Expanded(flex: 8, child: SecondaryButton('Adjust', onPressed: back)),
                      const SizedBox(width: 12),
                      Expanded(
                          flex: 16,
                          child: GradientButton(widget.editing ? 'Save new targets' : 'Start tracking', loading: saving, onPressed: save)),
                    ])
                  : SizedBox(width: double.infinity, child: GradientButton('Continue', onPressed: next)),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _intro(String t) => Text(t, style: context.tt.bodyLarge?.copyWith(color: context.cs.onSurfaceVariant));
  Widget _h(String t) => Padding(padding: const EdgeInsets.only(top: 4), child: Text(t, style: context.tt.titleMedium));
  List<Widget> _gap(List<Widget> ws) => [
        for (var i = 0; i < ws.length; i++) ...[if (i > 0) const SizedBox(height: 14), ws[i]]
      ];

  List<Widget> _stepBody() {
    switch (step) {
      case 0:
        return _gap([
          _intro('We use this to estimate how much energy your body burns at rest.'),
          _h('Body type for the formula'),
          Row(children: [
            Expanded(child: ChoiceCard(title: 'Male', selected: male == true, onTap: () => setState(() => male = true))),
            const SizedBox(width: 12),
            Expanded(
                child: ChoiceCard(
                    title: 'Female', selected: male == false, tint: const Color(0xFFE38BA6), onTap: () => setState(() => male = false))),
          ]),
          Text('Mifflin-St Jeor uses a different constant for each. Pick the one closest to your physiology.',
              style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
          _h('When were you born?'),
          BitelyTextField(
              controller: birthYear,
              label: 'e.g. 1994',
              digitsOnly: true,
              suffix: (age != null && age! > 0 && age! <= 120) ? '$age yrs' : null),
          InfoBanner(
              title: 'Private by default',
              text: 'Your body profile is stored only on this device and is used just to calculate your targets.',
              icon: Icons.track_changes_rounded,
              container: context.cs.primaryContainer,
              content: context.cs.onPrimaryContainer,
              accent: context.cs.primary),
        ]);
      case 1:
        final bmr = restingBurn;
        return _gap([
          _intro('Your current measurements. You can update these any time in Settings.'),
          PillSegmented(options: const ['Metric (kg, cm)', 'Imperial (lb, ft)'], selected: imperial ? 1 : 0, onSelect: (i) => setUnits(i == 1)),
          _h('How tall are you?'),
          if (imperial)
            Row(children: [
              Expanded(child: BitelyTextField(controller: heightFt, label: 'Feet', digitsOnly: true, suffix: 'ft')),
              const SizedBox(width: 12),
              Expanded(child: BitelyTextField(controller: heightIn, label: 'Inches', decimal: true, suffix: 'in')),
            ])
          else
            BitelyTextField(controller: heightCm, label: 'Height', decimal: true, suffix: 'cm'),
          _h('What do you weigh today?'),
          BitelyTextField(controller: weight, label: 'Weight', decimal: true, suffix: imperial ? 'lb' : 'kg', accent: C.weight),
          if (bmr != null)
            BitelyCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const TintedIcon(Icons.local_fire_department_rounded, C.fast, size: 48),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Resting burn (BMR)', style: context.tt.labelLarge?.copyWith(color: context.cs.onSurfaceVariant)),
                      ValueUnit(_thousands.format(bmr), 'kcal / day', style: context.tt.headlineMedium),
                    ]),
                  ),
                ]),
                const SizedBox(height: 8),
                Text("What your body uses at complete rest. Next we'll add your goal and activity.",
                    style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
              ]),
            ),
        ]);
      case 2:
        return _gap([
          _intro('What would you like to work towards?'),
          ChoiceCard(
              title: 'Lose weight',
              subtitle: 'A gentle calorie deficit',
              icon: Icons.local_fire_department_rounded,
              tint: C.fast,
              selected: direction == GoalDirection.lose,
              onTap: () => setState(() => direction = GoalDirection.lose)),
          ChoiceCard(
              title: 'Maintain',
              subtitle: 'Eat at your maintenance level',
              icon: Icons.track_changes_rounded,
              tint: C.plan,
              selected: direction == GoalDirection.maintain,
              onTap: () => setState(() => direction = GoalDirection.maintain)),
          ChoiceCard(
              title: 'Build / gain',
              subtitle: 'A lean surplus for muscle',
              icon: Icons.bolt_rounded,
              tint: C.weight,
              selected: direction == GoalDirection.gain,
              onTap: () => setState(() => direction = GoalDirection.gain)),
          if (direction != GoalDirection.maintain) ...[
            _h('Where do you want to be?'),
            BitelyTextField(controller: goalWeight, label: 'Goal weight', decimal: true, suffix: imperial ? 'lb' : 'kg', accent: C.weight),
            _h('Pace per week'),
            Row(children: [
              for (final r in const [0.25, 0.5, 0.75, 1.0]) ...[
                if (r != 0.25) const SizedBox(width: 8),
                Expanded(
                  child: PillChip(imperial ? '${round1(GoalCalculator.kgToLb(r))} lb' : '$r kg',
                      selected: rate == r, onTap: () => setState(() => rate = r)),
                ),
              ],
            ]),
            Text(
                rate <= 0.25
                    ? 'Easy — very sustainable'
                    : rate <= 0.5
                        ? 'Recommended — steady and sustainable'
                        : rate <= 0.75
                            ? 'Ambitious — requires discipline'
                            : 'Aggressive — best for short periods',
                style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
          ],
        ]);
      case 3:
        return _gap([
          _intro('How active is a typical week? Be honest — most people pick one level too high.'),
          for (final a in ActivityLevel.values)
            ChoiceCard(
                title: a.label, subtitle: '${a.blurb} · ×${a.factor}', selected: activity == a, onTap: () => setState(() => activity = a)),
        ]);
      default:
        final p = profile();
        if (p == null) return [];
        return _summary(GoalCalculator.compute(p));
    }
  }

  List<Widget> _summary(ComputedGoals g) {
    final dirText = switch (direction) {
      GoalDirection.lose => '${-g.adjustment} kcal below maintenance',
      GoalDirection.gain => '+${g.adjustment} kcal above maintenance',
      GoalDirection.maintain => 'Matched to your maintenance',
    };
    return _gap([
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
            gradient: context.bx.hero, borderRadius: BorderRadius.circular(28), border: Border.all(color: context.bx.cardBorder)),
        child: Column(children: [
          Text('YOUR DAILY TARGET', style: context.tt.labelLarge?.copyWith(color: C.lime400)),
          const SizedBox(height: 12),
          GradientRing(
            fraction: 0.82,
            diameter: 190,
            stroke: 16,
            track: Colors.white.withValues(alpha: 0.10),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(_thousands.format(g.calories), style: context.tt.displaySmall?.copyWith(color: Colors.white)),
              Text('kcal / day', style: context.tt.bodyMedium?.copyWith(color: Colors.white70)),
            ]),
          ),
          const SizedBox(height: 14),
          Text(dirText, style: context.tt.titleSmall?.copyWith(color: Colors.white)),
          if (g.weeksToGoal != null)
            Text(
                'Goal reached in ~${g.weeksToGoal} weeks · around ${DateFormat('MMM yyyy').format(DateTime.now().add(Duration(days: g.weeksToGoal! * 7)))}',
                textAlign: TextAlign.center,
                style: context.tt.bodySmall?.copyWith(color: Colors.white70)),
        ]),
      ),
      Row(children: [
        Expanded(child: StatTile(label: 'BMR', value: _thousands.format(g.bmr), unit: 'kcal')),
        const SizedBox(width: 12),
        Expanded(child: StatTile(label: 'Maintenance', value: _thousands.format(g.tdee), unit: 'kcal')),
      ]),
      BitelyCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Daily macros', style: context.tt.titleMedium),
          const SizedBox(height: 12),
          _macroLine('Protein', g.proteinG, g.proteinG * 4, g.calories, C.protein),
          _macroLine('Carbs', g.carbsG, g.carbsG * 4, g.calories, C.carbs),
          _macroLine('Fat', g.fatG, g.fatG * 9, g.calories, C.fat),
        ]),
      ),
      if (g.flooredToMinimum)
        const InfoBanner(
            title: 'Safety minimum applied',
            text: 'Your target was raised to a safe minimum. Choose a slower pace for a more realistic deficit.'),
      Text('Estimates only — not medical advice. Adjust if your weight trend says otherwise.',
          style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
    ]);
  }

  Widget _macroLine(String name, int grams, int kcal, int total, Color color) {
    final pct = total > 0 ? kcal * 100 / total : 0.0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(children: [
        Row(children: [
          Dot(color, 10),
          const SizedBox(width: 8),
          Expanded(child: Text(name, style: context.tt.titleSmall)),
          Text('$grams g', style: context.tt.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          Text('  ·  ${pct.round()}%', style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
        ]),
        const SizedBox(height: 6),
        ProgressBar(pct / 100, color: color, height: 8),
      ]),
    );
  }
}

class ChoiceCard extends StatelessWidget {
  const ChoiceCard({super.key, required this.title, this.subtitle, required this.selected, required this.onTap, this.icon, this.tint});
  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  final Color? tint;
  @override
  Widget build(BuildContext context) {
    final t = tint ?? context.cs.primary;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      decoration: BoxDecoration(
        color: selected ? t.withValues(alpha: context.bx.isDark ? 0.16 : 0.08) : context.cs.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: selected ? t : context.cs.outlineVariant, width: selected ? 2 : 1),
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              if (icon != null) ...[TintedIcon(icon!, t, size: 44), const SizedBox(width: 14)],
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: context.tt.titleMedium),
                  if (subtitle != null) Text(subtitle!, style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
                ]),
              ),
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(shape: BoxShape.circle, color: selected ? t : context.cs.surfaceContainerHighest),
                child: selected ? const Icon(Icons.check_rounded, size: 16, color: Colors.white) : null,
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
