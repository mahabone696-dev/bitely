import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../services/billing.dart';
import '../state/providers.dart';
import '../widgets/glass.dart';

String paywallHeadline(String feature) => switch (feature) {
      'recipes' => 'Save unlimited recipes',
      'plan' => 'Plan your whole week',
      'insights' => 'See the bigger picture',
      'macros' => 'Set your own macro targets',
      'export' => 'Take your data with you',
      'companion' => 'Meet your Companion',
      'skills' => 'Unlock Companion Skills',
      'scan' => 'Scan every meal with AI',
      _ => 'Reach your goal faster',
    };

const _perks = [
  (Icons.pets_rounded, C.snack, 'Companion from your selfie', 'Pick a fantasy hero or spirit, or make one from a selfie. It cheers your streaks.'),
  (Icons.auto_awesome_rounded, C.lime, 'Companion Skills', 'Each companion unlocks a perk: Streak Shield, Insight Forecast, Hard Mode and 10 more.'),
  (Icons.menu_book_rounded, C.recipe, 'Unlimited recipes', 'Free plan keeps 3. Create and import from any site.'),
  (Icons.calendar_month_rounded, C.plan, 'Full 7-day meal plan', 'Free plan covers today + 2 days.'),
  (Icons.insights_rounded, C.water, '30-day insights & macro adherence', 'Trends, averages and how often you hit each macro.'),
  (Icons.track_changes_rounded, C.lime400, 'Custom macro targets', 'Fine-tune protein, carbs and fat by hand.'),
  (Icons.ios_share_rounded, C.weight, 'Export your food log', "Download everything you've logged as a CSV."),
];

class PaywallScreen extends ConsumerStatefulWidget {
  const PaywallScreen({super.key, this.feature = ''});
  final String feature;
  @override
  ConsumerState<PaywallScreen> createState() => _PaywallState();
}

class _PaywallState extends ConsumerState<PaywallScreen> {
  late final BillingService billing = ref.read(billingProvider);
  late ProPlan selected = billing.plans.first;
  bool busy = false;
  PurchaseResult? result;
  String? restoreMessage;

  @override
  void initState() {
    super.initState();
    // Store builds: swap the placeholder prices for the store's localised ones.
    billing.loadPlans().then((_) {
      if (!mounted) return;
      setState(() => selected = billing.plans.firstWhere((p) => p.id == selected.id, orElse: () => billing.plans.first));
    });
  }

  Future<void> _buy() async {
    if (busy) return;
    setState(() {
      busy = true;
      result = null;
    });
    PurchaseResult r;
    try {
      r = await billing.purchase(selected);
    } catch (e) {
      r = PurchaseError('The purchase failed: $e');
    }
    if (mounted) {
      setState(() {
        busy = false;
        result = r;
      });
    }
  }

  Future<void> _restore() async {
    setState(() => restoreMessage = 'Checking the store…');
    bool ok;
    try {
      ok = await billing.restore();
    } catch (_) {
      ok = false;
    }
    if (mounted) setState(() => restoreMessage = ok ? 'Pro is active on this device.' : 'No previous purchase found on this device.');
  }

  void _close() => context.canPop() ? context.pop() : context.go('/today');

  @override
  Widget build(BuildContext context) {
    final isPro = ref.watch(isProProvider);
    final r = result;
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: Brushes.proHero),
        child: Stack(children: [
          const Positioned.fill(child: CustomPaint(painter: GlowScenery(seed: 11))),
          Positioned(right: -100, top: -80, child: _blob(320, C.lime.withValues(alpha: 0.14))),
          Positioned(left: -130, top: 300, child: _blob(280, C.purple.withValues(alpha: 0.12))),
          SafeArea(
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Row(children: [
                  TextButton(onPressed: _restore, child: const Text('Restore', style: TextStyle(color: Colors.white70))),
                  const Spacer(),
                  Material(
                    color: Colors.white.withValues(alpha: 0.12),
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: _close,
                      child: const SizedBox(
                          width: 40, height: 40, child: Icon(Icons.close_rounded, color: Colors.white, size: 20, semanticLabel: 'Close')),
                    ),
                  ),
                ]),
              ),
              if (isPro || r is PurchaseSuccess)
                Expanded(child: _ProActive(trial: r is PurchaseSuccess ? r : null, onClose: _close, simulated: billing.isSimulated))
              else ...[
                Expanded(
                  child: ListView(padding: const EdgeInsets.symmetric(horizontal: 22), children: [
                    const Center(child: _Crown()),
                    const SizedBox(height: 14),
                    Text('KCALORA PRO',
                        textAlign: TextAlign.center,
                        style: context.tt.labelLarge?.copyWith(fontWeight: FontWeight.w800, color: C.proGold)),
                    const SizedBox(height: 4),
                    Text(paywallHeadline(widget.feature),
                        textAlign: TextAlign.center, style: context.tt.headlineMedium?.copyWith(color: Colors.white)),
                    const SizedBox(height: 20),
                    for (final p in _perks) Padding(padding: const EdgeInsets.only(bottom: 12), child: _PerkRow(p)),
                    const SizedBox(height: 10),
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      for (final p in billing.plans) ...[
                        if (p != billing.plans.first) const SizedBox(width: 12),
                        Expanded(child: _PlanCard(p, selected == p, () => setState(() => selected = p))),
                      ],
                    ]),
                    if (restoreMessage != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(restoreMessage!, textAlign: TextAlign.center, style: context.tt.bodySmall?.copyWith(color: Colors.white70)),
                      ),
                    if (r is PurchaseError)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(r.message, textAlign: TextAlign.center, style: context.tt.bodySmall?.copyWith(color: const Color(0xFFFFB4A0))),
                      ),
                    const SizedBox(height: 12),
                  ]),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 10, 22, 10),
                  child: Column(children: [
                    _GoldButton(busy ? 'Starting trial…' : 'Start ${selected.trialDays}-day free trial', busy ? null : _buy),
                    const SizedBox(height: 8),
                    Text('Then ${selected.price}/${selected.period}. Cancel anytime.',
                        style: context.tt.bodySmall?.copyWith(color: Colors.white.withValues(alpha: 0.75))),
                    const SizedBox(height: 6),
                    Text(
                        billing.isSimulated
                            ? 'Test build: purchases are simulated on this device — no payment is taken.'
                            : 'Payment is charged to your store account when the trial ends. Manage or cancel in your store settings.',
                        textAlign: TextAlign.center,
                        style: context.tt.labelSmall?.copyWith(color: Colors.white.withValues(alpha: 0.45))),
                  ]),
                ),
              ],
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Soft neon bloom (radial fade).
Widget _blob(double s, Color c) => Container(
    width: s, height: s, decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [c, c.withValues(alpha: 0)])));

class _GoldButton extends StatelessWidget {
  const _GoldButton(this.text, this.onTap);
  final String text;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Container(
        height: 56,
        width: double.infinity,
        decoration: BoxDecoration(
          gradient: Brushes.gold,
          borderRadius: BorderRadius.circular(28),
          boxShadow: const [BoxShadow(color: Color(0x66F59E0B), blurRadius: 20, offset: Offset(0, 6), spreadRadius: -4)],
        ),
        child: Material(
          type: MaterialType.transparency,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Center(child: Text(text, style: context.tt.titleMedium?.copyWith(color: C.forest900))),
          ),
        ),
      );
}

class _Crown extends StatelessWidget {
  const _Crown();
  @override
  Widget build(BuildContext context) => Container(
        width: 84,
        height: 84,
        decoration: BoxDecoration(
          gradient: Brushes.gold,
          borderRadius: BorderRadius.circular(28),
          boxShadow: const [BoxShadow(color: Color(0x88F59E0B), blurRadius: 30, offset: Offset(0, 8), spreadRadius: -6)],
        ),
        child: const Icon(Icons.workspace_premium_rounded, size: 46, color: C.forest900),
      );
}

class _PerkRow extends StatelessWidget {
  const _PerkRow(this.p);
  final (IconData, Color, String, String) p;
  @override
  Widget build(BuildContext context) => Row(children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(color: p.$2.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(12)),
          child: Icon(p.$1, size: 20, color: p.$2),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p.$3, style: context.tt.titleSmall?.copyWith(color: Colors.white)),
            Text(p.$4, style: context.tt.bodySmall?.copyWith(color: Colors.white.withValues(alpha: 0.62))),
          ]),
        ),
        const Icon(Icons.check_rounded, size: 18, color: C.lime400),
      ]);
}

class _PlanCard extends StatelessWidget {
  const _PlanCard(this.p, this.selected, this.onTap);
  final ProPlan p;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Material(
            color: Colors.white.withValues(alpha: selected ? 0.12 : 0.05),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
              side: BorderSide(width: selected ? 2 : 1, color: selected ? C.proGold : Colors.white.withValues(alpha: 0.18)),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text(p.title, style: context.tt.titleMedium?.copyWith(color: Colors.white))),
                    Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: selected ? C.proGold : Colors.white.withValues(alpha: 0.15)),
                      child: selected ? const Icon(Icons.check_rounded, size: 14, color: C.forest900) : null,
                    ),
                  ]),
                  const SizedBox(height: 8),
                  Text(p.price, style: context.tt.headlineSmall?.copyWith(color: Colors.white)),
                  Text('per ${p.period}', style: context.tt.bodySmall?.copyWith(color: Colors.white60)),
                  const SizedBox(height: 6),
                  Text(p.savePercent != null ? 'Just ${p.perMonth}' : 'Billed monthly',
                      style: context.tt.labelMedium?.copyWith(color: p.savePercent != null ? C.lime400 : Colors.white60)),
                ]),
              ),
            ),
          ),
        ),
        if (p.savePercent != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(gradient: Brushes.gold, borderRadius: BorderRadius.circular(20)),
            child: Text('SAVE ${p.savePercent}%', style: context.tt.labelSmall?.copyWith(fontWeight: FontWeight.w800, color: C.forest900)),
          ),
      ]);
}

class _ProActive extends StatelessWidget {
  const _ProActive({this.trial, required this.onClose, this.simulated = true});
  final PurchaseSuccess? trial;
  final VoidCallback onClose;
  final bool simulated;
  @override
  Widget build(BuildContext context) {
    final t = trial;
    final sub = t == null || t.trialEndsMillis == 0
        ? 'All Pro features are unlocked.'
        : '${t.plan.title} plan · free trial until ${DateFormat('d MMM yyyy').format(DateTime.fromMillisecondsSinceEpoch(t.trialEndsMillis))}';
    return ListView(padding: const EdgeInsets.all(24), children: [
      const SizedBox(height: 16),
      const Center(child: _Crown()),
      const SizedBox(height: 20),
      Text("You're Pro", textAlign: TextAlign.center, style: context.tt.headlineLarge?.copyWith(color: Colors.white)),
      const SizedBox(height: 8),
      Text(sub, textAlign: TextAlign.center, style: context.tt.bodyLarge?.copyWith(color: Colors.white.withValues(alpha: 0.75))),
      const SizedBox(height: 24),
      for (final p in _perks) Padding(padding: const EdgeInsets.only(bottom: 12), child: _PerkRow(p)),
      const SizedBox(height: 16),
      _GoldButton('Continue', onClose),
      const SizedBox(height: 8),
      if (simulated)
        Text('Simulated unlock — test build, no payment taken.',
            textAlign: TextAlign.center, style: context.tt.labelSmall?.copyWith(color: Colors.white.withValues(alpha: 0.45))),
    ]);
  }
}
