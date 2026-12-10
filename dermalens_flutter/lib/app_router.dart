import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dermalens_app/providers/app_preferences.dart';
import 'package:dermalens_app/screens/about_screen.dart';
import 'package:dermalens_app/screens/app_shell.dart';
import 'package:dermalens_app/screens/dermatologist_screen.dart';
import 'package:dermalens_app/screens/history_screen.dart';
import 'package:dermalens_app/screens/home_screen.dart';
import 'package:dermalens_app/screens/lesion_guide_screen.dart';
import 'package:dermalens_app/screens/onboarding_screen.dart';
import 'package:dermalens_app/screens/profile_screen.dart';
import 'package:dermalens_app/screens/results_screen.dart';
import 'package:dermalens_app/screens/scan_screen.dart';
import 'package:dermalens_app/screens/symptom_checker_screen.dart';

abstract final class AppRoutes {
  static const welcome = '/welcome';
  static const home = '/home';
  static const scan = '/scan';
  static const learn = '/learn';
  static const profile = '/profile';
  static const history = '/history';
  static const results = '/results';
  static const clinicians = '/clinicians';
  static const about = '/about';
  static const symptomNotes = '/symptom-notes';
}

GoRouter createAppRouter({
  required String initialLocation,
  required SharedPreferences? preferences,
}) {
  late final GoRouter router;
  router = GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(
        path: AppRoutes.welcome,
        builder: (context, state) => WelcomeScreen(
          onComplete: () async {
            try {
              await preferences?.setBool(onboardingCompletedKey, true);
            } catch (_) {
              // Never trap a user in a setup loop if preferences fail.
            } finally {
              router.go(AppRoutes.home);
            }
          },
        ),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            AppShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.home,
              builder: (context, state) => const HomeScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.scan,
              builder: (context, state) => const ScanScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.learn,
              builder: (context, state) => const LesionGuideScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.history,
              builder: (context, state) => const HistoryScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.profile,
              builder: (context, state) => const ProfileScreen(),
            ),
          ]),
        ],
      ),
      GoRoute(
        path: AppRoutes.results,
        builder: (context, state) => const ResultsScreen(),
      ),
      GoRoute(
        path: AppRoutes.clinicians,
        builder: (context, state) => const DermatologistScreen(),
      ),
      GoRoute(
        path: AppRoutes.about,
        builder: (context, state) => const AboutScreen(),
      ),
      GoRoute(
        path: AppRoutes.symptomNotes,
        builder: (context, state) => const SymptomCheckerScreen(),
      ),
    ],
  );
  return router;
}
