import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dermalens_app/app_router.dart';
import 'package:dermalens_app/providers/app_preferences.dart';
import 'package:dermalens_app/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('welcome completes once and routes into the tab shell',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final router = createAppRouter(
      initialLocation: AppRoutes.welcome,
      preferences: preferences,
    );
    await tester.pumpWidget(ProviderScope(child: DermaLensApp(router: router)));
    expect(find.text('A research project for learning about skin lesions.'),
        findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Continue'),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Continue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(preferences.getBool(onboardingCompletedKey), isTrue);
    expect(router.routerDelegate.currentConfiguration.uri.path, AppRoutes.home);
    router.dispose();
  });

  testWidgets('completed onboarding starts at home without welcome gate',
      (tester) async {
    SharedPreferences.setMockInitialValues({onboardingCompletedKey: true});
    final preferences = await SharedPreferences.getInstance();
    final router = createAppRouter(
      initialLocation: AppRoutes.home,
      preferences: preferences,
    );
    await tester.pumpWidget(ProviderScope(child: DermaLensApp(router: router)));
    expect(find.text('A research project for learning about skin lesions.'),
        findsNothing);
    expect(find.text('Home'), findsWidgets);
    router.dispose();
  });

  testWidgets('incomplete onboarding resumes at welcome after restart',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final firstRouter = createAppRouter(
      initialLocation: AppRoutes.welcome,
      preferences: preferences,
    );
    await tester
        .pumpWidget(ProviderScope(child: DermaLensApp(router: firstRouter)));
    expect(find.text('A research project for learning about skin lesions.'),
        findsOneWidget);

    final restartedRouter = createAppRouter(
      initialLocation: preferences.getBool(onboardingCompletedKey) == true
          ? AppRoutes.home
          : AppRoutes.welcome,
      preferences: preferences,
    );
    await tester.pumpWidget(
        ProviderScope(child: DermaLensApp(router: restartedRouter)));
    expect(find.text('A research project for learning about skin lesions.'),
        findsOneWidget);
    firstRouter.dispose();
    restartedRouter.dispose();
  });
}
