// Photo food scan gating: the first photo scan (camera OR gallery) is free and silent for free users; from the second
// photo scan attempt on, free users see the Pro paywall. Pro users scan without limit.
import 'dart:io';
import 'package:flutter/services.dart';

import 'package:bitely/app.dart';
import 'package:bitely/core/router.dart';
import 'package:bitely/data/database.dart';
import 'package:bitely/data/models.dart';
import 'package:bitely/data/settings.dart';
import 'package:bitely/screens/log.dart';
import 'package:bitely/screens/paywall.dart';
import 'package:bitely/services/scan_gate.dart';
import 'package:bitely/state/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';


Future<void> _loadFonts() async {
  Future<ByteData> f(String path) async => ByteData.view((await File(path).readAsBytes()).buffer);
  for (final (family, files) in [
    ('Inter', ['inter_400', 'inter_500', 'inter_600', 'inter_700']),
    ('InterDisplay', ['inter_display_600', 'inter_display_700', 'inter_display_800']),
    ('BitelySymbols', ['symbols_fallback', 'symbols_fallback_bold']),
  ]) {
    final l = FontLoader(family);
    for (final f0 in files) {
      l.addFont(f('assets/fonts/$f0.ttf'));
    }
    await l.load();
  }
  final root = Platform.environment['FLUTTER_ROOT'] ?? '/home/box/flutter';
  final icons = FontLoader('MaterialIcons')..addFont(f('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'));
  await icons.load();
}

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 80)));
    await t.pump(const Duration(milliseconds: 300));
  }
}

void main() {
  sqfliteFfiInit();
  setUpAll(_loadFonts);

  group('cameraScanAllowed', () {
    test('free user: first scan allowed, second blocked', () {
      expect(photoScanAllowed(isPro: false, freeScanUsed: false), isTrue);
      expect(photoScanAllowed(isPro: false, freeScanUsed: true), isFalse);
    });
    test('Pro: unlimited', () {
      expect(photoScanAllowed(isPro: true, freeScanUsed: false), isTrue);
      expect(photoScanAllowed(isPro: true, freeScanUsed: true), isTrue);
    });
  });

  test('flag persists across restarts', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    expect(ScanGateStore(prefs).freeScanUsed, isFalse);
    await ScanGateStore(prefs).markFreeScanUsed();
    expect(ScanGateStore(await SharedPreferences.getInstance()).freeScanUsed, isTrue);
  });

  group('Add food screen', () {
    late Uint8List jpeg;
    setUpAll(() => jpeg = File('test/assets_sample.jpg').readAsBytesSync());

    Future<(AppDatabase, SharedPreferences)> boot({required bool pro, bool used = false, Map<String, Object> extra = const {}}) async {
      late AppDatabase db;
      late SharedPreferences prefs;
      SharedPreferences.setMockInitialValues({...extra});
      db = await AppDatabase.open(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
      prefs = await SharedPreferences.getInstance();
      await UserSettings(onboardingSeen: true, userId: 1, goalsConfigured: true, isPro: pro).save(prefs);
      if (used) await ScanGateStore(prefs).markFreeScanUsed();
      return (db, prefs);
    }

    Future<void> pumpLog(WidgetTester t, AppDatabase db, SharedPreferences prefs, {bool cancel = false}) async {
      t.view.physicalSize = const Size(1080, 2340);
      t.view.devicePixelRatio = 2.625;
      addTearDown(t.view.reset);
      await t.pumpWidget(ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          prefsProvider.overrideWithValue(prefs),
          routerProvider.overrideWith((ref) => buildRouter(ref, initialLocation: '/log?day=${todayEpochDay()}')),
          photoPickerProvider.overrideWithValue((_) async => cancel ? null : jpeg),
        ],
        child: const BitelyApp(),
      ));
      await settle(t);
    }

    Future<void> tapSource(WidgetTester t, String source) async {
      Finder b;
      if (source == 'gallery') {
        b = find.text('Gallery');
      } else {
        // The camera button reads "Take photo" before a photo and "Retake" after.
        b = find.text('Take photo').evaluate().isNotEmpty ? find.text('Take photo') : find.text('Retake');
      }
      await t.ensureVisible(b);
      await t.tap(b);
      await settle(t);
    }

    testWidgets('free user: first camera scan works silently, second attempt opens the paywall', (t) async {
      late (AppDatabase, SharedPreferences) b;
      await t.runAsync(() async => b = await boot(pro: false));
      final (db, prefs) = b;
      await pumpLog(t, db, prefs);
      expect(find.byType(LogScreen), findsOneWidget);

      await tapSource(t, 'camera'); // first scan
      expect(find.byType(PaywallScreen), findsNothing);
      expect(ScanGateStore(prefs).freeScanUsed, isTrue, reason: 'the free scan is recorded');
      expect(find.textContaining(RegExp('free scan|scans left', caseSensitive: false)), findsNothing,
          reason: 'no messaging about the free scan');

      await tapSource(t, 'camera'); // second attempt
      expect(find.byType(PaywallScreen), findsOneWidget);

      await t.pumpWidget(const SizedBox());
      await t.runAsync(db.close);
    });

    testWidgets('free user: used flag survives a restart (paywall on the next scan)', (t) async {
      late (AppDatabase, SharedPreferences) b;
      await t.runAsync(() async => b = await boot(pro: false, used: true));
      final (db, prefs) = b;
      await pumpLog(t, db, prefs);
      await tapSource(t, 'camera');
      expect(find.byType(PaywallScreen), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await t.runAsync(db.close);
    });

    testWidgets('free user: cancelling the camera does not use up the free scan', (t) async {
      late (AppDatabase, SharedPreferences) b;
      await t.runAsync(() async => b = await boot(pro: false));
      final (db, prefs) = b;
      await pumpLog(t, db, prefs, cancel: true);
      await tapSource(t, 'camera');
      expect(find.byType(PaywallScreen), findsNothing);
      expect(ScanGateStore(prefs).freeScanUsed, isFalse);
      await t.pumpWidget(const SizedBox());
      await t.runAsync(db.close);
    });

    testWidgets('Pro: unlimited scans, no paywall, flag untouched', (t) async {
      late (AppDatabase, SharedPreferences) b;
      await t.runAsync(() async => b = await boot(pro: true));
      final (db, prefs) = b;
      await pumpLog(t, db, prefs);
      for (var i = 0; i < 3; i++) {
        await tapSource(t, 'camera');
        expect(find.byType(PaywallScreen), findsNothing);
      }
      expect(ScanGateStore(prefs).freeScanUsed, isFalse);
      await t.pumpWidget(const SizedBox());
      await t.runAsync(db.close);
    });

    for (final (first, second) in [('gallery', 'camera'), ('gallery', 'gallery'), ('camera', 'gallery')]) {
      testWidgets('free user: first scan via $first works silently, second via $second is blocked', (t) async {
        late (AppDatabase, SharedPreferences) b;
        await t.runAsync(() async => b = await boot(pro: false));
        final (db, prefs) = b;
        await pumpLog(t, db, prefs);

        await tapSource(t, first);
        expect(find.byType(PaywallScreen), findsNothing);
        expect(ScanGateStore(prefs).freeScanUsed, isTrue);
        expect(find.textContaining(RegExp('free scan|scans left', caseSensitive: false)), findsNothing);

        await tapSource(t, second);
        expect(find.byType(PaywallScreen), findsOneWidget);

        await t.pumpWidget(const SizedBox());
        await t.runAsync(db.close);
      });
    }

    testWidgets('legacy camera-only flag still counts as the used free scan', (t) async {
      late (AppDatabase, SharedPreferences) b;
      await t.runAsync(() async => b = await boot(pro: false, extra: {'free_camera_scan_used': true}));
      final (db, prefs) = b;
      await pumpLog(t, db, prefs);
      await tapSource(t, 'gallery');
      expect(find.byType(PaywallScreen), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await t.runAsync(db.close);
    });

    testWidgets('Pro: gallery and camera unlimited', (t) async {
      late (AppDatabase, SharedPreferences) b;
      await t.runAsync(() async => b = await boot(pro: true));
      final (db, prefs) = b;
      await pumpLog(t, db, prefs);
      for (final src in ['gallery', 'camera', 'gallery', 'camera']) {
        await tapSource(t, src);
        expect(find.byType(PaywallScreen), findsNothing);
      }
      expect(ScanGateStore(prefs).freeScanUsed, isFalse);
      await t.pumpWidget(const SizedBox());
      await t.runAsync(db.close);
    });
  });
}
