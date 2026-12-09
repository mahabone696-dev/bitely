import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import 'theme.dart';

/// Floating pill navigation (Today · Insights · More) plus the gradient "log food" button.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.location, required this.child});
  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final current = location.startsWith('/insights')
        ? 1
        : location.startsWith('/more')
            ? 2
            : 0;
    return Scaffold(
      extendBody: true,
      body: child,
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(children: [
            Expanded(
              child: Container(
                height: 64,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: context.cs.surface,
                  borderRadius: BorderRadius.circular(32),
                  border: Border.all(color: context.bx.cardBorder, width: 1.2),
                  boxShadow: [BoxShadow(color: context.bx.cardShadow, blurRadius: 24, offset: const Offset(0, 8), spreadRadius: -4)],
                ),
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                  _NavItem('Today', Icons.home_rounded, current == 0, () => context.go('/today')),
                  _NavItem('Insights', Icons.bar_chart_rounded, current == 1, () => context.go('/insights')),
                  _NavItem('More', Icons.grid_view_rounded, current == 2, () => context.go('/more')),
                ]),
              ),
            ),
            const SizedBox(width: 12),
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(
                gradient: Brushes.accent,
                shape: BoxShape.circle,
                border: Border.fromBorderSide(BorderSide(color: Color(0xCCFFF8E8), width: 2.5)),
                boxShadow: [BoxShadow(color: Color(0x884A8A4F), blurRadius: 20, offset: Offset(0, 6), spreadRadius: -4)],
              ),
              child: Material(
                type: MaterialType.transparency,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => context.push('/log?day=${todayEpochDay()}'),
                  child: const Icon(Icons.add_rounded, color: Colors.white, size: 30, semanticLabel: 'Log food'),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem(this.label, this.icon, this.selected, this.onTap);
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final fg = selected ? context.cs.onPrimaryContainer : context.cs.onSurfaceVariant;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: selected ? context.cs.primaryContainer : Colors.transparent,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 22, color: fg),
              AnimatedSize(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                child: selected
                    ? Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Text(label, style: context.tt.labelLarge?.copyWith(color: fg)),
                      )
                    : const SizedBox.shrink(),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
