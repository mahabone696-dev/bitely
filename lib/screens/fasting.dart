import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../state/providers.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';
import '../widgets/skills.dart';
import '../services/skills.dart';
import '../widgets/glass.dart';

class FastPreset {
  final String label;
  final int hours;
  final String blurb;
  const FastPreset(this.label, this.hours, this.blurb);
}

const fastPresets = [
  FastPreset('16:8', 16, '16h fast · 8h eating'),
  FastPreset('18:6', 18, '18h fast · 6h eating'),
  FastPreset('20:4', 20, '20h fast · 4h eating'),
  FastPreset('OMAD', 23, 'One meal a day'),
];

class FastingScreen extends ConsumerStatefulWidget {
  const FastingScreen({super.key});
  @override
  ConsumerState<FastingScreen> createState() => _FastingState();
}

class _FastingState extends ConsumerState<FastingScreen> {
  int selected = 0; // index in fastPresets, -1 = custom
  final custom = TextEditingController(text: '14');

  int get targetHours => selected >= 0 ? fastPresets[selected].hours : (int.tryParse(custom.text) ?? 0).clamp(1, 72);
  String get targetLabel => selected >= 0 ? fastPresets[selected].label : 'Custom ${targetHours}h';

  @override
  void initState() {
    super.initState();
    custom.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    custom.dispose();
    super.dispose();
  }

  bool _starting = false;

  Future<void> start(FastSession? active) async {
    if (active != null || _starting) return;
    _starting = true;
    try {
      // Atomic: a double tap can't start two overlapping fasts.
      await ref.read(fastRepoProvider).startIfIdle(
          FastSession(startMillis: DateTime.now().millisecondsSinceEpoch, targetHours: targetHours, presetLabel: targetLabel));
    } finally {
      _starting = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = ref.watch(activeFastProvider).value;
    final completed = ref.watch(completedFastsProvider).value ?? const <FastSession>[];
    final now = ref.watch(nowProvider).value ?? DateTime.now().millisecondsSinceEpoch;
    final hit = completed.where((f) => f.reachedTarget()).length;
    final avg = completed.isEmpty ? 0 : completed.fold<int>(0, (a, f) => a + f.durationMillis()) ~/ completed.length;
    return Scaffold(
      body: PageList(gap: 16, padding: const EdgeInsets.fromLTRB(16, 8, 16, 120), children: [
        ScreenHeader(eyebrow: 'Intermittent fasting', title: 'Fasting', onBack: () => context.pop()),
        _hero(active, now),
        BitelyCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Fasting plan', style: context.tt.titleMedium),
            Text(active != null ? 'Plan is locked while a fast is running' : 'Pick a schedule for your next fast',
                style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
            const SizedBox(height: 14),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (var i = 0; i < fastPresets.length; i++)
                  _PresetCard(fastPresets[i].label, fastPresets[i].blurb, selected == i,
                      active == null ? () => setState(() => selected = i) : null),
                _PresetCard('Custom', 'Your own length', selected == -1, active == null ? () => setState(() => selected = -1) : null),
              ]),
            ),
            if (selected == -1 && active == null) ...[
              const SizedBox(height: 12),
              BitelyTextField(controller: custom, label: 'Fast length', digitsOnly: true, suffix: 'hours'),
            ],
          ]),
        ),
        if (ref.watch(activeSkillProvider) == CompanionSkill.moonlightFasting)
          BitelyCard(
            borderColor: skillColor(CompanionSkill.moonlightFasting).withValues(alpha: 0.4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const SkillMedallion(CompanionSkill.moonlightFasting, size: 34),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('COMPANION SKILL', style: context.tt.labelSmall?.copyWith(color: skillColor(CompanionSkill.moonlightFasting), letterSpacing: 1.1, fontWeight: FontWeight.w700)),
                    Text('Moonlight Fasting', style: context.tt.titleMedium),
                  ]),
                ),
              ]),
              const SizedBox(height: 14),
              const MoonlightFastingPanel(full: true),
            ]),
          ),
        Row(children: [
          Expanded(child: StatTile(label: 'Completed', value: '${completed.length}', unit: 'fasts')),
          const SizedBox(width: 12),
          Expanded(
              child: StatTile(
                  label: 'Hit goal',
                  value: completed.isEmpty ? '–' : '${hit * 100 ~/ completed.length}',
                  unit: completed.isEmpty ? '' : '%',
                  accent: C.fast)),
          const SizedBox(width: 12),
          Expanded(child: StatTile(label: 'Average', value: completed.isEmpty ? '–' : formatDuration(avg, seconds: false))),
        ]),
        const SectionHeader('Past fasts'),
        if (completed.isEmpty)
          const EmptyState(icon: Icons.timer_rounded, title: 'No fasts yet', text: 'Finished fasts appear here with their length.', tint: C.fast),
        for (final f in completed) _fastRow(f),
      ]),
    );
  }

  Widget _hero(FastSession? active, int now) {
    final target = active?.targetHours ?? targetHours;
    final elapsed = active?.durationMillis(now) ?? 0;
    final frac = active == null ? 0.0 : elapsed / (target * 3600000);
    Widget info(String label, String v) => Expanded(
          child: Column(children: [
            Text(v, style: context.tt.titleSmall?.copyWith(color: Colors.white)),
            Text(label, style: context.tt.labelSmall?.copyWith(color: Colors.white60)),
          ]),
        );
    Widget vdiv() => Container(width: 1, height: 36, color: Colors.white.withValues(alpha: 0.15));
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: context.bx.hero,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: context.bx.cardBorder),
        boxShadow: const [BoxShadow(color: Color(0x73000000), blurRadius: 28, offset: Offset(0, 14), spreadRadius: -12)],
      ),
      child: Stack(children: [
        const Positioned.fill(child: CustomPaint(painter: GlowScenery(accent: C.fast, secondary: C.purple))),
        Padding(
          padding: const EdgeInsets.all(24),
          child: Column(children: [
            GradientRing(
              fraction: frac,
              diameter: 216,
              stroke: 20,
              colors: Brushes.fastRing,
              fill: true,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(active == null ? 'Ready to fast' : (frac >= 1 ? 'Goal reached!' : 'Fasting'),
                    style: context.tt.labelLarge?.copyWith(color: C.fast)),
                Text(formatDuration(elapsed), style: context.tt.displaySmall?.copyWith(color: Colors.white)),
                Text(active == null ? '${target}h goal · $targetLabel' : '${(frac * 100).toInt().clamp(0, 999)}% of ${target}h',
                    style: context.tt.labelMedium?.copyWith(color: Colors.white70)),
              ]),
            ),
            const SizedBox(height: 20),
            if (active != null) ...[
              Row(children: [
                info('Started', formatClock(active.startMillis)),
                vdiv(),
                info('Goal at', formatClock(active.startMillis + target * 3600000)),
                vdiv(),
                info('Left', frac >= 1 ? 'Done' : formatDuration(target * 3600000 - elapsed, seconds: false)),
              ]),
              const SizedBox(height: 20),
            ],
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  shape: const StadiumBorder(),
                  backgroundColor: active == null ? C.lime : Colors.white.withValues(alpha: 0.1),
                  side: active == null ? null : const BorderSide(color: Color(0x29FFFFFF)),
                  foregroundColor: active == null ? C.forest900 : Colors.white,
                  textStyle: context.tt.titleSmall,
                ),
                onPressed: () => active == null
                    ? start(active)
                    : ref.read(fastRepoProvider).end(active, DateTime.now().millisecondsSinceEpoch),
                child: Text(active == null ? 'Start $targetLabel fast' : 'End fast'),
              ),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _fastRow(FastSession f) {
    final ok = f.reachedTarget();
    final c = ok ? context.cs.primary : C.fast;
    return BitelyCard(
      padding: const EdgeInsets.all(16),
      child: Row(children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(shape: BoxShape.circle, color: c.withValues(alpha: 0.15)),
          child: Icon(ok ? Icons.check_rounded : Icons.close_rounded, size: 20, color: c),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(formatDuration(f.durationMillis(), seconds: false), style: context.tt.titleMedium),
            Text('${f.presetLabel} · started ${formatClock(f.startMillis)}',
                style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
          ]),
        ),
        Text(ok ? 'Goal met' : 'Ended early', style: context.tt.labelMedium?.copyWith(color: c)),
        const SizedBox(width: 8),
        SmallIconCircle(icon: Icons.close_rounded, tooltip: 'Delete fast', onTap: () => ref.read(fastRepoProvider).delete(f)),
      ]),
    );
  }
}

class _PresetCard extends StatelessWidget {
  const _PresetCard(this.title, this.blurb, this.selected, this.onTap);
  final String title, blurb;
  final bool selected;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Opacity(
          opacity: onTap == null && !selected ? 0.5 : 1,
          child: Material(
            color: selected ? C.fast.withValues(alpha: 0.14) : context.cs.surfaceContainerLow,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(width: selected ? 2 : 1, color: selected ? C.fast : context.cs.outlineVariant)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: SizedBox(
                width: 118,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: context.tt.titleLarge?.copyWith(color: selected ? C.fast : context.cs.onSurface)),
                    const SizedBox(height: 2),
                    Text(blurb, maxLines: 2, style: context.tt.labelSmall?.copyWith(color: context.cs.onSurfaceVariant)),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
}
