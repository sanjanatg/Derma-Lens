import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dermalens_app/app_router.dart';
import 'package:dermalens_app/theme/app_theme.dart';
import 'package:dermalens_app/providers/app_preferences.dart';
import 'package:dermalens_app/providers/analysis_provider.dart';
import 'package:dermalens_app/l10n/app_localizations.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Download the Stitch typeface if it is not cached on the device. This keeps
  // the selected typography from throwing during startup on a fresh install.
  GoogleFonts.config.allowRuntimeFetching = true;

  final container = ProviderContainer();

  // Pre-load the TFLite model to prevent runtime delays during the first scan.
  try {
    await container.read(inferenceServiceProvider).loadModel();
  } catch (e) {
    debugPrint('Model warmup failed: $e');
  }

  SharedPreferences? preferences;
  try {
    preferences = await SharedPreferences.getInstance();
  } catch (error) {
    debugPrint(
        'Preferences unavailable; opening the app without setup gating: $error');
  }

  var welcomeComplete = true;
  if (preferences != null) {
    final saved = preferences.getBool(onboardingCompletedKey);
    if (saved != null) {
      welcomeComplete = saved;
    } else {
      // Migrate existing installs. The old flag was set before onboarding was
      // displayed, so false means the user had already entered the app.
      welcomeComplete = preferences.getBool('firstLaunch') == false;
      await preferences.setBool(onboardingCompletedKey, welcomeComplete);
    }
  }

  final router = createAppRouter(
    initialLocation: welcomeComplete ? AppRoutes.home : AppRoutes.welcome,
    preferences: preferences,
  );

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: DermaLensApp(router: router),
    ),
  );
}

class DermaLensApp extends StatelessWidget {
  const DermaLensApp({super.key, required this.router});

  final GoRouter router;

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      onGenerateTitle: (context) => AppLocalizations.of(context)!.appTitle,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: router,
    );
  }
}
