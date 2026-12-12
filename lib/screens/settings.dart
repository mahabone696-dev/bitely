import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/settings.dart';
import '../services/ai_http.dart';
import '../services/csv_export.dart';
import '../services/goal_calculator.dart';
import '../state/providers.dart';
import '../widgets/common.dart';
import '../widgets/pro.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});
  @override
  ConsumerState<SettingsScreen> createState() => _SettingsState();
}

class _SettingsState extends ConsumerState<SettingsScreen> {
  String? exportMessage;
  bool exporting = false;

  Future<void> _export() async {
    setState(() => exporting = true);
    try {
      final rows = await ref.read(foodRepoProvider).all();
      final n = await exportAndShare(rows);
      if (mounted) setState(() => exportMessage = 'Exported $n entries');
    } catch (e) {
      if (mounted) setState(() => exportMessage = 'Export failed: $e');
    } finally {
      if (mounted) setState(() => exporting = false);
    }
  }

  Future<void> _signOut() async {
    await ref.read(settingsProvider.notifier).signOut();
    if (mounted) context.go('/auth?mode=signin');
  }

  Future<void> _deleteAccount() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete account?'),
        content: const Text('Your account, food log, weigh-ins, fasts, water, recipes, meal plan and goals are removed from this '
            'phone. This cannot be undone. An active subscription is not cancelled; manage it in your store settings.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(settingsProvider.notifier).deleteAccount();
    if (mounted) context.go('/auth?mode=signup');
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsProvider);
    final isPro = ref.watch(isProProvider);
    final ctl = ref.read(settingsProvider.notifier);
    return Scaffold(
      body: PageList(gap: 16, padding: const EdgeInsets.fromLTRB(16, 8, 16, 120), children: [
        ScreenHeader(eyebrow: 'Personalise KCALORA', title: 'Settings', onBack: () => context.pop()),
        // ---- Account
        BitelyCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: const BoxDecoration(gradient: Brushes.accent, shape: BoxShape.circle),
                child: Text(s.userName.isEmpty ? 'G' : s.userName.characters.first.toUpperCase(),
                    style: context.tt.titleLarge?.copyWith(color: Colors.white)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Flexible(
                        child: Text(s.isGuest ? 'Guest' : (s.userName.isEmpty ? 'KCALORA user' : s.userName),
                            style: context.tt.titleMedium, overflow: TextOverflow.ellipsis)),
                    if (isPro) ...[const SizedBox(width: 8), const ProBadge(locked: false)],
                  ]),
                  Text(s.isGuest ? 'Not signed in · data stays on this device' : s.userEmail,
                      style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
                ]),
              ),
            ]),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: s.isGuest
                  ? GradientButton('Create an account', onPressed: () => context.push('/auth?mode=signup'))
                  : SecondaryButton('Sign out', onPressed: _signOut),
            ),
            if (!s.isGuest && s.userId >= 0)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: _deleteAccount,
                  style: TextButton.styleFrom(foregroundColor: C.danger),
                  child: const Text('Delete account'),
                ),
              ),
          ]),
        ),
        // ---- Subscription
        if (ref.watch(isProProvider))
          BitelyCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _CardTitle(Icons.workspace_premium_rounded, C.proGoldDeep, 'KCALORA Pro', _proStatus(s)),
              const SizedBox(height: 12),
              Text(
                  ref.read(billingProvider).isSimulated
                      ? 'Test build: this unlock is simulated locally. Real subscriptions will be managed by Google Play / the App Store.'
                      : 'Manage or cancel your subscription in Google Play / App Store settings.',
                  style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
              if (ref.read(billingProvider).isSimulated) ...[
                const SizedBox(height: 12),
                SizedBox(
                    width: double.infinity,
                    child: SecondaryButton('End simulated subscription', onPressed: () => ref.read(billingProvider).cancel())),
              ],
            ]),
          )
        else
          ProUpsellCard(
              title: 'Unlock KCALORA Pro',
              text: 'Unlimited recipes, full-week plans, 30-day insights, custom macros and export.',
              onTap: () => openPaywall(context, 'settings')),
        // ---- Goals
        BitelyCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _CardTitle(Icons.track_changes_rounded, context.cs.primary, 'Goals & body profile',
                s.goalsConfigured ? _profileLine(s) : 'Not set up yet — using default targets'),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(flex: 13, child: _GoalChip('Calories', thousands(s.calorieGoal), 'kcal', context.cs.primary)),
              const SizedBox(width: 8),
              Expanded(flex: 10, child: _GoalChip('Protein', '${s.proteinGoalG}', 'g', C.protein)),
              const SizedBox(width: 8),
              Expanded(flex: 10, child: _GoalChip('Carbs', '${s.carbsGoalG}', 'g', C.carbs)),
              const SizedBox(width: 8),
              Expanded(flex: 10, child: _GoalChip('Fat', '${s.fatGoalG}', 'g', C.fat)),
            ]),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: GradientButton(s.goalsConfigured ? 'Recalculate my targets' : 'Set up my body goal',
                  onPressed: () => context.push('/goals?edit=true')),
            ),
            const SizedBox(height: 14),
            if (isPro) ...[
              Text('Fine-tune by hand', style: context.tt.titleSmall),
              const SizedBox(height: 10),
              _IntField('Calories', s.calorieGoal, 'kcal', (v) => ctl.update((x) => x.copyWith(calorieGoal: v)), null, 800, 10000),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: _IntField('Protein', s.proteinGoalG, 'g', (v) => ctl.update((x) => x.copyWith(proteinGoalG: v)), C.protein)),
                const SizedBox(width: 8),
                Expanded(child: _IntField('Carbs', s.carbsGoalG, 'g', (v) => ctl.update((x) => x.copyWith(carbsGoalG: v)), C.carbs)),
                const SizedBox(width: 8),
                Expanded(child: _IntField('Fat', s.fatGoalG, 'g', (v) => ctl.update((x) => x.copyWith(fatGoalG: v)), C.fat)),
              ]),
            ] else
              ProLockRow(title: 'Custom macro targets', text: 'Edit calories and macros by hand', onTap: () => openPaywall(context, 'macros')),
          ]),
        ),
        // ---- Data
        BitelyCard(
          onTap: exporting ? null : () => isPro ? _export() : openPaywall(context, 'export'),
          child: Row(children: [
            const TintedIcon(Icons.ios_share_rounded, C.weight),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Export food log', style: context.tt.titleMedium),
                Text(exporting ? 'Preparing CSV…' : (exportMessage ?? 'Download every entry as a CSV file'),
                    style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
              ]),
            ),
            if (!isPro) const ProBadge(),
          ]),
        ),
        // ---- AI
        BitelyCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _CardTitle(Icons.auto_awesome_rounded, context.cs.tertiary, 'AI', 'Photo calories + companion portraits'),
            const SizedBox(height: 12),
            _StatusPill(s.aiConfigured, 'Photo scan · ${s.aiModel}'),
            const SizedBox(height: 6),
            _StatusPill(s.imageConfigured, 'Portraits · ${s.aiImageModel}', offLabel: 'Portraits · demo (on-device)'),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                  child: _PresetButton('Gemini (free key)', selected: isGeminiUrl(s.aiBaseUrl), onTap: () => _preset(ctl, s, gemini: true))),
              const SizedBox(width: 10),
              Expanded(child: _PresetButton('OpenAI', selected: isOpenAiUrl(s.aiBaseUrl), onTap: () => _preset(ctl, s, gemini: false))),
            ]),
            const SizedBox(height: 14),
            _TextSetting(
                label: 'API base URL (OpenAI-compatible)',
                initial: s.aiBaseUrl,
                keyboardType: TextInputType.url,
                onChanged: (v) => ctl.update((x) => x.copyWith(aiBaseUrl: v.trim()))),
            if (AiHttp.baseUrlProblem(s.aiBaseUrl) case final problem?)
              Padding(
                padding: const EdgeInsets.only(top: 6, left: 4),
                child: Text(problem, style: context.tt.bodySmall?.copyWith(color: context.cs.error)),
              ),
            const SizedBox(height: 12),
            _TextSetting(
                label: 'API key (stays on this device)',
                initial: s.aiApiKey,
                obscure: true,
                onChanged: (v) => ctl.update((x) => x.copyWith(aiApiKey: v.trim()))),
            const SizedBox(height: 12),
            _TextSetting(
                label: 'Vision / chat model (e.g. gemini-3.8-flash)',
                initial: s.aiModel,
                onChanged: (v) => ctl.update((x) => x.copyWith(aiModel: v.trim()))),
            const SizedBox(height: 12),
            _TextSetting(
                label: 'Image model (paid: e.g. gemini-3.1-flash-lite-image)',
                initial: s.aiImageModel,
                onChanged: (v) => ctl.update((x) => x.copyWith(aiImageModel: v.trim()))),
            const SizedBox(height: 4),
            Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: EdgeInsets.zero,
                title: Text('Different server for images (optional)', style: context.tt.titleSmall),
                children: [
                  _TextSetting(
                      label: 'Image API base URL (blank = same as above)',
                      initial: s.aiImageBaseUrl,
                      keyboardType: TextInputType.url,
                      onChanged: (v) => ctl.update((x) => x.copyWith(aiImageBaseUrl: v.trim()))),
                  const SizedBox(height: 12),
                  _TextSetting(
                      label: 'Image API key (blank = same key)',
                      initial: s.aiImageApiKey,
                      obscure: true,
                      onChanged: (v) => ctl.update((x) => x.copyWith(aiImageApiKey: v.trim()))),
                  const SizedBox(height: 8),
                ],
              ),
            ),
            SecondaryButton('Test connection (free)', icon: Icons.wifi_tethering_rounded, onPressed: () async {
              final msg = await AiHttp.testConnection(s.aiBaseUrl, s.aiApiKey);
              if (context.mounted) showSnack(context, msg);
            }),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
              decoration: BoxDecoration(color: context.cs.surfaceContainerHigh, borderRadius: BorderRadius.circular(16)),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Always use demo mock', style: context.tt.titleSmall),
                    Text('Ignore the key and use offline demo estimates + demo companions',
                        style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
                  ]),
                ),
                Switch(value: s.forceMock, onChanged: (v) => ctl.update((x) => x.copyWith(forceMock: v))),
              ]),
            ),
            const SizedBox(height: 12),
            Text('Default: Google Gemini. Paste a key from aistudio.google.com/apikey: photo calories run on the free tier. Portraits need a paid Gemini plan (Gemini has no free image generation); without it you get a demo companion. Any OpenAI-compatible provider works too. With no key, KCALORA stays in Demo mode. Your key is kept on this phone and only sent to the URL above.',
                style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          child: Text('KCALORA 0.1.0 (Flutter) · Nutrition values are estimates, not medical advice.',
              style: context.tt.labelSmall?.copyWith(color: context.cs.onSurfaceVariant)),
        ),
      ]),
    );
  }

  /// Fills base URL + models for a provider. The key is cleared when the provider changes so a key is never sent to the wrong host.
  void _preset(SettingsController ctl, UserSettings s, {required bool gemini}) {
    final had = s.aiApiKey.isNotEmpty || s.aiImageApiKey.isNotEmpty;
    ctl.update((x) => x.copyWith(
          aiBaseUrl: gemini ? kGeminiBaseUrl : kOpenAiBaseUrl,
          aiModel: gemini ? kGeminiVisionModel : 'gpt-4o',
          aiImageModel: gemini ? kGeminiImageModel : 'gpt-image-1',
          aiImageBaseUrl: '',
          aiImageApiKey: '',
          aiApiKey: (gemini ? isGeminiUrl(x.aiBaseUrl) : isOpenAiUrl(x.aiBaseUrl)) ? x.aiApiKey : '',
        ));
    if (had && (gemini ? !isGeminiUrl(s.aiBaseUrl) : !isOpenAiUrl(s.aiBaseUrl))) {
      showSnack(context, 'Switched provider: paste that provider’s API key.');
    }
  }

  String _proStatus(UserSettings s) {
    final name = s.proPlan.contains('annual') ? 'Annual plan' : 'Monthly plan';
    if (s.trialEndsMillis > DateTime.now().millisecondsSinceEpoch) {
      return '$name · free trial until ${DateFormat('d MMM').format(DateTime.fromMillisecondsSinceEpoch(s.trialEndsMillis))}';
    }
    return '$name · active';
  }

  String _profileLine(UserSettings s) {
    final age = DateTime.now().year - s.birthYear;
    String kg(double v) => s.imperial ? '${GoalCalculator.kgToLb(v).round()} lb' : '${v % 1 == 0 ? v.toInt() : v.toStringAsFixed(1)} kg';
    final dir = GoalDirection.of(s.direction);
    final goal = dir == GoalDirection.maintain ? 'maintain' : '${kg(s.weightKg)} → ${kg(s.weightGoalKg)}';
    return '$age yrs · ${s.heightCm.round()} cm · $goal · ${ActivityLevel.values[s.activity.clamp(0, 4)].label.toLowerCase()}';
  }
}

class _CardTitle extends StatelessWidget {
  const _CardTitle(this.icon, this.tint, this.title, this.subtitle);
  final IconData icon;
  final Color tint;
  final String title, subtitle;
  @override
  Widget build(BuildContext context) => Row(children: [
        TintedIcon(icon, tint),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: context.tt.titleMedium),
            Text(subtitle, style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
          ]),
        ),
      ]);
}

class _GoalChip extends StatelessWidget {
  const _GoalChip(this.label, this.value, this.unit, this.color);
  final String label, value, unit;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: context.tt.labelSmall?.copyWith(color: color), maxLines: 1),
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: ValueUnit(value, unit)),
        ]),
      );
}

class _PresetButton extends StatelessWidget {
  const _PresetButton(this.label, {required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => selected
      ? GradientButton(label, onPressed: onTap)
      : SecondaryButton(label, onPressed: onTap);
}

class _StatusPill extends StatelessWidget {
  const _StatusPill(this.connected, this.label, {this.offLabel = 'Photo scan · demo (on-device)'});
  final bool connected;
  final String label, offLabel;
  @override
  Widget build(BuildContext context) {
    final c = connected ? context.cs.primary : context.cs.tertiary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Dot(c, 8),
        const SizedBox(width: 8),
        Flexible(
          child: Text(connected ? 'Live · $label' : offLabel,
              style: context.tt.labelLarge?.copyWith(color: c), overflow: TextOverflow.ellipsis),
        ),
      ]),
    );
  }
}

/// Text field that owns its controller and pushes every change to settings.
class _TextSetting extends StatefulWidget {
  const _TextSetting({required this.label, required this.initial, required this.onChanged, this.obscure = false, this.keyboardType});
  final String label, initial;
  final ValueChanged<String> onChanged;
  final bool obscure;
  final TextInputType? keyboardType;
  @override
  State<_TextSetting> createState() => _TextSettingState();
}

class _TextSettingState extends State<_TextSetting> {
  late final c = TextEditingController(text: widget.initial);
  @override
  void didUpdateWidget(_TextSetting old) {
    super.didUpdateWidget(old);
    // A provider preset changes the value from outside; typing keeps `initial` equal to the text, so this is a no-op.
    if (widget.initial != old.initial && widget.initial != c.text) c.text = widget.initial;
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BitelyTextField(
      controller: c, label: widget.label, obscure: widget.obscure, keyboardType: widget.keyboardType, onChanged: widget.onChanged);
}

class _IntField extends StatefulWidget {
  const _IntField(this.label, this.value, this.suffix, this.onChanged, [this.accent, this.min = 0, this.max = 1000]);
  final String label, suffix;
  final int value;
  /// Only values in [min, max] are saved. While typing "1800" the field passes through 1, 18 and 180; those (and an
  /// empty field) are never written, so a half-typed or cleared field can't set a 0 kcal goal.
  final int min, max;
  final ValueChanged<int> onChanged;
  final Color? accent;
  @override
  State<_IntField> createState() => _IntFieldState();
}

class _IntFieldState extends State<_IntField> {
  late final c = TextEditingController(text: widget.value == 0 ? '' : '${widget.value}');
  @override
  void didUpdateWidget(_IntField old) {
    super.didUpdateWidget(old);
    final cur = int.tryParse(c.text) ?? 0;
    // Only follow changes made elsewhere (e.g. the goal wizard); never overwrite what the user is mid-way typing.
    if (old.value != widget.value && cur != widget.value) c.text = widget.value == 0 ? '' : '${widget.value}';
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BitelyTextField(
        controller: c,
        label: widget.label,
        suffix: widget.suffix,
        accent: widget.accent,
        digitsOnly: true,
        onChanged: (v) {
          final n = int.tryParse(v.length > 5 ? v.substring(0, 5) : v);
          if (n != null && n >= widget.min && n <= widget.max) widget.onChanged(n);
        },
      );
}
