import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../data/models.dart';
import 'glass.dart';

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

/// Frosted "glass" panel: translucent fill over the charcoal backdrop, a 1px light edge, a large radius and a soft shadow.
/// With a [gradient] it becomes a hero panel with a faint neon bloom ([glow] tints it, defaults to the accent).
class BitelyCard extends StatelessWidget {
  const BitelyCard({super.key, required this.child, this.onTap, this.padding = const EdgeInsets.all(20), this.radius = 24, this.color, this.gradient, this.scenery = true, this.glow, this.borderColor});
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  final double radius;
  final Color? color;
  final Gradient? gradient;
  /// Paint the neon bloom on gradient panels.
  final bool scenery;
  /// Optional neon edge glow (selected / celebratory states).
  final Color? glow;
  final Color? borderColor;
  @override
  Widget build(BuildContext context) {
    final bx = context.bx;
    final br = BorderRadius.circular(radius);
    final hero = gradient != null;
    final panel = Container(
      decoration: BoxDecoration(
        borderRadius: br,
        color: hero ? null : (color ?? bx.glass),
        gradient: hero
            ? gradient
            : color == null
                ? const LinearGradient(
                    begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x12FFFFFF), Color(0x0AFFFFFF)])
                : null,
        border: Border.all(color: borderColor ?? (glow != null ? glow!.withValues(alpha: 0.55) : bx.cardBorder), width: glow != null ? 1.2 : 1),
        boxShadow: glow != null ? null : [BoxShadow(color: bx.cardShadow, blurRadius: 28, offset: const Offset(0, 14), spreadRadius: -12)],
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: br,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: hero && scenery
              ? CustomPaint(
                  painter: GlowScenery(seed: radius.round() + padding.left.round(), accent: glow ?? C.lime),
                  child: Padding(padding: padding, child: child))
              : Padding(padding: padding, child: child),
        ),
      ),
    );
    if (glow == null) return panel;
    // Glowing panels sit on an opaque charcoal base so the neon halo stays outside the glass.
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: br, color: const Color(0xFF101317), boxShadow: neonGlow(glow!, strength: 0.55, blur: 22)),
      child: panel,
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.trailing});
  final String title;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 0, left: 4, right: 4),
        child: Row(children: [
          Expanded(child: Text(title, style: context.tt.titleLarge)),
          ?trailing,
        ]),
      );
}

class CircleIconButton extends StatelessWidget {
  const CircleIconButton({super.key, required this.icon, required this.onTap, this.tooltip, this.size = 44, this.badge = false});
  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;
  final double size;
  /// Small lime dot (unread / active).
  final bool badge;
  @override
  Widget build(BuildContext context) => Stack(clipBehavior: Clip.none, children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(size * 0.34),
              color: const Color(0x0FFFFFFF),
              border: Border.all(color: context.bx.cardBorder)),
          child: Material(
            type: MaterialType.transparency,
            borderRadius: BorderRadius.circular(size * 0.34),
            clipBehavior: Clip.antiAlias,
            child: InkWell(onTap: onTap, child: Tooltip(message: tooltip ?? '', child: Icon(icon, size: 20, color: context.cs.onSurface))),
          ),
        ),
        if (badge)
          Positioned(
              right: -1,
              top: -1,
              child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(color: C.lime, shape: BoxShape.circle, border: Border.all(color: C.bg, width: 2), boxShadow: neonGlow(C.lime, blur: 8)))),
      ]);
}

/// Page header: large bold title with a muted subtitle, optional back button and trailing actions.
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({super.key, required this.eyebrow, required this.title, this.onBack, this.trailing});
  final String eyebrow, title;
  final VoidCallback? onBack;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 4),
        child: Row(children: [
          if (onBack != null) ...[
            CircleIconButton(icon: Icons.arrow_back_rounded, onTap: onBack!, tooltip: 'Back'),
            const SizedBox(width: 14),
          ],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: onBack != null ? context.tt.headlineMedium : context.tt.headlineLarge),
              const SizedBox(height: 2),
              Text(eyebrow, style: context.tt.bodyMedium?.copyWith(color: context.cs.onSurfaceVariant)),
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
            color: const Color(0x0AFFFFFF),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: context.bx.cardBorder)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            if (accent != null) ...[Dot(accent!, 7), const SizedBox(width: 6)],
            Flexible(
                child: Text(label.toUpperCase(),
                    style: context.tt.labelSmall?.copyWith(color: context.cs.onSurfaceVariant, letterSpacing: 0.8), maxLines: 1, overflow: TextOverflow.ellipsis)),
          ]),
          const SizedBox(height: 6),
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
  Widget build(BuildContext context) => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle, boxShadow: [BoxShadow(color: color.withValues(alpha: 0.6), blurRadius: size)]));
}

/// Icon in a tinted glass medallion with a soft neon edge.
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
            color: tint.withValues(alpha: 0.12),
            border: Border.all(color: tint.withValues(alpha: 0.38)),
            shape: circle ? BoxShape.circle : BoxShape.rectangle,
            borderRadius: circle ? null : BorderRadius.circular(size * 0.32),
            boxShadow: [BoxShadow(color: tint.withValues(alpha: 0.18), blurRadius: size * 0.5, spreadRadius: -size * 0.1)]),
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
    final a = accent ?? C.lime;
    final fg = selected ? a : context.cs.onSurface.withValues(alpha: 0.85);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: ShapeDecoration(
        color: selected ? a.withValues(alpha: 0.14) : const Color(0x0DFFFFFF),
        shape: StadiumBorder(side: BorderSide(color: selected ? a.withValues(alpha: 0.7) : context.bx.cardBorder)),
        shadows: selected ? [BoxShadow(color: a.withValues(alpha: 0.22), blurRadius: 14, spreadRadius: -4)] : null,
      ),
      child: Material(
        type: MaterialType.transparency,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (icon != null) ...[Icon(icon, size: 16, color: selected ? a : context.cs.onSurfaceVariant), const SizedBox(width: 6)],
              Text(text, style: context.tt.labelLarge?.copyWith(color: fg)),
            ]),
          ),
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
    final c = color ?? C.purple;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(6), border: Border.all(color: c.withValues(alpha: 0.3))),
      child: Text(text, style: context.tt.labelSmall?.copyWith(color: c, fontWeight: FontWeight.w600)),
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
    final a = accent ?? C.purple;
    final fg = content ?? context.cs.onSurface;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          color: container ?? a.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: a.withValues(alpha: 0.28))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(color: a.withValues(alpha: 0.16), shape: BoxShape.circle, border: Border.all(color: a.withValues(alpha: 0.4))),
          child: Icon(icon ?? Icons.info_outline_rounded, size: 16, color: a),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: context.tt.titleSmall?.copyWith(color: fg)),
            const SizedBox(height: 2),
            Text(text, style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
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

/// Glass segmented control with an animated frosted thumb.
class PillSegmented extends StatelessWidget {
  const PillSegmented({super.key, required this.options, required this.selected, required this.onSelect});
  final List<String> options;
  final int selected;
  final ValueChanged<int> onSelect;
  @override
  Widget build(BuildContext context) => Container(
        height: 46,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: const Color(0x0AFFFFFF), border: Border.all(color: context.bx.cardBorder), borderRadius: BorderRadius.circular(23)),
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
                  gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x26FFFFFF), Color(0x14FFFFFF)]),
                  borderRadius: BorderRadius.circular(19),
                  border: Border.all(color: const Color(0x24FFFFFF)),
                  boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 10, offset: Offset(0, 3))],
                ),
              ),
            ),
            Row(children: [
              for (var i = 0; i < options.length; i++)
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(19),
                    onTap: () => onSelect(i),
                    child: Center(
                      child: Text(options[i],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.tt.labelLarge?.copyWith(color: i == selected ? context.cs.onSurface : context.cs.onSurfaceVariant)),
                    ),
                  ),
                ),
            ]),
          ]);
        }),
      );
}

/// Primary call-to-action: neon lime → teal with a soft glow and dark label.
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
    final fg = foreground ?? C.bg;
    final g = gradient ?? Brushes.accent;
    final glowC = g is LinearGradient ? g.colors.first : C.lime;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 150),
      opacity: enabled || loading ? 1 : 0.4,
      child: Container(
        height: 54,
        decoration: BoxDecoration(
          gradient: g,
          borderRadius: BorderRadius.circular(27),
          boxShadow: enabled ? neonGlow(glowC, strength: 0.8, blur: 18) : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: enabled ? onPressed : null,
            splashColor: Colors.black.withValues(alpha: 0.08),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                if (loading)
                  SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.4, color: fg))
                else if (icon != null)
                  Icon(icon, size: 19, color: fg),
                if (loading || icon != null) const SizedBox(width: 8),
                Flexible(child: Text(text, style: context.tt.titleSmall?.copyWith(color: fg, fontWeight: FontWeight.w700), overflow: TextOverflow.ellipsis)),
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
        height: 54,
        child: OutlinedButton(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            shape: const StadiumBorder(),
            backgroundColor: const Color(0x0DFFFFFF),
            foregroundColor: context.cs.onSurface,
            side: const BorderSide(color: Color(0x29FFFFFF)),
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
  const FoodAvatar(this.entry, {super.key, this.size = 48});
  final FoodEntry entry;
  final double size;
  @override
  Widget build(BuildContext context) {
    final path = entry.photoPath;
    final r = BorderRadius.circular(size * 0.3);
    if (path != null && File(path).existsSync()) {
      return ClipRRect(borderRadius: r, child: Image.file(File(path), width: size, height: size, fit: BoxFit.cover));
    }
    final tint = entry.mealType.tint;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: r,
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [tint.withValues(alpha: 0.22), tint.withValues(alpha: 0.06)]),
        border: Border.all(color: tint.withValues(alpha: 0.3)),
      ),
      child: Text(entry.name.isEmpty ? '?' : entry.name.characters.first.toUpperCase(),
          style: context.tt.titleLarge?.copyWith(color: tint, fontWeight: FontWeight.w700)),
    );
  }
}

/// A logged food as an inner glass row: thumbnail, name + serving, macro dots and calories.
class EntryRow extends StatelessWidget {
  const EntryRow(this.entry, {super.key, this.onDelete});
  final FoodEntry entry;
  final VoidCallback? onDelete;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(8, 8, 10, 8),
        decoration: BoxDecoration(
          color: const Color(0x0AFFFFFF),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0x0FFFFFFF)),
        ),
        child: Row(children: [
          FoodAvatar(entry, size: 52),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(entry.name, style: context.tt.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 2),
              Row(children: [
                Flexible(
                  child: Text(entry.servingDescription,
                      style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant), maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
                if (entry.source == EntrySource.photoMock) ...[const SizedBox(width: 6), const Tag('Demo')],
                if (entry.source == EntrySource.photoAi) ...[const SizedBox(width: 6), const Tag('AI', color: C.lime)],
              ]),
              const SizedBox(height: 5),
              MacroDots(entry.proteinG, entry.carbsG, entry.fatG),
            ]),
          ),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${entry.calories}', style: context.tt.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            Text('kcal', style: context.tt.labelSmall?.copyWith(color: context.cs.onSurfaceVariant)),
          ]),
          if (onDelete != null) ...[
            const SizedBox(width: 10),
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
        color: color?.withValues(alpha: 0.14) ?? const Color(0x12FFFFFF),
        shape: CircleBorder(side: BorderSide(color: color?.withValues(alpha: 0.4) ?? const Color(0x14FFFFFF))),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Tooltip(
            message: tooltip ?? '',
            child: SizedBox(width: size, height: size, child: Icon(icon, size: size * 0.55, color: color ?? context.cs.onSurfaceVariant)),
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
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          TintedIcon(meal.icon, t, size: 36, circle: true),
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
            const SizedBox(width: 10),
          ],
          SmallIconCircle(icon: Icons.add_rounded, onTap: onAdd, color: t, size: 32, tooltip: 'Add to ${meal.label}'),
        ]),
        if (items.isEmpty) ...[
          const SizedBox(height: 12),
          DashedBorder(
            color: Colors.white.withValues(alpha: 0.12),
            radius: 16,
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(16),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onAdd,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(children: [
                    Icon(Icons.add_rounded, size: 16, color: t),
                    const SizedBox(width: 8),
                    Text('Add your ${meal.label.toLowerCase()}', style: context.tt.labelLarge?.copyWith(color: context.cs.onSurface)),
                    const Spacer(),
                    Text(meal.suggestion, style: context.tt.labelMedium?.copyWith(color: context.cs.onSurfaceVariant)),
                  ]),
                ),
              ),
            ),
          ),
        ] else ...[
          const SizedBox(height: 12),
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            EntryRow(items[i], onDelete: () => onDelete(items[i])),
          ],
        ],
      ]),
    );
  }
}

/// The app mark: a charcoal glass tile with a neon bowl that has a bite taken out.
class BitelyLogo extends StatelessWidget {
  const BitelyLogo({super.key, this.size = 64});
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(size * 0.3), boxShadow: neonGlow(C.lime, strength: 0.5, blur: size * 0.4)),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(size * 0.3),
          child: SizedBox(width: size, height: size, child: CustomPaint(painter: _LogoPainter())),
        ),
      );
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.drawRect(r, Paint()..shader = const LinearGradient(colors: [Color(0xFF1C2127), Color(0xFF0B0D10)], begin: Alignment.topLeft, end: Alignment.bottomRight).createShader(r));
    canvas.drawRRect(RRect.fromRectAndRadius(r.deflate(0.5), Radius.circular(size.width * 0.3)), Paint()
      ..style = PaintingStyle.stroke
      ..color = Colors.white.withValues(alpha: 0.12));
    final s = size.width / 108 * 1.45;
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(s);
    canvas.translate(-54, -54);
    final accent = Paint()..shader = const LinearGradient(colors: [C.lime, C.teal], begin: Alignment.topLeft, end: Alignment.bottomRight).createShader(const Rect.fromLTWH(28, 24, 52, 54));
    canvas.drawPath(
        Path()
          ..moveTo(54, 40)
          ..cubicTo(54, 31, 60, 25, 69, 25)
          ..cubicTo(69, 34, 63, 40, 54, 40)
          ..close(),
        Paint()..color = C.teal);
    canvas.drawPath(
        Path()
          ..moveTo(54, 40)
          ..cubicTo(54, 33, 49, 29, 42, 29)
          ..cubicTo(42, 36, 47, 40, 54, 40)
          ..close(),
        Paint()..color = C.lime);
    final bowl = Path()
      ..moveTo(30, 46)
      ..lineTo(78, 46)
      ..cubicTo(78, 46, 78, 50, 77, 54)
      ..arcToPoint(const Offset(74, 63), radius: const Radius.circular(6), clockwise: false)
      ..cubicTo(71, 71, 64, 77, 54, 77)
      ..cubicTo(44, 77, 33, 69, 30, 54)
      ..cubicTo(29.5, 51, 30, 46, 30, 46)
      ..close();
    canvas.drawPath(bowl, Paint()
      ..color = C.lime.withValues(alpha: 0.45)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
    canvas.drawPath(bowl, accent);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

void showSnack(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating, margin: const EdgeInsets.fromLTRB(16, 0, 16, 104)));
}
