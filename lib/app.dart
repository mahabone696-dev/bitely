import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/router.dart';
import 'core/theme.dart';
import 'state/providers.dart';
import 'widgets/glass.dart';

class BitelyApp extends ConsumerWidget {
  const BitelyApp({super.key, this.themeMode = ThemeMode.dark});
  final ThemeMode themeMode;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Store builds: start listening for purchases and re-confirm the subscription on every launch.
    ref.read(billingProvider);
    return MaterialApp.router(
        title: 'KCALORA',
        debugShowCheckedModeBanner: false,
        // Dark Glass is dark-first: both slots get the same polished dark theme.
        theme: buildTheme(),
        darkTheme: buildTheme(),
        themeMode: themeMode,
        routerConfig: ref.watch(routerProvider),
        // One charcoal backdrop behind every route; screens are transparent on top of it.
        builder: (context, child) => GlassBackdrop(child: child ?? const SizedBox()),
      );
  }
}
