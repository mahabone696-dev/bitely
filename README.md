# KCALORA (Flutter)

KCALORA is an AI calorie and macro tracker (formerly called Bitely). This repo is the cross-platform **Flutter** rebuild of the native Kotlin app
(`/workspace/bitely`, which stays untouched and served as the spec). Android and iOS build from one codebase.

* Package / bundle id: `com.bitely.app` (unchanged by the KCALORA rebrand, so it installs as an upgrade of earlier builds).
* Display name: **KCALORA** (Android launcher label, iOS display name, in-app wordmark and "KCALORA Pro").
* Stack: Flutter 3.50 / Dart 3.14, Material 3 (`material_ui`), Riverpod 3, go_router, sqflite, shared_preferences.
* Look: **Dark Glass**, a dark-first, premium fitness-tech style (original, inspired by the Whoop / Oura / Cal AI genre). Deep charcoal
  gradient background, translucent glass cards with hairline borders, a neon lime → teal accent with soft glows, and a floating frosted
  pill nav. It uses no third-party artwork, characters, logos or trademarks (and no WiseMeal code or branding).
* Fonts (bundled, see `assets/licenses/`): **Inter** (body) and **Inter Display** (headings and big numbers, tabular figures), SIL OFL 1.1,
  instanced and subset by `tool/make_inter.py`.
  A small **DejaVu Sans** subset (Bitstream Vera licence) is the symbol fallback for → ≈ ▲ ✓.
* Icons: Material Icons (rounded).

## Run

```bash
flutter pub get
flutter run                         # device or emulator
flutter build apk --debug           # → build/app/outputs/flutter-apk/app-debug.apk
flutter build apk --release --target-platform android-arm64   # slim (~22 MB) sideloadable APK, debug-key signed
flutter test test/services_test.dart          # 18 unit tests (logic, auth, DB via sqflite ffi, companion)
flutter test test/skills_test.dart            # 19 unit tests (Companion Skills maths, gating, persistence)
flutter test test/scan_gate_test.dart         # 12 tests (one free lifetime photo scan shared by camera + gallery, paywall from the 2nd attempt, Pro unlimited)
flutter test test/accounts_test.dart          # 14 tests (per-account data, v1→v2 migration, profile swap, keystore secrets, Pro expiry)
flutter test test/stress_test.dart            # 19 stress / edge-case tests (hostile AI + barcode data, CSV injection, 5k entries, 1.2k recipes, concurrent fasts, undo, photo sweep)
flutter test --update-goldens test/screens_golden_test.dart   # re-render docs/screens/*.png
```

Optional AI defaults at build time (nothing is hardcoded; the key defaults to empty, which means demo mode):

```bash
flutter run --dart-define=BITELY_AI_BASE_URL=https://your-backend.example/v1 \
            --dart-define=BITELY_AI_MODEL=gemini-3.8-flash --dart-define=BITELY_AI_KEY=...   # dev runs only; never for a release build
```

Defaults are **Google Gemini** through its OpenAI-compatible endpoint (`https://generativelanguage.googleapis.com/v1beta/openai/`,
vision model `gemini-3.8-flash`, image model `gemini-3.1-flash-lite-image`), so you only paste a key from
<https://aistudio.google.com/apikey> in **Settings → AI** (an "OpenAI" preset button switches the URL and model names). Photo calories
run on Gemini's free tier. Gemini image models are paid-only on the API: on a free key the companion screen falls back to the
on-device demo companion and says why. On Gemini the portrait is prompt-only (the compat layer has no image-edit route, so the
selfie is not sent); on OpenAI-style endpoints the selfie goes to `/images/edits`.

Normally you enter these on the phone in **Settings → AI**: API base URL, API key, vision/chat model, image model, plus an
optional separate image server/key. The release build ships no key. Keys are stored in the platform keystore
(`flutter_secure_storage`: Android Keystore-backed encrypted prefs, iOS Keychain; `lib/data/secrets.dart`), never in
SharedPreferences (keys left there by older builds are moved on first launch), and are only sent to the base URL you set. "Test connection" does a free `GET {base}/models`.

## What was ported (all persisted locally)

| Area | Notes |
|---|---|
| Welcome / onboarding | Three-slide intro → create account / sign in / continue as guest. |
| Accounts | Local accounts in SQLite. Passwords use **PBKDF2-HMAC-SHA256** with 120k iterations and a random 16-byte salt, compared in constant time; plaintext is never stored. Sign-out and **Delete account** are in Settings. **Each account (and the guest) has its own data**: every user-data table has an `owner` column (DB schema v2) and repositories only see their owner's rows; goals, body profile, companion and skill data are swapped per person by `ProfileVault`. A guest who creates a new account keeps what they logged. On upgrade, existing data goes to whoever was signed in. |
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
| Theme | **Dark Glass** (dark only). Background `#0B0D10` with a subtle vertical gradient and faint teal / lime / purple glows (no images). Glass cards: white 6–10% fill, 1 px ~8% white border, 20–28 px radius, soft shadow. Accent gradient `#B6FF3B → #16E0B4` on the calorie ring, primary buttons and active states, with a neon glow. Macros: protein lime `#B6FF3B`, carbs teal `#16E0B4`, fat purple `#9B6BFF`. Over-goal bars turn amber. Floating frosted (BackdropFilter) pill nav: Today, Insights, a raised glowing **+** (log food), History, More. Bottom sheets and dialogs are frosted too. Tokens live in `lib/core/theme.dart`; glass primitives in `lib/widgets/glass.dart`. |
| Companion (Pro) | Pick one of 13 neon fantasy companions or take a selfie to generate one, saved on the device (re-generate, rename or pick a preset any time). It appears on Today, in Insights and in "logged!" toasts. A small state machine (`reactTo` in `services/companion.dart`) maps today's progress to a mood and a line: sleepy, idle, cheer, goal hit, celebrate (streaks and multiple goals) and gentle nudges (no meal yet, low water, over target). |

## Free vs Pro

| Feature | Free | Pro |
|---|---|---|
| Food logging: manual, barcode, gallery photo, Today, History | ✓ | ✓ |
| **Photo food scan** (AI photo-calorie estimate, camera or gallery) | First scan free (silent), then Pro | Unlimited |
| Fasting, Water, Weight | ✓ | ✓ |
| Insights | 7 days | 7 + 30 days, macro adherence |
| Recipes | 3 | Unlimited |
| Meal plan | Today + 2 days | Full 7 days |
| Custom macro targets | – | ✓ |
| CSV export | – | ✓ |
| **Companion** (13 neon heroes & spirits, or one from a selfie, reacting to your goals) | Teaser only | ✓ |
| **Companion Skills** (one special perk per companion, see below) | Locked teaser | ✓ (the chosen companion's skill) |

## Companion roster

13 original **neon** portraits (`assets/art/companion_*.jpg`, 450×600 progressive JPEG, ~676 KB total; sources in
`art_source/neon/`), shown in the picker heroes first, then spirits. The picker is a 3-up grid of framed portraits in glass cards with a
neon glow border in each companion's colour; the selected one gets a brighter lime → teal ring and a check. On Today, Insights and in
toasts the portrait sits in a small rounded glass frame with a mood badge. Each has its own voice for every reaction (same trigger logic in `reactTo`):

| Heroes | | Spirits | |
|---|---|---|---|
| Knight | steady, encouraging | Sprig | leafy meadow sprite |
| Mage | wise, playful | Puff | drifting cloud spirit |
| Ranger | nimble, outdoorsy (streaks/activity) | Nib | brave little acorn |
| Healer | gentle, caring (rest/recovery) | Glim | lantern wisp |
| God | noble, uplifting | | |
| Goddess | radiant, nurturing | | |
| Demon | mischievous, tough-love (friendly) | | |
| Elf Ranger | calm, graceful | | |
| Elf Mystic | serene, wise | | |

Design references for the Dark Glass look are in `design_ref/`.

## Companion Skills (Pro)

Every companion carries one special skill that unlocks an extra feature. **Only one skill is active at a time: the skill of the
companion you have chosen.** Switching companion (picker or the skill hub) asks for a quick confirm and switches the skill; each
skill's saved data is kept, so switching back restores it. Free users see every skill as a locked teaser (picker, skill hub, More) that
opens the paywall. Gating lives in one place: `activeSkillProvider` returns null unless the user is Pro **and** has a companion, and every
skill effect (targets, streak rules, cards) reads it.

Where it shows: a **Companion Skill** card on Today (compact controls + "Open"), the full hub at `/more/skill` (More → Companion Skill),
plus the relevant screen (Insights for the forecast, Fasting for Moonlight Fasting, Add food for the deck and the night cutoff). Logic is in
`lib/services/skills.dart` (pure Dart, unit-tested); UI in `lib/widgets/skills.dart` and `lib/screens/skill.dart`. State is persisted on
the device as one JSON blob in shared_preferences (`companion_skills_v1`).

| Companion | Skill | What it does | Data |
|---|---|---|---|
| Knight | **Streak Shield** | Auto-saves the streak once per 7 days when a day is missed; shield indicator on the skill card and the Insights streak card (ready / recharging date, saved days). | Real (food log) |
| Mage | **Insight Forecast** | Least-squares line through the last 90 days of weigh-ins → projected goal-weight date, plus a what-if slider (−500…+500 kcal/day, 7,700 kcal ≈ 1 kg) that shows how the date shifts. On Insights + Today. | Real (weigh-ins) |
| Ranger | **Quick-Log Deck** | Your most-logged foods (by frequency, then recency) as one-tap cards with a 0.5× portion stepper, on Today and Add food → Manual. | Real (food log) |
| Healer | **Recovery Mode** | Rest/sick-day toggle: raises that day's calorie target by 5/10/15/20 % (extra as carbs + fat), counts the day as kept for the streak, and adds water (+250) and sleep check-ins. | Real; sleep hours entered by hand |
| God | **Goal Profiles** | Cut / Maintain / Bulk seeded from your goal-wizard targets, plus your own; add, edit, delete, switch. The active profile drives Today's calorie + macro targets and the streak. | Real (local) |
| Goddess | **Harmony Balance** | Remaining protein / carbs / fat for today, which macro to prioritise, and recipes / frequent foods that fit the remaining calories and match the remaining macro mix (one-tap log). | Real (log + recipes) |
| Demon | **Hard Mode** | Hard calorie cap with zero tolerance (strict streak), a blunt over-the-cap banner on Today, a logged cheat counter (7-day and all-time, with undo) and a no-cheat challenge streak. | Real (log + manual cheats) |
| Elf Ranger | **Trailblazer** | Daily steps → activity calories added back into the budget (~0.04 kcal/step) plus a +75 kcal active-day bonus at 10,000 steps. | **Manual entry or "Demo sync"** (deterministic on-device sample, badged *Demo steps*); no health API |
| Elf Mystic | **Moonlight Fasting** | Save custom fasting windows (12–23 h, e.g. 15:9) and start them in one tap; analytics: average fast, longest fast, adherence %, last 30 days. On Fasting + Today. | Real (fasts) |
| Sprig | **Green Streak** | Plant-based day challenge (toggle + green streak), a fibre goal (30 g) and a veggie-servings counter (5/day). | Manual entry (entries carry no fibre data) |
| Puff | **Light Day** | Boosted hydration check-ins (every 45/60/90 min since your last drink, plus a 07:00–21:00 pace target) and low-calorie picks: recipes ≤ 400 kcal/serving and foods ≤ 200 kcal. | Real (water log + recipes) |
| Nib | **Meal Stash** | Save a logged meal as a reusable one-tap combo, and a weekly meal-prep list (task + weekday, tick off, clear done). | Real (local) |
| Glim | **Night Guide** | Late-night eating cutoff (default 20:00) with a countdown and a notice on Add food after it, an evening wind-down checklist (default 21:30) and a next-day preview (tomorrow's target + planned meals). | Real (local + meal plan) |

## Logging quality-of-life

* **Edit any entry**: tap a logged food on Today or in History to change its name, serving, calories, macros or meal (`/log?edit=<id>`).
  The same screen has **Delete entry**.
* **Undo delete**: removing an entry shows a 5 s *Undo* snackbar that restores it with its id and photo.
* **Portion chips** (×0.5 / ×1 / ×1.5 / ×2) under Calories scale the draft's calories, macros and serving text (`100 g` → `150 g`).
  Typing a number by hand makes that the new ×1.
* **Same as yesterday**: an empty meal on Today offers a one-tap copy of yesterday's same meal (with its kcal).
* **Sanity limits**: one entry is capped at 10,000 kcal and 1,000 g per macro (manual entry and AI replies alike).
* **Meal plan → log** skips items already applied, so tapping it twice no longer doubles the day.
* Thumbnails of deleted entries are swept at start-up (`services/photo_sweep.dart`), keeping anything younger than an hour.

Reminders and check-ins are **in-app prompts** (Today / Add food) while KCALORA is open; the app has no background notification plugin.

## What is mocked (clearly labelled in the UI)

* **AI photo estimates**: by default a deterministic **DEMO MOCK** (`MockFoodEstimator`). The same photo always gives the
  same sample dish, based on its average colour and checksum. The screen shows a "Demo mode" banner and a "Demo estimate" badge.
  `RemoteFoodEstimator` (OpenAI-compatible `POST {base}/chat/completions`, base64 `image_url` part, JSON nutrition reply) runs
  as soon as base URL + key + vision model are set and "Always use demo mock" is off. Failures show an error, never a silent
  mock, and the Demo banner/badge disappear.
* **Companion generation**: the default is an on-device **DEMO** (`MockCompanionGenerator`), badged "Demo" everywhere.
  It picks one of the 13 **original** preset companions from the photo's checksum and tints its glow with a pastel version of
  the photo's average colour. The selfie isn't uploaded or kept.
  `RemoteCompanionGenerator` (an OpenAI-compatible `POST {base}/images/edits` call with the selfie, default model `gpt-image-1`,
  that reads `b64_json` or `url`) is wired in. It only runs when an AI base URL, key and image model are set in **Settings → AI**
  and "Always use demo mock" is off. No key is bundled, and the build never calls a paid API.
* **Trailblazer steps**: "Demo sync" fills a deterministic sample step count on the device (badged *Demo steps*). Manual entry is the
  real path; no step sensor or health API is connected and nothing leaves the phone.
* **Billing**: debug/profile builds and tests use `MockBillingService` (unlocks Pro locally, **no payment**, labelled "Test build").
  **Release builds use `StoreBillingService`** (`in_app_purchase`: Google Play Billing / StoreKit), or force either with
  `--dart-define=BITELY_BILLING=store|mock`. Before shipping, create the subscriptions `bitely_pro_annual` and
  `bitely_pro_monthly` (each with a 7-day free-trial offer) in Play Console and App Store Connect. Purchases are acknowledged,
  restored on every launch, and each confirmation keeps Pro on for 7 days (offline grace), so cancelled subscriptions lapse.
  Verification is client-side by default; plug a backend into `PurchaseVerifier` for server-side receipt checks.

## iOS

The code is platform-neutral. `ios/` contains the bundle id `com.bitely.app`, the display name "KCALORA", the app icon, and the
camera and photo-library usage strings. Building needs macOS with Xcode: `cd ios && pod install && cd .. && flutter build ios`
(set your signing team in Xcode). This Linux box can't build or test iOS.

## Layout

```
lib/
  core/       theme, formatting, router (+ onboarding gate), app shell / floating nav
  data/       models, sqflite database + repositories (live streams), settings (shared_preferences)
  services/   goal_calculator, auth (PBKDF2), billing (mock), food_ai (mock + remote), barcode (OFF),
              recipe_import (JSON-LD), insights, csv_export, companion (store, generators, reactions),
              skills (catalogue, state, targets, streaks, forecast, balance, stats)
  state/      Riverpod providers
  screens/    onboarding, goal_wizard, paywall, today, log, history, insights, more, fasting, water,
              weight, recipes, meal_plan, settings, companion, skill (Companion Skill hub)
  widgets/    common UI kit, charts (ring, macro chips, bars, line, donut), pro (badges, upsell, locks),
              glass (backdrop, glow scenery, frosted glass, neon glow), companion (portrait frames, moods, cards), skills (skill card, bodies, confirm)
test/         services_test.dart + skills_test.dart (unit), screens_golden_test.dart (renders docs/screens)
docs/screens/ 32 screenshots rendered from the real widgets with seeded sample data (Dark Glass, free and Pro, companion + skill states)
```

Nutrition values are estimates, not medical advice.
