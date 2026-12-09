# Bitely (Flutter)

Bitely is an AI calorie and macro tracker. This repo is the cross-platform **Flutter** rebuild of the native Kotlin app
(`/workspace/bitely`, which stays untouched and served as the spec). Android and iOS build from one codebase.

* Package / bundle id: `com.bitely.app` (same id as the native app, so it installs as an upgrade of it).
* Stack: Flutter 3.50 / Dart 3.14, Material 3 (`material_ui`), Riverpod 3, go_router, sqflite, shared_preferences.
* Font: Plus Jakarta Sans (bundled, OFL). Icons: Material Icons.

## Run

```bash
flutter pub get
flutter run                         # device or emulator
flutter build apk --debug           # → build/app/outputs/flutter-apk/app-debug.apk
flutter test test/services_test.dart          # 13 unit tests (logic, auth, DB via sqflite ffi)
flutter test --update-goldens test/screens_golden_test.dart   # re-render docs/screens/*.png
```

Optional AI defaults at build time (nothing is hardcoded; the key defaults to empty, which means demo mode):

```bash
flutter run --dart-define=BITELY_AI_BASE_URL=https://your-backend.example/v1 \
            --dart-define=BITELY_AI_MODEL=gpt-4o-mini --dart-define=BITELY_AI_KEY=...
```

You can also enter these in **Settings → AI photo estimates**. In production, point the base URL at your own backend that
holds the key, so no key ships inside the app.

## What was ported (all persisted locally)

| Area | Notes |
|---|---|
| Welcome / onboarding | Three-slide intro → create account / sign in / continue as guest. |
| Accounts | Local accounts in SQLite. Passwords use **PBKDF2-HMAC-SHA256** with 120k iterations and a random 16-byte salt, compared in constant time; plaintext is never stored. Sign-out is in Settings. |
| First-run gate | go_router redirect: welcome → auth → body-goal wizard → Today (then the paywall, unless the user is Pro). |
| Goal wizard | Five steps: sex, birth year, height/weight (metric or imperial), activity, and goal plus pace. **Mifflin-St Jeor** BMR × activity, ±pace×7,700/7 kcal, safety floor, and macros by body weight. The targets drive the whole app. |
| Food logging | **Photo**: camera or gallery → `FoodEstimator` interface. **Manual** entry, with recent foods. **Barcode**: an Open Food Facts lookup by typed barcode number (camera scanning is not built yet, same as the native app). |
| Today | Calorie ring, macro bars, water and fasting cards, four meal cards, day navigation, delete entries. |
| History | Last 7 days chart plus a day-by-day log with expandable entries. |
| Insights | 7 / 30 days, streak, average kcal, on-target days, days logged, calorie bars vs goal, macro adherence, weight trend line, fasting and water stats. |
| Fasting | Presets (16:8, 18:6, 20:4, OMAD) plus a custom length, a live timer ring, and completed history with stats. |
| Water | Quick-add, custom amount, adjustable daily goal, 7-day chart, today's log. |
| Weight | Weigh-ins, trend chart, goal weight, to-go and start stats. |
| Recipes | Ingredients with macros, **per-serving** maths, log a serving, add to the plan, and import from a URL via schema.org **JSON-LD** (with `@graph` and fallbacks). |
| Meal plan | A 7-day strip, per-meal planned items, totals vs goal, **apply day to log**. |
| Pro | Paywall (annual $29.99 with a 7-day trial, monthly $4.99). Gating: 3 free recipes, 3 free plan days, 30-day insights, macro adherence, custom macros, CSV export. |
| Export | CSV (`date,meal,name,serving,calories,protein_g,carbs_g,fat_g,source`) through the system share sheet. |
| Theme | Light and dark (follows the system), gradient hero cards, floating pill nav plus a "+" log button. |

## What is mocked (clearly labelled in the UI)

* **AI photo estimates**: by default a deterministic **DEMO MOCK** (`MockFoodEstimator`). The same photo always gives the
  same sample dish, based on its average colour and checksum. The screen shows a "Demo mode" banner and a "Demo estimate" badge.
  `RemoteFoodEstimator` (an OpenAI-compatible `/chat/completions` call with a base64 image) is wired in and used as soon as a
  base URL and key are configured and "Always use demo mock" is off.
* **Billing**: `MockBillingService` unlocks Pro locally after a short delay. **No payment is taken.** The paywall and Settings both
  say "Test build: simulated". TODO: implement `BillingService` with `in_app_purchase` (Google Play Billing / StoreKit),
  verify receipts server-side, and restore purchases (see `lib/services/billing.dart`).

## iOS

The code is platform-neutral. `ios/` contains the bundle id `com.bitely.app`, the display name "Bitely", the app icon, and the
camera and photo-library usage strings. Building needs macOS with Xcode: `cd ios && pod install && cd .. && flutter build ios`
(set your signing team in Xcode). This Linux box can't build or test iOS.

## Layout

```
lib/
  core/       theme, formatting, router (+ onboarding gate), app shell / floating nav
  data/       models, sqflite database + repositories (live streams), settings (shared_preferences)
  services/   goal_calculator, auth (PBKDF2), billing (mock), food_ai (mock + remote), barcode (OFF),
              recipe_import (JSON-LD), insights, csv_export
  state/      Riverpod providers
  screens/    onboarding, goal_wizard, paywall, today, log, history, insights, more, fasting, water,
              weight, recipes, meal_plan, settings
  widgets/    common UI kit, charts (ring, bars, line), pro (badges, upsell, locks)
test/         services_test.dart (unit), screens_golden_test.dart (renders docs/screens)
docs/screens/ screenshots rendered from the real widgets with seeded sample data
```

Nutrition values are estimates, not medical advice.
