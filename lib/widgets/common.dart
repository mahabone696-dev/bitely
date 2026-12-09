import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../data/models.dart';
import 'storybook.dart';

const kPagePadding = EdgeInsets.fromLTRB(20, 8, 20, 120);

/// Scrollable page body with consistent padding and spacing (room at the bottom for the floating nav).
class PageList extends StatelessWidget {
  const PageList({super.key, required this.children, this.padding = kPagePadding, this.gap = 14});
  final List<Widget> children;
  final EdgeInsets padding;
  final double gap;
  @override
  Widget build(BuildContext context) => SafeArea(
        bottom: false,
        child: ListView.separated(
          padding: padding,
          itemCount: children.length,
          separatorBuilder: (_, _) => SizedBox(height: gap),
          itemBuilder: (_, i) => children[i],
        ),
      );
}

/// Storybook panel: a warm parchment page with a soft inked border and a cosy shadow.
/// With a [gradient] it becomes a painted scene (glow, rolling hills and sparkles behind the content).
class BitelyCard extends StatelessWidget {
  const BitelyCard({super.key, required this.child, this.onTap, this.padding = const EdgeInsets.all(20), this.radius = 26, this.color, this.gradient, this.scenery = true});
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  final double radius;
  final Color? color;
  final Gradient? gradient;
  /// Paint hills and sparkles on gradient panels.
  final bool scenery;
  @override
  Widget build(BuildContext context) {
    final bx = context.bx;
    final br = BorderRadius.circular(radius);
    final painted = gradient != null;
    return Container(
      decoration: BoxDecoration(
        borderRadius: br,
        color: painted ? null : (color ?? context.cs.surface),
        gradient: gradient,
        border: painted
            ? Border.all(color: Colors.white.withValues(alpha: bx.isDark ? 0.10 : 0.22), width: 1.2)
            : Border.all(color: bx.cardBorder, width: 1.2),
        boxShadow: [
          BoxShadow(color: bx.cardShadow, blurRadius: 22, offset: const Offset(0, 10), spreadRadius: -8),
          if (bx.isDark && painted) BoxShadow(color: bx.glow.withValues(alpha: 0.10), blurRadius: 30, spreadRadius: -6),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: br,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: painted && scenery
              ? CustomPaint(painter: HeroScenery(seed: radius.round() + padding.left.round()), child: Padding(padding: padding, child: child))
              : Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.trailing});
  final String title;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 2),
        child: Row(children: [
          Icon(Icons.eco_rounded, size: 18, color: context.cs.primary.withValues(alpha: 0.8)),
          const SizedBox(width: 6),
          Expanded(child: Text(title, style: context.tt.titleLarge)),
          ?trailing,
        ]),
      );
}

class CircleIconButton extends StatelessWidget {
  const CircleIconButton({super.key, required this.icon, required this.onTap, this.tooltip, this.size = 44});
  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: context.cs.surface,
            border: Border.all(color: context.bx.cardBorder, width: 1.2),
            boxShadow: [BoxShadow(color: context.bx.cardShadow, blurRadius: 12, offset: const Offset(0, 4), spreadRadius: -4)]),
        child: Material(
          type: MaterialType.transparency,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(onTap: onTap, child: Tooltip(message: tooltip ?? '', child: Icon(icon, size: 20))),
        ),
      );
}

/// Page header: small eyebrow + large title, optional back button and trailing actions.
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({super.key, required this.eyebrow, required this.title, this.onBack, this.trailing});
  final String eyebrow, title;
  final VoidCallback? onBack;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(children: [
          if (onBack != null) ...[
            CircleIconButton(icon: Icons.arrow_back_rounded, onTap: onBack!, tooltip: 'Back'),
            const SizedBox(width: 14),
          ],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(eyebrow, style: context.tt.bodyMedium?.copyWith(color: context.cs.onSurfaceVariant)),
              Text(title, style: onBack != null ? context.tt.headlineMedium : context.tt.headlineLarge),
            ]),
          ),
          ?trailing,
        ]),
      );
}

class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.label, required this.value, this.unit = '', this.accent});
  final String label, value, unit;
  final Color? accent;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: context.cs.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: context.bx.cardBorder.withValues(alpha: 0.6))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            if (accent != null) ...[Dot(accent!, 8), const SizedBox(width: 6)],
            Flexible(
                child: Text(label,
                    style: context.tt.labelMedium?.copyWith(color: context.cs.onSurfaceVariant), maxLines: 1, overflow: TextOverflow.ellipsis)),
          ]),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: ValueUnit(value, unit, style: context.tt.headlineSmall),
          ),
        ]),
      );
}

/// "1234 kcal" with a bold value and muted unit.
class ValueUnit extends StatelessWidget {
  const ValueUnit(this.value, this.unit, {super.key, this.style, this.color, this.mutedColor});
  final String value, unit;
  final TextStyle? style;
  final Color? color, mutedColor;
  @override
  Widget build(BuildContext context) {
    final base = style ?? context.tt.titleMedium!;
    return Text.rich(
      TextSpan(children: [
        TextSpan(text: value, style: base.copyWith(fontWeight: FontWeight.w800, color: color)),
        if (unit.isNotEmpty)
          TextSpan(
              text: ' $unit',
              style: base.copyWith(
                  fontWeight: FontWeight.w500,
                  fontSize: math.min(base.fontSize ?? 14, 14),
                  color: mutedColor ?? context.cs.onSurfaceVariant)),
      ]),
      maxLines: 1,
    );
  }
}

class Dot extends StatelessWidget {
  const Dot(this.color, this.size, {super.key});
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) =>
      Container(width: size, height: size, decoration: BoxDecoration(color: color, shape: BoxShape.circle));
}

class TintedIcon extends StatelessWidget {
  const TintedIcon(this.icon, this.tint, {super.key, this.size = 40, this.circle = false});
  final IconData icon;
  final Color tint;
  final double size;
  final bool circle;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
            gradient: RadialGradient(
                center: const Alignment(-0.3, -0.4),
                colors: [tint.withValues(alpha: 0.10), tint.withValues(alpha: 0.24)]),
            border: Border.all(color: tint.withValues(alpha: 0.28)),
            shape: circle ? BoxShape.circle : BoxShape.rectangle,
            borderRadius: circle ? null : BorderRadius.circular(size * 0.36)),
        child: Icon(icon, size: size * 0.5, color: tint),
      );
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, required this.text, this.tint});
  final IconData icon;
  final String title, text;
  final Color? tint;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(children: [
          TintedIcon(icon, tint ?? context.cs.primary, size: 64, circle: true),
          const SizedBox(height: 12),
          Text(title, style: context.tt.titleMedium, textAlign: TextAlign.center),
          const SizedBox(height: 4),
          Text(text, style: context.tt.bodyMedium?.copyWith(color: context.cs.onSurfaceVariant), textAlign: TextAlign.center),
        ]),
      );
}

class PillChip extends StatelessWidget {
  const PillChip(this.text, {super.key, required this.selected, required this.onTap, this.accent, this.icon});
  final String text;
  final bool selected;
  final VoidCallback onTap;
  final Color? accent;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final a = accent ?? context.cs.primary;
    final fg = selected ? Colors.white : context.cs.onSurface;
    return Material(
      color: selected ? a : context.cs.surfaceContainerLow,
      shape: StadiumBorder(side: selected ? BorderSide.none : BorderSide(color: context.cs.outlineVariant)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[Icon(icon, size: 16, color: selected ? fg : a), const SizedBox(width: 6)],
            Text(text, style: context.tt.labelLarge?.copyWith(color: fg)),
          ]),
        ),
      ),
    );
  }
}

class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.color});
  final String text;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final c = color ?? context.cs.tertiary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
      child: Text(text, style: context.tt.labelSmall?.copyWith(color: c)),
    );
  }
}

class InfoBanner extends StatelessWidget {
  const InfoBanner({super.key, required this.title, required this.text, this.icon, this.container, this.content, this.accent});
  final String title, text;
  final IconData? icon;
  final Color? container, content, accent;
  @override
  Widget build(BuildContext context) {
    final a = accent ?? context.cs.tertiary;
    final fg = content ?? context.cs.onTertiaryContainer;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          color: container ?? context.cs.tertiaryContainer,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: a.withValues(alpha: 0.22))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(color: a.withValues(alpha: 0.15), shape: BoxShape.circle),
          child: Icon(icon ?? Icons.info_rounded, size: 16, color: a),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: context.tt.titleSmall?.copyWith(color: fg)),
            Text(text, style: context.tt.bodySmall?.copyWith(color: fg.withValues(alpha: 0.8))),
          ]),
        ),
      ]),
    );
  }
}

class BitelyTextField extends StatelessWidget {
  const BitelyTextField({
    super.key,
    required this.controller,
    required this.label,
    this.keyboardType,
    this.suffix,
    this.obscure = false,
    this.accent,
    this.onChanged,
    this.digitsOnly = false,
    this.decimal = false,
    this.textInputAction,
    this.autofillHints,
    this.maxLines = 1,
  });
  final TextEditingController controller;
  final String label;
  final TextInputType? keyboardType;
  final String? suffix;
  final bool obscure, digitsOnly, decimal;
  final Color? accent;
  final ValueChanged<String>? onChanged;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final int maxLines;
  @override
  Widget build(BuildContext context) {
    final a = accent;
    return TextField(
      controller: controller,
      obscureText: obscure,
      onChanged: onChanged,
      maxLines: maxLines,
      autofillHints: autofillHints,
      textInputAction: textInputAction,
      keyboardType: keyboardType ??
          (digitsOnly ? TextInputType.number : decimal ? const TextInputType.numberWithOptions(decimal: true) : null),
      inputFormatters: [
        if (digitsOnly) FilteringTextInputFormatter.digitsOnly,
        if (decimal) FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
      ],
      style: context.tt.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
      decoration: InputDecoration(
        labelText: label,
        suffixText: suffix,
        labelStyle: a == null ? null : TextStyle(color: a),
        enabledBorder: a == null
            ? null
            : OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: a.withValues(alpha: 0.35))),
        focusedBorder:
            a == null ? null : OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: a, width: 2)),
      ),
    );
  }
}

/// Pill-style segmented control with an animated sliding thumb.
class PillSegmented extends StatelessWidget {
  const PillSegmented({super.key, required this.options, required this.selected, required this.onSelect});
  final List<String> options;
  final int selected;
  final ValueChanged<int> onSelect;
  @override
  Widget build(BuildContext context) => Container(
        height: 48,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
            color: context.bx.isDark ? context.cs.surfaceContainerHighest : context.cs.surfaceContainerHighest.withValues(alpha: 0.85),
            border: Border.all(color: context.bx.cardBorder.withValues(alpha: 0.7)),
            borderRadius: BorderRadius.circular(24)),
        child: LayoutBuilder(builder: (context, c) {
          final w = c.maxWidth / options.length;
          return Stack(children: [
            AnimatedPositioned(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutCubic,
              left: w * selected,
              top: 0,
              bottom: 0,
              width: w,
              child: Container(
                decoration: BoxDecoration(
                  color: context.cs.surface,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [BoxShadow(color: context.bx.cardShadow, blurRadius: 8, offset: const Offset(0, 2))],
                ),
              ),
            ),
            Row(children: [
              for (var i = 0; i < options.length; i++)
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => onSelect(i),
                    child: Center(
                      child: Text(options[i],
                          style: context.tt.labelLarge
                              ?.copyWith(color: i == selected ? context.cs.onSurface : context.cs.onSurfaceVariant)),
                    ),
                  ),
                ),
            ]),
          ]);
        }),
      );
}

/// Primary call-to-action with the brand gradient.
class GradientButton extends StatelessWidget {
  const GradientButton(this.text, {super.key, required this.onPressed, this.icon, this.loading = false, this.gradient, this.foreground});
  final String text;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final Gradient? gradient;
  final Color? foreground;
  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    final fg = foreground ?? Colors.white;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 150),
      opacity: enabled || loading ? 1 : 0.45,
      child: Container(
        height: 52,
        decoration: BoxDecoration(
          gradient: gradient ?? Brushes.accent,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
          boxShadow: enabled
              ? [BoxShadow(color: (gradient == null ? C.emerald600 : C.proGoldDeep).withValues(alpha: 0.35), blurRadius: 18, offset: const Offset(0, 7), spreadRadius: -5)]
              : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: enabled ? onPressed : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                if (loading)
                  SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.4, color: fg))
                else if (icon != null)
                  Icon(icon, size: 18, color: fg),
                if (loading || icon != null) const SizedBox(width: 8),
                Flexible(child: Text(text, style: context.tt.titleSmall?.copyWith(color: fg), overflow: TextOverflow.ellipsis)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class SecondaryButton extends StatelessWidget {
  const SecondaryButton(this.text, {super.key, required this.onPressed, this.icon});
  final String text;
  final VoidCallback? onPressed;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 52,
        child: OutlinedButton(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            shape: const StadiumBorder(),
            backgroundColor: context.cs.surface,
            foregroundColor: context.cs.onSurface,
            side: BorderSide(color: context.cs.outline, width: 1.5),
            textStyle: context.tt.titleSmall,
            padding: const EdgeInsets.symmetric(horizontal: 20),
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[Icon(icon, size: 18), const SizedBox(width: 8)],
            Flexible(child: Text(text, overflow: TextOverflow.ellipsis)),
          ]),
        ),
      );
}

/// Dashed rounded rectangle (photo drop zone, empty meal slots).
class DashedBorder extends StatelessWidget {
  const DashedBorder({super.key, required this.child, required this.color, this.radius = 24});
  final Widget child;
  final Color color;
  final double radius;
  @override
  Widget build(BuildContext context) => CustomPaint(painter: _DashPainter(color, radius), child: child);
}

class _DashPainter extends CustomPainter {
  _DashPainter(this.color, this.radius);
  final Color color;
  final double radius;
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, math.min(d + 7, m.length)), paint);
        d += 12;
      }
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color;
}

// ---------------------------------------------------------------- meals & entries
extension MealStyle on MealType {
  Color get tint => switch (this) {
        MealType.breakfast => C.breakfast,
        MealType.lunch => C.lunch,
        MealType.dinner => C.dinner,
        MealType.snack => C.snack,
      };
  IconData get icon => switch (this) {
        MealType.breakfast => Icons.wb_twilight_rounded,
        MealType.lunch => Icons.wb_sunny_rounded,
        MealType.dinner => Icons.nights_stay_rounded,
        MealType.snack => Icons.cookie_rounded,
      };
  String get suggestion => switch (this) {
        MealType.breakfast => 'Start strong',
        MealType.lunch => 'Refuel midday',
        MealType.dinner => 'Wind down',
        MealType.snack => 'Optional',
      };
}

class MacroDots extends StatelessWidget {
  const MacroDots(this.p, this.c, this.f, {super.key});
  final double p, c, f;
  @override
  Widget build(BuildContext context) {
    Widget dot(Color col, String t) => Row(mainAxisSize: MainAxisSize.min, children: [
          Dot(col, 6),
          const SizedBox(width: 4),
          Text(t, style: context.tt.labelSmall?.copyWith(color: context.cs.onSurfaceVariant)),
        ]);
    return Wrap(spacing: 12, children: [
      dot(C.protein, '${p.round()}g P'),
      dot(C.carbs, '${c.round()}g C'),
      dot(C.fat, '${f.round()}g F'),
    ]);
  }
}

class FoodAvatar extends StatelessWidget {
  const FoodAvatar(this.entry, {super.key, this.size = 44});
  final FoodEntry entry;
  final double size;
  @override
  Widget build(BuildContext context) {
    final path = entry.photoPath;
    final r = BorderRadius.circular(14);
    if (path != null && File(path).existsSync()) {
      return ClipRRect(borderRadius: r, child: Image.file(File(path), width: size, height: size, fit: BoxFit.cover));
    }
    final tint = entry.mealType.tint;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: tint.withValues(alpha: 0.12), borderRadius: r),
      child: Text(entry.name.isEmpty ? '?' : entry.name.characters.first.toUpperCase(),
          style: context.tt.titleMedium?.copyWith(color: tint)),
    );
  }
}

class EntryRow extends StatelessWidget {
  const EntryRow(this.entry, {super.key, this.onDelete});
  final FoodEntry entry;
  final VoidCallback? onDelete;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(children: [
          FoodAvatar(entry),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(entry.name, style: context.tt.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
              Row(children: [
                Flexible(
                  child: Text(entry.servingDescription,
                      style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                ),
                if (entry.source == EntrySource.photoMock) ...[const SizedBox(width: 6), const Tag('Demo')],
                if (entry.source == EntrySource.photoAi) ...[const SizedBox(width: 6), Tag('AI', color: context.cs.primary)],
              ]),
              const SizedBox(height: 4),
              MacroDots(entry.proteinG, entry.carbsG, entry.fatG),
            ]),
          ),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${entry.calories}', style: context.tt.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            Text('kcal', style: context.tt.labelSmall?.copyWith(color: context.cs.onSurfaceVariant)),
          ]),
          if (onDelete != null) ...[
            const SizedBox(width: 8),
            SmallIconCircle(icon: Icons.close_rounded, onTap: onDelete!, tooltip: 'Remove ${entry.name}'),
          ],
        ]),
      );
}

class SmallIconCircle extends StatelessWidget {
  const SmallIconCircle({super.key, required this.icon, required this.onTap, this.tooltip, this.color, this.size = 26});
  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;
  final Color? color;
  final double size;
  @override
  Widget build(BuildContext context) => Material(
        color: color?.withValues(alpha: 0.12) ?? context.cs.surfaceContainerHighest.withValues(alpha: 0.6),
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Tooltip(
            message: tooltip ?? '',
            child: SizedBox(
                width: size, height: size, child: Icon(icon, size: size * 0.55, color: color ?? context.cs.onSurfaceVariant)),
          ),
        ),
      );
}

class MealCard extends StatelessWidget {
  const MealCard({super.key, required this.meal, required this.items, required this.onAdd, required this.onDelete});
  final MealType meal;
  final List<FoodEntry> items;
  final VoidCallback onAdd;
  final ValueChanged<FoodEntry> onDelete;
  @override
  Widget build(BuildContext context) {
    final t = meal.tint;
    return BitelyCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 12, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          TintedIcon(meal.icon, t),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(meal.label, style: context.tt.titleMedium),
              Text(items.isEmpty ? 'Not logged yet' : '${items.length} item${items.length > 1 ? 's' : ''}',
                  style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
            ]),
          ),
          if (items.isNotEmpty) ...[
            ValueUnit('${items.fold<int>(0, (a, e) => a + e.calories)}', 'kcal'),
            const SizedBox(width: 8),
          ],
          SmallIconCircle(icon: Icons.add_rounded, onTap: onAdd, color: t, size: 32, tooltip: 'Add to ${meal.label}'),
        ]),
        if (items.isEmpty) ...[
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(right: 4, bottom: 8),
            child: DashedBorder(
              color: t.withValues(alpha: 0.4),
              radius: 14,
              child: Material(
                color: t.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(14),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onAdd,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    child: Row(children: [
                      Icon(Icons.add_rounded, size: 16, color: t),
                      const SizedBox(width: 8),
                      Text('Add your ${meal.label.toLowerCase()}', style: context.tt.labelLarge?.copyWith(color: t)),
                      const Spacer(),
                      Text(meal.suggestion, style: context.tt.labelMedium?.copyWith(color: context.cs.onSurfaceVariant)),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ] else ...[
          const SizedBox(height: 8),
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) Padding(padding: const EdgeInsets.only(left: 56), child: Divider(height: 1, color: context.cs.outlineVariant)),
            EntryRow(items[i], onDelete: () => onDelete(items[i])),
          ],
        ],
      ]),
    );
  }
}

/// The app mark: gradient tile with a sprouting bowl that has a bite taken out.
class BitelyLogo extends StatelessWidget {
  const BitelyLogo({super.key, this.size = 64});
  final double size;
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.3),
        child: SizedBox(width: size, height: size, child: CustomPaint(painter: _LogoPainter())),
      );
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = const LinearGradient(colors: [Color(0xFF5E9BC8), Color(0xFF5FA067), Color(0xFF3B6F47)], begin: Alignment.topCenter, end: Alignment.bottomCenter)
              .createShader(Offset.zero & size));
    // Foreground viewport is 108 units; scale it up like the adaptive icon (×1.45 around the centre).
    final s = size.width / 108 * 1.45;
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(s);
    canvas.translate(-54, -54);
    canvas.drawPath(
        Path()
          ..moveTo(54, 40)
          ..cubicTo(54, 31, 60, 25, 69, 25)
          ..cubicTo(69, 34, 63, 40, 54, 40)
          ..close(),
        Paint()..color = const Color(0xFF9FD36F));
    canvas.drawPath(
        Path()
          ..moveTo(54, 40)
          ..cubicTo(54, 33, 49, 29, 42, 29)
          ..cubicTo(42, 36, 47, 40, 54, 40)
          ..close(),
        Paint()..color = const Color(0xFFF4D98A));
    final bowl = Path()
      ..moveTo(30, 46)
      ..lineTo(78, 46)
      ..cubicTo(78, 46, 78, 50, 77, 54)
      ..arcToPoint(const Offset(74, 63), radius: const Radius.circular(6), clockwise: false)
      ..cubicTo(71, 71, 64, 77, 54, 77)
      ..cubicTo(44, 77, 33, 69, 30, 54)
      ..cubicTo(29.5, 51, 30, 46, 30, 46)
      ..close();
    canvas.drawPath(bowl, Paint()..color = const Color(0xFFFFF8E8));
    canvas.drawCircle(const Offset(76, 58.5), 4.5, Paint()..color = const Color(0xFF3B6F47));
    paintSparkle(canvas, const Offset(36, 30), 4.5, const Color(0xFFFFF1C9));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

void showSnack(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating, margin: const EdgeInsets.fromLTRB(16, 0, 16, 96)));
}
