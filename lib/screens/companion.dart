import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/theme.dart';
import '../services/ai_http.dart';
import '../services/companion.dart';
import '../services/food_ai.dart';
import '../state/providers.dart';
import '../widgets/common.dart';
import '../widgets/skills.dart';
import '../services/skills.dart';
import '../widgets/companion.dart';
import '../widgets/glass.dart';
import '../widgets/pro.dart';

/// Pro: pick one of the 13 neon companions, make one from a selfie, rename it, or re-generate.
class CompanionScreen extends ConsumerStatefulWidget {
  const CompanionScreen({super.key, this.picker});
  /// Injected in tests instead of the system camera / gallery.
  final Future<Uint8List?> Function(ImageSource source)? picker;
  @override
  ConsumerState<CompanionScreen> createState() => _CompanionScreenState();
}

class _CompanionScreenState extends ConsumerState<CompanionScreen> {
  bool busy = false;
  String? error;
  String? notice;
  late final TextEditingController name;

  @override
  void initState() {
    super.initState();
    name = TextEditingController(text: ref.read(companionProvider)?.name ?? '');
  }

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<Uint8List?> _pick(ImageSource src) async {
    if (widget.picker != null) return widget.picker!(src);
    final x = await ImagePicker()
        .pickImage(source: src, preferredCameraDevice: CameraDevice.front, maxWidth: 1600, maxHeight: 1600, imageQuality: 90);
    return x?.readAsBytes();
  }

  Future<void> _generate(ImageSource src) async {
    setState(() {
      error = null;
      notice = null;
    });
    final bytes = await _pick(src);
    if (bytes == null || !mounted) return;
    setState(() => busy = true);
    try {
      final prepared = await ImagePrep.prepare(bytes);
      final g = await ref.read(companionGeneratorProvider).generate(prepared.jpeg, prepared.fingerprint);
      String? path;
      if (g.portraitPng != null) {
        final dir = Directory(p.join((await getApplicationDocumentsDirectory()).path, 'companion'));
        await dir.create(recursive: true);
        final f = File(p.join(dir.path, 'portrait_${DateTime.now().millisecondsSinceEpoch}.png'));
        await f.writeAsBytes(g.portraitPng!);
        path = f.path;
      }
      final old = ref.read(companionProvider);
      final n = name.text.trim().isNotEmpty ? name.text.trim() : g.species.label;
      await ref.read(companionProvider.notifier).set(Companion(
            name: n,
            species: g.species,
            bodyColor: g.bodyColor,
            source: g.isMock ? CompanionSource.demo : CompanionSource.ai,
            imagePath: path,
            createdAtMillis: DateTime.now().millisecondsSinceEpoch,
          ));
      if (old?.imagePath != null && old!.imagePath != path) {
        try {
          File(old.imagePath!).deleteSync();
        } catch (_) {}
      }
      if (mounted) {
        name.text = n;
        setState(() => notice = g.notice);
        showSnack(context, '$n is ready! Active skill: ${g.species.skill.title}');
      }
    } catch (e) {
      if (mounted) setState(() => error = e is StateError ? e.message : '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isPro = ref.watch(isProProvider);
    final s = ref.watch(settingsProvider);
    final c = ref.watch(companionProvider);
    final ctl = ref.read(companionProvider.notifier);
    void back() => context.canPop() ? context.pop() : context.go('/more');

    if (!isPro) {
      return Scaffold(
        body: PageList(children: [
          ScreenHeader(eyebrow: 'Train together. Level up together.', title: 'Companion', onBack: back),
          BitelyCard(
            gradient: Brushes.hero,
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              _PickerGrid(species: CompanionSpecies.pickerOrder.take(6).toList(), current: null, onPick: (_) => openPaywall(context, 'companion'), locked: true),
              const SizedBox(height: 16),
              Text('A companion for the journey', style: context.tt.headlineSmall),
              const SizedBox(height: 6),
              Text(
                'Nine fantasy heroes and four spirits, or one made from your selfie. Your companion cheers your streaks, celebrates goals and unlocks a special skill.',
                textAlign: TextAlign.center,
                style: context.tt.bodyMedium?.copyWith(color: context.cs.onSurfaceVariant),
              ),
            ]),
          ),
          BitelyCard(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text('Companion Skills', style: context.tt.titleLarge),
                const SizedBox(width: 8),
                const ProBadge(),
              ]),
              const SizedBox(height: 4),
              Text('Each companion unlocks one special skill. The skill of the companion you choose is active.',
                  style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
              const SizedBox(height: 12),
              for (final sp in CompanionSpecies.pickerOrder)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: SkillListRow(skill: sp.skill, locked: true, onTap: () => openPaywall(context, 'skills')),
                ),
            ]),
          ),
          ProUpsellCard(
              title: 'Unlock your Companion',
              text: 'Included with KCALORA Pro with all 13 Companion Skills, unlimited recipes, full-week plans and 30-day insights.',
              onTap: () => openPaywall(context, 'companion')),
        ]),
      );
    }

    return Scaffold(
      body: PageList(children: [
        ScreenHeader(
          eyebrow: 'Train together. Level up together.',
          title: 'Choose your companion',
          onBack: back,
          trailing: c == null ? null : const Padding(padding: EdgeInsets.only(left: 8), child: Sparkle(size: 18)),
        ),
        // ---- Picker: 9 heroes, then 4 spirits
        _GroupLabel('Heroes', '${CompanionSpecies.pickerOrder.where((v) => v.isHuman).length}'),
        _PickerGrid(species: CompanionSpecies.pickerOrder.where((v) => v.isHuman).toList(), current: c, onPick: (sp) => _choose(sp, c)),
        _GroupLabel('Spirits', '${CompanionSpecies.pickerOrder.where((v) => !v.isHuman).length}'),
        _PickerGrid(species: CompanionSpecies.pickerOrder.where((v) => !v.isHuman).toList(), current: c, onPick: (sp) => _choose(sp, c)),
        // ---- Current companion
        BitelyCard(
          gradient: Brushes.hero,
          glow: c == null ? null : Color(c.species.neon),
          padding: const EdgeInsets.all(18),
          child: c == null
              ? Row(children: [
                  CompanionAvatar(companion: Companion.preset(CompanionSpecies.knight), size: 72, animate: false, badge: false),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('No companion yet', style: context.tt.titleLarge),
                      const SizedBox(height: 2),
                      Text('Tap a portrait above, or make one from your selfie.', style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
                    ]),
                  ),
                ])
              : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  CompanionAvatar(companion: c, mood: CompanionMood.celebrate, size: 112),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('ACTIVE COMPANION', style: context.tt.labelSmall?.copyWith(color: C.lime, letterSpacing: 1.2, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Row(children: [
                        Flexible(child: Text(c.name, style: context.tt.headlineMedium, overflow: TextOverflow.ellipsis)),
                        const SizedBox(width: 8),
                        if (c.isDemo) const DemoBadge() else if (c.source == CompanionSource.ai) const DemoBadge(label: 'AI portrait'),
                      ]),
                      const SizedBox(height: 4),
                      Text(c.source == CompanionSource.ai ? 'AI-painted ${c.species.label}' : c.species.blurb,
                          style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
                      const SizedBox(height: 10),
                      InkWell(
                        onTap: () => context.push('/more/skill'),
                        borderRadius: BorderRadius.circular(12),
                        child: Row(children: [
                          SkillMedallion(c.species.skill, size: 30),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('SKILL', style: context.tt.labelSmall?.copyWith(color: context.cs.onSurfaceVariant, letterSpacing: 1, fontSize: 9.5)),
                              Text(c.species.skill.title, style: context.tt.titleSmall?.copyWith(color: skillColor(c.species.skill))),
                            ]),
                          ),
                          Icon(Icons.chevron_right_rounded, size: 18, color: context.cs.onSurfaceVariant),
                        ]),
                      ),
                    ]),
                  ),
                ]),
        ),
        // ---- Generate
        BitelyCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const TintedIcon(Icons.auto_awesome_rounded, C.teal, size: 36, circle: true),
              const SizedBox(width: 12),
              Expanded(
                child: Text(c?.source == CompanionSource.ai || c?.isDemo == true ? 'Re-generate from a new selfie' : 'Or make one from your selfie',
                    style: context.tt.titleLarge),
              ),
            ]),
            const SizedBox(height: 14),
            s.imageConfigured
                ? (AiHttp.isGeminiHost(s.imageBaseUrl)
                    ? InfoBanner(
                        icon: Icons.auto_awesome_rounded,
                        accent: C.teal,
                        title: 'Gemini · ${s.aiImageModel}',
                        text:
                            "Gemini paints a portrait in your companion's style. It can't take a photo as input here, so your selfie is not sent. Gemini image models need a paid plan; on a free key you get a demo companion instead.")
                    : InfoBanner(
                        icon: Icons.auto_awesome_rounded,
                        accent: C.teal,
                        title: 'Live · ${s.aiImageModel}',
                        text: 'Your selfie is sent to the image endpoint you set in Settings to paint an original portrait.'))
                : const InfoBanner(
                    icon: Icons.science_rounded,
                    title: 'Demo mode · on-device',
                    text:
                        "No image model connected, so KCALORA picks one of its companions from your photo instead of painting a new one. The selfie never leaves the phone and isn't kept."),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                child: GradientButton(busy ? 'Painting…' : 'Take selfie',
                    icon: Icons.photo_camera_front_rounded, loading: busy, onPressed: busy ? null : () => _generate(ImageSource.camera)),
              ),
              const SizedBox(width: 10),
              Expanded(
                  child: SecondaryButton('Gallery', icon: Icons.image_rounded, onPressed: busy ? null : () => _generate(ImageSource.gallery))),
            ]),
            if (error != null) ...[
              const SizedBox(height: 10),
              Text(error!, style: context.tt.bodySmall?.copyWith(color: context.cs.error)),
            ],
            if (notice != null) ...[
              const SizedBox(height: 10),
              Text(notice!, style: context.tt.bodySmall?.copyWith(color: context.cs.tertiary)),
            ],
          ]),
        ),
        if (c != null) ...[
          // ---- Personalise
          BitelyCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Personalise', style: context.tt.titleLarge),
              const SizedBox(height: 12),
              BitelyTextField(controller: name, label: 'Name', onChanged: (v) => ctl.rename(v)),
              const SizedBox(height: 16),
              Text('Moods', style: context.tt.titleSmall),
              const SizedBox(height: 2),
              Text('How ${c.name} reacts to your day', style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                child: Row(children: [
                  for (final (m, label) in const [
                    (CompanionMood.celebrate, 'Streak'),
                    (CompanionMood.goalHit, 'Goal hit'),
                    (CompanionMood.cheer, 'On track'),
                    (CompanionMood.nudge, 'Nudge'),
                    (CompanionMood.sleepy, 'Night'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 14),
                      child: Column(children: [
                        CompanionAvatar(companion: c, mood: m, size: 54, animate: false),
                        const SizedBox(height: 8),
                        Text(label, style: context.tt.labelSmall?.copyWith(color: context.cs.onSurfaceVariant)),
                      ]),
                    ),
                ]),
              ),
            ]),
          ),
        ],
        // ---- Advanced
        BitelyCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('AI portraits', style: context.tt.titleMedium),
            const SizedBox(height: 2),
            Text('Uses the image server, key and model from Settings → AI. Nothing is sent in demo mode.',
                style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
            const SizedBox(height: 8),
            Text('Image model: ${s.aiImageModel}',
                style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
            if (c != null) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: SecondaryButton('Say goodbye to ${c.name}', icon: Icons.waving_hand_rounded, onPressed: () async {
                  final path = c.imagePath;
                  await ctl.set(null);
                  if (path != null) {
                    try {
                      File(path).deleteSync();
                    } catch (_) {}
                  }
                  if (mounted) name.clear();
                }),
              ),
            ],
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text('All companions are original KCALORA characters.', style: context.tt.labelSmall?.copyWith(color: context.cs.onSurfaceVariant)),
        ),
      ]),
    );
  }

  Future<void> _choose(CompanionSpecies sp, Companion? old) async {
    if (old?.species == sp && old?.source != CompanionSource.ai) return;
    if (!await confirmCompanionSwitch(context, old, sp) || !mounted) return;
    final keepName = old != null && old.name.trim().isNotEmpty && old.name != old.species.label;
    await ref.read(companionProvider.notifier).set(Companion.preset(sp, name: keepName ? old.name : null));
    if (old?.imagePath != null) {
      try {
        File(old!.imagePath!).deleteSync();
      } catch (_) {}
    }
    if (!mounted) return;
    name.text = ref.read(companionProvider)?.name ?? '';
    if (old != null) showSnack(context, '${sp.skill.title} is now your active skill');
  }
}

class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.title, this.count);
  final String title, count;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6, left: 2),
        child: Row(children: [
          Text(title, style: context.tt.titleLarge),
          const SizedBox(width: 8),
          Text(count, style: context.tt.titleMedium?.copyWith(color: context.cs.onSurfaceVariant)),
        ]),
      );
}

/// Three-up grid of framed portrait cards.
class _PickerGrid extends StatelessWidget {
  const _PickerGrid({required this.species, required this.current, required this.onPick, this.locked = false});
  final List<CompanionSpecies> species;
  final Companion? current;
  final ValueChanged<CompanionSpecies> onPick;
  final bool locked;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        const perRow = 3, gap = 12.0;
        final w = (box.maxWidth - gap * (perRow - 1)) / perRow;
        return Wrap(spacing: gap, runSpacing: gap, children: [
          for (final sp in species)
            SizedBox(
              width: w,
              child: _SpeciesChoice(
                species: sp,
                selected: current?.species == sp && current?.source != CompanionSource.ai,
                locked: locked,
                onTap: () => onPick(sp),
              ),
            ),
        ]);
      });
}

/// Portrait card: cropped-to-fill art in a rounded glass frame with a neon edge in the character's colour.
/// Selected = bright lime → teal ring, stronger glow and a check.
class _SpeciesChoice extends StatelessWidget {
  const _SpeciesChoice({required this.species, required this.selected, required this.onTap, this.locked = false});
  final CompanionSpecies species;
  final bool selected, locked;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final neon = Color(species.neon);
    const r = 20.0;
    final card = AspectRatio(
      aspectRatio: 0.68,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(r),
          gradient: selected ? Brushes.accent : null,
          border: selected ? null : Border.all(color: neon.withValues(alpha: 0.42), width: 1.2),
          boxShadow: selected
              ? [...neonGlow(C.lime, strength: 1.1, blur: 18), ...neonGlow(C.teal, strength: 0.5, blur: 26)]
              : [BoxShadow(color: neon.withValues(alpha: 0.16), blurRadius: 16, spreadRadius: -4)],
        ),
        padding: EdgeInsets.all(selected ? 2 : 0),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(selected ? r - 2 : r),
          child: Stack(fit: StackFit.expand, children: [
            const ColoredBox(color: Color(0xFF07080A)),
            Image.asset(species.asset,
                fit: BoxFit.cover, alignment: const Alignment(0, -0.3), filterQuality: FilterQuality.medium, gaplessPlayback: true, semanticLabel: species.label),
            // Bottom scrim for the name plate.
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x00000000), Color(0x00000000), Color(0xCC07080A), Color(0xF707080A)],
                  stops: [0, 0.38, 0.7, 1],
                ),
              ),
            ),
            if (locked) const ColoredBox(color: Color(0x33000000)),
            Positioned(
              left: 10,
              right: 8,
              bottom: 9,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(species.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.tt.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: Colors.white, height: 1.1)),
                const SizedBox(height: 3),
                Row(children: [
                  Dot(neon, 6),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(species.role,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.tt.labelSmall?.copyWith(color: Colors.white.withValues(alpha: 0.72), fontSize: 10)),
                  ),
                ]),
                const SizedBox(height: 5),
                SkillTag(species.skill, locked: locked),
              ]),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: locked
                  ? Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0x99000000), border: Border.all(color: const Color(0x40FFFFFF))),
                      child: const Icon(Icons.lock_rounded, size: 12, color: Colors.white),
                    )
                  : AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: selected ? Brushes.accent : null,
                        color: selected ? null : const Color(0x66000000),
                        border: selected ? null : Border.all(color: const Color(0x80FFFFFF), width: 1.4),
                        boxShadow: selected ? neonGlow(C.lime, blur: 10) : null,
                      ),
                      child: selected ? const Icon(Icons.check_rounded, size: 15, color: C.bg) : null,
                    ),
            ),
          ]),
        ),
      ),
    );
    return Semantics(
      button: true,
      selected: selected,
      label: species.label,
      child: GestureDetector(onTap: onTap, child: card),
    );
  }
}
