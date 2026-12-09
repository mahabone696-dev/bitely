import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/router.dart';
import 'core/theme.dart';
import 'widgets/storybook.dart';

class BitelyApp extends ConsumerWidget {
  const BitelyApp({super.key, this.themeMode = ThemeMode.system});
  final ThemeMode themeMode;
  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp.router(
        title: 'Bitely',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: themeMode,
        routerConfig: ref.watch(routerProvider),
        // One painted backdrop behind every route; screens are transparent on top of it.
        builder: (context, child) => StorybookBackdrop(child: child ?? const SizedBox()),
      );
}
