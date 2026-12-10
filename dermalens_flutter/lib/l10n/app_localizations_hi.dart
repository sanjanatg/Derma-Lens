// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Hindi (`hi`).
class AppLocalizationsHi extends AppLocalizations {
  AppLocalizationsHi([String locale = 'hi']) : super(locale);

  @override
  String get appTitle => 'डर्मालेन्स';

  @override
  String get welcomeTagline =>
      'त्वचा के घावों के बारे में सीखने के लिए एक शोध परियोजना।';

  @override
  String get researchModel => 'प्रायोगिक मॉडल';

  @override
  String get researchModelBody =>
      'ऐप एक प्रायोगिक छवि मॉडल चला सकता है, लेकिन व्यक्तिगत व्याख्या विश्वसनीय नहीं होने के कारण इसके वर्ग और कैंसर-संबंधी परिणाम नहीं दिखाता।';

  @override
  String get healthFirst => 'आपका स्वास्थ्य सबसे पहले';

  @override
  String get healthFirstBody =>
      'किसी चिंता को नकारने या पेशेवर देखभाल में देरी करने के लिए इस ऐप का उपयोग न करें। चिकित्सक आपकी त्वचा का संदर्भ सहित आकलन कर सकता है।';

  @override
  String get continueLabel => 'जारी रखें';

  @override
  String get noAccount => 'खाता या प्रोफ़ाइल बनाने की आवश्यकता नहीं है।';

  @override
  String get noMedicalResult => 'कोई चिकित्सीय परिणाम नहीं दिखाया जाता';

  @override
  String get fstLimitationTitle => 'त्वचा के रंग से संबंधित ज्ञात सीमा';

  @override
  String get fstLimitationBody =>
      'FST V–VI के लिए DDI मूल्यांकन समूह (n=207) में कैंसर-क्रम निर्धारण AUC 0.484 (95% CI 0.382–0.585) था; विश्वसनीय क्रम संकेत नहीं मिला। यह समूह-स्तरीय शोध परिणाम है, आपके या इस छवि का अनुमान नहीं।';

  @override
  String get learn => 'जानें';

  @override
  String get home => 'मुख्य पृष्ठ';

  @override
  String get scan => 'स्कैन';

  @override
  String get profile => 'प्रोफ़ाइल';
}
