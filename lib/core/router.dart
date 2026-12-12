import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../screens/fasting.dart';
import '../screens/goal_wizard.dart';
import '../screens/history.dart';
import '../screens/insights.dart';
import '../screens/log.dart';
import '../screens/meal_plan.dart';
import '../screens/more.dart';
import '../screens/onboarding.dart';
import '../screens/paywall.dart';
import '../screens/recipes.dart';
import '../screens/settings.dart';
import '../screens/skill.dart';
import '../screens/today.dart';
import '../screens/water.dart';
import '../screens/weight.dart';
import '../state/providers.dart';
import 'shell.dart';
import '../screens/companion.dart';

/// Bridges Riverpod settings changes into go_router's refresh.
class _RouterRefresh extends ChangeNotifier {
  void ping() => notifyListeners();
}

/// First-run gate: welcome → sign-in/up (or guest) → body goal → Today.
String? gateRedirect(UserSettingsView s, String loc) {
  if (!s.onboardingSeen) return loc == '/welcome' ? null : '/welcome';
  if (!s.signedIn) return loc == '/auth' ? null : '/auth?mode=signin';
  if (!s.goalsConfigured) return (loc == '/goals' || loc == '/paywall') ? null : '/goals';
  if (loc == '/welcome' || (loc == '/auth' && !s.isGuest)) return '/today';
  return null;
}

/// Minimal view used by the redirect (keeps it unit-testable).
typedef UserSettingsView = ({bool onboardingSeen, bool signedIn, bool goalsConfigured, bool isGuest});

GoRouter buildRouter(Ref ref, {String initialLocation = '/today'}) {
  final refresh = _RouterRefresh();
  ref.listen(settingsProvider, (_, _) => refresh.ping());
  ref.onDispose(refresh.dispose);
  NoTransitionPage<void> tab(Widget child, GoRouterState s) => NoTransitionPage(key: s.pageKey, child: child);
  return GoRouter(
    initialLocation: initialLocation,
    refreshListenable: refresh,
    redirect: (context, state) {
      final s = ref.read(settingsProvider);
      return gateRedirect(
          (onboardingSeen: s.onboardingSeen, signedIn: s.signedIn, goalsConfigured: s.goalsConfigured, isGuest: s.isGuest),
          state.matchedLocation);
    },
    routes: [
      GoRoute(path: '/welcome', builder: (_, _) => const WelcomeScreen()),
      GoRoute(path: '/auth', builder: (_, s) => AuthScreen(signUp: s.uri.queryParameters['mode'] != 'signin')),
      GoRoute(path: '/goals', builder: (_, s) => GoalWizardScreen(editing: s.uri.queryParameters['edit'] == 'true')),
      GoRoute(
        path: '/paywall',
        pageBuilder: (_, s) => MaterialPage(
            key: s.pageKey, fullscreenDialog: true, child: PaywallScreen(feature: s.uri.queryParameters['from'] ?? '')),
      ),
      GoRoute(
        path: '/log',
        builder: (_, s) {
          final q = s.uri.queryParameters;
          final meal = q['meal'];
          return LogScreen(
            day: int.tryParse(q['day'] ?? '') ?? todayEpochDay(),
            meal: meal == null || meal.isEmpty ? null : MealType.parse(meal),
            editId: int.tryParse(q['edit'] ?? ''),
          );
        },
      ),
      ShellRoute(
        builder: (context, state, child) => AppShell(location: state.matchedLocation, child: child),
        routes: [
          GoRoute(path: '/today', pageBuilder: (_, s) => tab(const TodayScreen(), s)),
          GoRoute(path: '/insights', pageBuilder: (_, s) => tab(const InsightsScreen(), s)),
          GoRoute(
            path: '/more',
            pageBuilder: (_, s) => tab(const MoreScreen(), s),
            routes: [
              GoRoute(path: 'fasting', builder: (_, _) => const FastingScreen()),
              GoRoute(path: 'water', builder: (_, _) => const WaterScreen()),
              GoRoute(path: 'weight', builder: (_, _) => const WeightScreen()),
              GoRoute(path: 'history', builder: (_, _) => const HistoryScreen()),
              GoRoute(path: 'plan', builder: (_, _) => const MealPlanScreen()),
              GoRoute(path: 'settings', builder: (_, _) => const SettingsScreen()),
              GoRoute(path: 'companion', builder: (_, _) => const CompanionScreen()),
              GoRoute(path: 'skill', builder: (_, _) => const SkillScreen()),
              GoRoute(
                path: 'recipes',
                builder: (_, _) => const RecipesScreen(),
                routes: [
                  GoRoute(path: 'import', builder: (_, _) => const RecipeImportScreen()),
                  GoRoute(path: 'edit/:id', builder: (_, s) => RecipeEditorScreen(id: int.tryParse(s.pathParameters['id']!) ?? 0)),
                  GoRoute(path: ':id', builder: (_, s) => RecipeDetailScreen(id: int.tryParse(s.pathParameters['id']!) ?? 0)),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  );
}

final routerProvider = Provider<GoRouter>((ref) => buildRouter(ref));
