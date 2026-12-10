import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../widgets/glass.dart';
import 'theme.dart';

/// Floating frosted pill navigation (Today · Insights · [+ log food] · History · More).
/// The active tab glows in the accent; the raised centre button opens Add Food.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.location, required this.child});
  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final current = location.startsWith('/insights')
        ? 1
        : location.startsWith('/more/history')
            ? 3
            : location.startsWith('/more')
                ? 4
                : 0;
    return Scaffold(
      extendBody: true,
      body: child,
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
          child: SizedBox(
            height: 78,
            child: Stack(clipBehavior: Clip.none, alignment: Alignment.bottomCenter, children: [
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 70,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(30),
                    boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 30, offset: Offset(0, 12), spreadRadius: -6)],
                  ),
                  child: FrostedGlass(
                    radius: 30,
                    fill: const Color(0xC7121519),
                    child: Row(children: [
                      _NavItem('Today', Icons.home_outlined, Icons.home_rounded, current == 0, () => context.go('/today')),
                      _NavItem('Insights', Icons.insights_outlined, Icons.insights_rounded, current == 1, () => context.go('/insights')),
                      const Expanded(child: SizedBox()),
                      _NavItem('History', Icons.calendar_month_outlined, Icons.calendar_month_rounded, current == 3, () => context.go('/more/history')),
                      _NavItem('More', Icons.grid_view_outlined, Icons.grid_view_rounded, current == 4, () => context.go('/more')),
                    ]),
                  ),
                ),
              ),
              Positioned(
                top: -6,
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    gradient: Brushes.accent,
                    shape: BoxShape.circle,
                    border: Border.all(color: C.bg, width: 4),
                    boxShadow: neonGlow(C.lime, strength: 1.1, blur: 20),
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => context.push('/log?day=${todayEpochDay()}'),
                      child: const Icon(Icons.add_rounded, color: C.bg, size: 32, semanticLabel: 'Log food'),
                    ),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem(this.label, this.icon, this.activeIcon, this.selected, this.onTap);
  final String label;
  final IconData icon, activeIcon;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final fg = selected ? C.lime : context.cs.onSurfaceVariant;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              width: 44,
              height: 30,
              decoration: BoxDecoration(
                color: selected ? C.lime.withValues(alpha: 0.12) : Colors.transparent,
                borderRadius: BorderRadius.circular(15),
                boxShadow: selected ? [BoxShadow(color: C.lime.withValues(alpha: 0.28), blurRadius: 16, spreadRadius: -4)] : null,
              ),
              child: Icon(selected ? activeIcon : icon, size: 22, color: fg, shadows: selected ? [Shadow(color: C.lime.withValues(alpha: 0.8), blurRadius: 10)] : null),
            ),
            const SizedBox(height: 4),
            Text(label,
                maxLines: 1,
                style: context.tt.labelSmall?.copyWith(color: fg, fontWeight: selected ? FontWeight.w700 : FontWeight.w500)),
          ]),
        ),
      ),
    );
  }
}
