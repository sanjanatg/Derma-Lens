// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'DermaLens';

  @override
  String get welcomeTagline =>
      'A research project for learning about skin lesions.';

  @override
  String get researchModel => 'Experimental model';

  @override
  String get researchModelBody =>
      'The app can run an experimental image model, but it withholds the model’s class and malignancy outputs because evaluation does not support reliable personal interpretation.';

  @override
  String get healthFirst => 'Your health comes first';

  @override
  String get healthFirstBody =>
      'Do not use this app to rule out a concern or delay professional care. A clinician can assess your skin in context.';

  @override
  String get continueLabel => 'Continue';

  @override
  String get noAccount => 'No account or profile setup is required.';

  @override
  String get noMedicalResult => 'No medical result is shown';

  @override
  String get fstLimitationTitle => 'Documented skin-tone limitation';

  @override
  String get fstLimitationBody =>
      'On the held-out DDI evaluation subset for FST V–VI (n=207), malignancy-ranking AUC was 0.484 (95% CI 0.382–0.585), showing no reliable ranking signal. This group-level research result is not an estimate about you or this image.';

  @override
  String get learn => 'Learn';

  @override
  String get home => 'Home';

  @override
  String get scan => 'Scan';

  @override
  String get profile => 'Profile';
}
