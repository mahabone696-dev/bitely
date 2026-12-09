import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/theme.dart';
import '../services/companion.dart';
import '../services/food_ai.dart';
import '../state/providers.dart';
import '../widgets/common.dart';
import '../widgets/companion.dart';
import '../widgets/pro.dart';

/// Pro: make a storybook companion from a selfie, rename it, pick a spirit, or re-generate.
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
  late final TextEditingController name;
  late final TextEditingController model;

  @override
  void initState() {
    super.initState();
    name = TextEditingController(text: ref.read(companionProvider)?.name ?? '');
    model = TextEditingController(text: ref.read(companionStoreProvider).imageModel);
  }

  @override
  void dispose() {
    name.dispose();
    model.dispose();
    super.dispose();
  }

  Future<Uint8List?> _pick(ImageSource src) async {
    if (widget.picker != null) return widget.picker!(src);
    final x = await ImagePicker()
        .pickImage(source: src, preferredCameraDevice: CameraDevice.front, maxWidth: 1600, maxHeight: 1600, imageQuality: 90);
    return x?.readAsBytes();
  }

  Future<void> _generate(ImageSource src) async {
    setState(() => error = null);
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
      name.text = n;
      if (mounted) showSnack(context, '$n is ready to adventure with you!');
    } catch (e) {
      setState(() => error = '$e');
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
          ScreenHeader(eyebrow: 'Bitely Pro', title: 'Companion', onBack: back),
          BitelyCard(
            gradient: context.bx.hero,
            child: Column(children: [
              Wrap(alignment: WrapAlignment.center, spacing: 4, runSpacing: 4, children: [
                for (final sp in CompanionSpecies.pickerOrder)
                  CompanionAvatar(companion: Companion.preset(sp), mood: CompanionMood.idle, size: 72, animate: false),
              ]),
              const SizedBox(height: 12),
              Text('A friend for the journey', style: context.tt.headlineSmall?.copyWith(color: Colors.white)),
              const SizedBox(height: 6),
              Text(
                'Choose a knight, mage, ranger or healer, or a forest spirit. Or make one from your selfie. Your companion cheers your streaks, celebrates goals and gives gentle nudges.',
                textAlign: TextAlign.center,
                style: context.tt.bodyMedium?.copyWith(color: Colors.white.withValues(alpha: 0.85)),
              ),
            ]),
          ),
          ProUpsellCard(
              title: 'Unlock your Companion',
              text: 'Included with Bitely Pro, along with unlimited recipes, full-week plans and 30-day insights.',
              onTap: () => openPaywall(context, 'companion')),
        ]),
      );
    }

    return Scaffold(
      body: PageList(children: [
        ScreenHeader(eyebrow: 'Your storybook buddy', title: 'Companion', onBack: back),
        // ---- Stage
        BitelyCard(
          gradient: context.bx.hero,
          child: Column(children: [
            if (c == null) ...[
              CompanionAvatar(companion: Companion.preset(CompanionSpecies.knight), mood: CompanionMood.idle, size: 150),
              const SizedBox(height: 8),
              Text('No companion yet', style: context.tt.headlineSmall?.copyWith(color: Colors.white)),
              Text('Pick one below, or make one from your selfie.',
                  textAlign: TextAlign.center, style: context.tt.bodyMedium?.copyWith(color: Colors.white70)),
            ] else ...[
              CompanionAvatar(companion: c, mood: CompanionMood.celebrate, size: 170),
              const SizedBox(height: 6),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(c.name, style: context.tt.headlineMedium?.copyWith(color: Colors.white)),
                const SizedBox(width: 8),
                if (c.isDemo) const DemoBadge() else if (c.source == CompanionSource.ai) const DemoBadge(label: 'AI portrait'),
              ]),
              Text(c.source == CompanionSource.ai ? 'Painted from your selfie' : '${c.species.label} · ${c.species.blurb}',
                  style: context.tt.bodySmall?.copyWith(color: Colors.white70)),
            ],
          ]),
        ),
        // ---- Picker: 4 RPG heroes, then 4 forest spirits
        BitelyCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Choose your companion', style: context.tt.titleLarge),
            const SizedBox(height: 4),
            Text('Heroes', style: context.tt.titleSmall?.copyWith(color: context.cs.onSurfaceVariant)),
            const SizedBox(height: 8),
            _PickerGrid(
                species: CompanionSpecies.pickerOrder.where((v) => v.isHuman).toList(),
                current: c,
                onPick: (sp) => _choose(sp, c)),
            const SizedBox(height: 12),
            Text('Forest spirits', style: context.tt.titleSmall?.copyWith(color: context.cs.onSurfaceVariant)),
            const SizedBox(height: 8),
            _PickerGrid(
                species: CompanionSpecies.pickerOrder.where((v) => !v.isHuman).toList(),
                current: c,
                onPick: (sp) => _choose(sp, c)),
          ]),
        ),
        // ---- Generate
        BitelyCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(c?.source == CompanionSource.ai || c?.isDemo == true ? 'Re-generate from a new selfie' : 'Or make one from my photo', style: context.tt.titleLarge),
            const SizedBox(height: 10),
            s.aiConfigured
                ? InfoBanner(
                    icon: Icons.auto_awesome_rounded,
                    title: 'Connected · ${model.text}',
                    text: 'Your selfie is sent to the image endpoint you set in Settings to paint an original portrait.')
                : const InfoBanner(
                    icon: Icons.science_rounded,
                    title: 'Demo mode · on-device',
                    text:
                        "No image model connected, so Bitely picks one of its companions from your photo instead of painting a new one. The selfie never leaves the phone and isn't kept."),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                child: GradientButton(busy ? 'Painting…' : 'Take selfie',
                    icon: Icons.photo_camera_front_rounded, loading: busy, onPressed: busy ? null : () => _generate(ImageSource.camera)),
              ),
              const SizedBox(width: 10),
              Expanded(
                  child: SecondaryButton('Gallery',
                      icon: Icons.image_rounded, onPressed: busy ? null : () => _generate(ImageSource.gallery))),
            ]),
            if (error != null) ...[
              const SizedBox(height: 10),
              Text(error!, style: context.tt.bodySmall?.copyWith(color: context.cs.error)),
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
              const SizedBox(height: 14),
              Text('Moods', style: context.tt.titleSmall),
              const SizedBox(height: 4),
              Text('How ${c.name} reacts to your day', style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  for (final (m, label) in const [
                    (CompanionMood.celebrate, 'Streak'),
                    (CompanionMood.goalHit, 'Goal hit'),
                    (CompanionMood.cheer, 'On track'),
                    (CompanionMood.nudge, 'Nudge'),
                    (CompanionMood.sleepy, 'Sleepy'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: Column(children: [
                        CompanionAvatar(companion: c, mood: m, size: 58, animate: false),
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
            Text('Image model', style: context.tt.titleMedium),
            Text('Uses the API base URL and key from Settings → AI. Nothing is sent in demo mode.',
                style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
            const SizedBox(height: 10),
            BitelyTextField(
                controller: model, label: 'Model (e.g. gpt-image-1)', onChanged: (v) => ref.read(companionStoreProvider).setImageModel(v)),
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
                  name.clear();
                }),
              ),
            ],
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text('All companions are original Bitely characters.',
              style: context.tt.labelSmall?.copyWith(color: context.cs.onSurfaceVariant)),
        ),
      ]),
    );
  }

  Future<void> _choose(CompanionSpecies sp, Companion? old) async {
    final keepName = old != null && old.name.trim().isNotEmpty && old.name != old.species.label;
    await ref.read(companionProvider.notifier).set(Companion.preset(sp, name: keepName ? old.name : null));
    if (old?.imagePath != null) {
      try {
        File(old!.imagePath!).deleteSync();
      } catch (_) {}
    }
    name.text = ref.read(companionProvider)?.name ?? '';
  }
}

class _PickerGrid extends StatelessWidget {
  const _PickerGrid({required this.species, required this.current, required this.onPick});
  final List<CompanionSpecies> species;
  final Companion? current;
  final ValueChanged<CompanionSpecies> onPick;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        const perRow = 4, gap = 8.0;
        final w = (box.maxWidth - gap * (perRow - 1)) / perRow;
        return Wrap(spacing: gap, runSpacing: gap, children: [
          for (final sp in species)
            SizedBox(
              width: w,
              child: _SpeciesChoice(
                companion: Companion.preset(sp),
                selected: current?.species == sp && current?.source != CompanionSource.ai,
                onTap: () => onPick(sp),
              ),
            ),
        ]);
      });
}

class _SpeciesChoice extends StatelessWidget {
  const _SpeciesChoice({required this.companion, required this.selected, required this.onTap});
  final Companion companion;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(2, 4, 2, 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: selected ? context.cs.primaryContainer : context.cs.surfaceContainerLow,
            border: Border.all(color: selected ? context.cs.primary : context.bx.cardBorder, width: selected ? 2 : 1),
          ),
          child: Column(children: [
            AspectRatio(aspectRatio: 1, child: CompanionAvatar(companion: companion, size: 76, animate: false)),
            Text(companion.species.label, style: context.tt.labelMedium),
          ]),
        ),
      );
}
