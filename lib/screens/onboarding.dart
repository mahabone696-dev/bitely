import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../services/auth.dart';
import '../state/providers.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';
import '../widgets/glass.dart';

const _pages = [
  ('Snap · Scan · Search', 'Log a meal in seconds',
      'Point your camera at a plate, scan a barcode, or search — KCALORA estimates calories and macros for you.'),
  ('Built around you', 'Targets that fit your body',
      'Tell us your height, weight and goal. We calculate calories and macros with the Mifflin-St Jeor method.'),
  ('Everything in one place', 'Water, fasting, weight & recipes',
      'Track hydration, run fasting timers, follow your weight trend and plan meals for the week.'),
];

class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});
  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeState();
}

class _WelcomeState extends ConsumerState<WelcomeScreen> {
  final _pager = PageController();
  int _page = 0;

  Future<void> _go(String mode) async {
    await ref.read(settingsProvider.notifier).update((s) => s.copyWith(onboardingSeen: true));
    if (mounted) context.go('/auth?mode=$mode');
  }

  @override
  void dispose() {
    _pager.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final last = _page == _pages.length - 1;
    final white72 = Colors.white.withValues(alpha: 0.72);
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: Brushes.hero),
        child: Stack(children: [
          const Positioned.fill(child: CustomPaint(painter: GlowScenery(seed: 9))),
          Positioned(right: -90, top: -60, child: _blob(320, C.lime.withValues(alpha: 0.12))),
          Positioned(left: -120, top: 320, child: _blob(300, C.teal.withValues(alpha: 0.08))),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: Column(children: [
                Row(children: [
                  const BitelyLogo(size: 36),
                  const SizedBox(width: 10),
                  Text('KCALORA', style: context.tt.titleLarge?.copyWith(color: Colors.white)),
                  const Spacer(),
                  TextButton(
                      onPressed: () => _go('signin'),
                      child: Text('Sign in', style: TextStyle(color: Colors.white.withValues(alpha: 0.85)))),
                ]),
                Expanded(
                  child: PageView.builder(
                    controller: _pager,
                    itemCount: _pages.length,
                    onPageChanged: (i) => setState(() => _page = i),
                    itemBuilder: (_, i) => Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      SizedBox(height: 280, child: Center(child: _art(i))),
                      const SizedBox(height: 24),
                      Text(_pages[i].$1.toUpperCase(), style: context.tt.labelLarge?.copyWith(color: C.lime400)),
                      const SizedBox(height: 8),
                      Text(_pages[i].$2,
                          textAlign: TextAlign.center, style: context.tt.headlineLarge?.copyWith(color: Colors.white)),
                      const SizedBox(height: 10),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(_pages[i].$3, textAlign: TextAlign.center, style: context.tt.bodyLarge?.copyWith(color: white72)),
                      ),
                    ]),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    for (var i = 0; i < _pages.length; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        height: 8,
                        width: _page == i ? 24 : 8,
                        decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(4),
                            color: _page == i ? C.lime400 : Colors.white.withValues(alpha: 0.25)),
                      ),
                  ]),
                ),
                SizedBox(
                  width: double.infinity,
                  child: GradientButton(last ? 'Get started' : 'Next',
                      onPressed: () => last
                          ? _go('signup')
                          : _pager.nextPage(duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic)),
                ),
                TextButton(
                  onPressed: () => _go(last ? 'signin' : 'signup'),
                  child: Text(last ? 'I already have an account' : 'Skip',
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.6))),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _art(int page) {
    final w65 = Colors.white.withValues(alpha: 0.65);
    switch (page) {
      case 0:
        return GradientRing(
          fraction: 0.72,
          diameter: 230,
          stroke: 20,
          track: Colors.white.withValues(alpha: 0.10),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('1,440', style: context.tt.displaySmall?.copyWith(color: Colors.white)),
            Text('of 2,000 kcal', style: context.tt.bodyMedium?.copyWith(color: w65)),
            const SizedBox(height: 10),
            Row(mainAxisSize: MainAxisSize.min, children: [
              for (final c in [C.protein, C.carbs, C.fat])
                Container(
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: 22,
                    height: 6,
                    decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
            ]),
          ]),
        );
      case 1:
        return Stack(alignment: Alignment.center, children: [
          GradientRing(
              fraction: 0.9,
              diameter: 240,
              stroke: 14,
              track: Colors.white.withValues(alpha: 0.08),
              colors: const [C.protein, C.carbs, C.fat, C.protein]),
          GradientRing(fraction: 0.7, diameter: 190, stroke: 14, track: Colors.white.withValues(alpha: 0.08)),
          Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.track_changes_rounded, size: 40, color: C.lime400),
            const SizedBox(height: 6),
            Text('1,360 kcal', style: context.tt.titleLarge?.copyWith(color: Colors.white)),
            Text('136 P · 112 C · 41 F', style: context.tt.labelMedium?.copyWith(color: w65)),
          ]),
        ]);
      default:
        return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          _bubble(Icons.water_drop_rounded, C.water, 88),
          const SizedBox(width: 14),
          Column(mainAxisSize: MainAxisSize.min, children: [
            _bubble(Icons.timer_rounded, C.fast, 104),
            const SizedBox(height: 14),
            _bubble(Icons.menu_book_rounded, C.recipe, 76),
          ]),
          const SizedBox(width: 14),
          _bubble(Icons.monitor_weight_rounded, C.weight, 88),
        ]);
    }
  }

  Widget _bubble(IconData i, Color tint, double s) => Container(
        width: s,
        height: s,
        decoration: BoxDecoration(color: tint.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(s / 3)),
        child: Icon(i, size: s * 0.45, color: tint),
      );
}

/// Soft neon bloom (radial fade).
Widget _blob(double s, Color c) => Container(
    width: s, height: s, decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [c, c.withValues(alpha: 0)])));

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key, this.signUp = true});
  final bool signUp;
  @override
  ConsumerState<AuthScreen> createState() => _AuthState();
}

class _AuthState extends ConsumerState<AuthScreen> {
  late bool _signUp = widget.signUp;
  final _name = TextEditingController(), _email = TextEditingController(), _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void didUpdateWidget(AuthScreen old) {
    super.didUpdateWidget(old);
    if (old.signUp != widget.signUp) _signUp = widget.signUp;
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _afterSession() {
    final s = ref.read(settingsProvider);
    if (!mounted) return;
    context.go(s.goalsConfigured ? '/today' : '/goals');
  }

  Future<void> _submit() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    final auth = ref.read(authProvider);
    AuthResult r;
    try {
      r = _signUp
          ? await auth.signUp(_name.text, _email.text, _password.text)
          : await auth.signIn(_email.text, _password.text);
    } catch (e) {
      r = AuthError('Something went wrong on this device ($e). Please try again.');
    }
    if (!mounted) return;
    setState(() => _busy = false);
    switch (r) {
      case AuthSuccess():
        _afterSession();
      case AuthError(:final message):
        setState(() => _error = message);
    }
  }

  Future<void> _guest() async {
    await ref.read(settingsProvider.notifier).continueAsGuest();
    _afterSession();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.bx.isDark;
    return Scaffold(
      body: SafeArea(
        child: AutofillGroup(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            children: [
              Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(gradient: dark ? Brushes.heroDark : Brushes.hero, borderRadius: BorderRadius.circular(28)),
                child: Stack(children: [
                  const Positioned.fill(child: CustomPaint(painter: GlowScenery(seed: 4))),
                  Positioned(right: -60, top: -50, child: _blob(200, C.lime.withValues(alpha: 0.12))),
                  Padding(
                    padding: const EdgeInsets.all(22),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const BitelyLogo(size: 48),
                      const SizedBox(height: 16),
                      Text(_signUp ? 'Create your account' : 'Welcome back',
                          style: context.tt.headlineMedium?.copyWith(color: Colors.white)),
                      Text(_signUp ? 'Save your goals and progress on this device.' : 'Sign in to pick up where you left off.',
                          style: context.tt.bodyMedium?.copyWith(color: Colors.white.withValues(alpha: 0.72))),
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: 16),
              PillSegmented(
                  options: const ['Create account', 'Sign in'],
                  selected: _signUp ? 0 : 1,
                  onSelect: (i) => setState(() {
                        _signUp = i == 0;
                        _error = null;
                      })),
              const SizedBox(height: 16),
              if (_signUp) ...[
                BitelyTextField(controller: _name, label: 'Your name', autofillHints: const [AutofillHints.name]),
                const SizedBox(height: 16),
              ],
              BitelyTextField(
                  controller: _email,
                  label: 'Email',
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email]),
              const SizedBox(height: 16),
              BitelyTextField(
                  controller: _password,
                  label: 'Password',
                  obscure: true,
                  autofillHints: [_signUp ? AutofillHints.newPassword : AutofillHints.password]),
              if (_signUp)
                Padding(
                  padding: const EdgeInsets.only(left: 4, top: 8),
                  child: Text('At least 8 characters, with a letter and a number.',
                      style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
                ),
              if (_error != null) ...[
                const SizedBox(height: 16),
                InfoBanner(
                  title: "Couldn't ${_signUp ? 'create account' : 'sign in'}",
                  text: _error!,
                  container: context.cs.errorContainer,
                  content: context.cs.onErrorContainer,
                  accent: context.cs.error,
                ),
              ],
              const SizedBox(height: 16),
              GradientButton(_busy ? 'Please wait…' : (_signUp ? 'Create account' : 'Sign in'),
                  loading: _busy, onPressed: _submit),
              const SizedBox(height: 16),
              Row(children: [
                const Expanded(child: Divider()),
                Text('  or  ', style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
                const Expanded(child: Divider()),
              ]),
              const SizedBox(height: 16),
              SecondaryButton('Continue as guest', onPressed: _busy ? null : _guest),
              const SizedBox(height: 20),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.lock_rounded, size: 14, color: context.cs.onSurfaceVariant),
                const SizedBox(width: 6),
                Flexible(
                  child: Text('Stored only on this device · password is salted & hashed',
                      style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}
