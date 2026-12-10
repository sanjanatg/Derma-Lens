class LesionClassInfo {
  const LesionClassInfo({
    required this.code,
    required this.name,
    required this.description,
    required this.sourceName,
    required this.sourceUrl,
  });

  final String code;
  final String name;
  final String description;
  final String sourceName;
  final String sourceUrl;

  String get title => '$name ($code)';
}

/// Educational context for the model's labels. These descriptions explain
/// label names only; they do not interpret a user's image.
const lesionClasses = <LesionClassInfo>[
  LesionClassInfo(
    code: 'MEL',
    name: 'Melanoma',
    description:
        'Melanoma is a type of skin cancer. A model score cannot determine whether a spot is melanoma; a new or changing spot should be assessed by a clinician.',
    sourceName: 'American Academy of Dermatology: melanoma and skin cancer',
    sourceUrl: 'https://www.aad.org/public/diseases/skin-cancer',
  ),
  LesionClassInfo(
    code: 'BCC',
    name: 'Basal cell carcinoma',
    description:
        'Basal cell carcinoma is a type of skin cancer. Its appearance varies, and a clinician must assess a suspicious growth.',
    sourceName: 'American Academy of Dermatology: basal cell carcinoma',
    sourceUrl:
        'https://www.aad.org/public/diseases/skin-cancer/basal-cell-carcinoma/',
  ),
  LesionClassInfo(
    code: 'SCC',
    name: 'Squamous cell carcinoma',
    description:
        'Squamous cell carcinoma is a type of skin cancer. Rough, scaly, firm, or non-healing spots can have many causes and need professional assessment.',
    sourceName: 'American Academy of Dermatology: skin cancer types',
    sourceUrl: 'https://www.aad.org/public/diseases/skin-cancer/types/common',
  ),
  LesionClassInfo(
    code: 'AK',
    name: 'Actinic keratosis',
    description:
        'Actinic keratosis is a sun-associated skin growth. Some can develop into squamous cell carcinoma, so a clinician should assess a suspected spot.',
    sourceName: 'American Academy of Dermatology: actinic keratosis',
    sourceUrl:
        'https://www.aad.org/public/diseases/skin-cancer/actinic-keratosis-overview',
  ),
  LesionClassInfo(
    code: 'NV',
    name: 'Melanocytic nevus (mole)',
    description:
        'Moles (nevi) are common. A new or changing spot should be checked by a dermatologist; the model cannot identify a mole.',
    sourceName: 'American Academy of Dermatology: moles',
    sourceUrl: 'https://www.aad.org/public/diseases/a-z/moles-overview',
  ),
  LesionClassInfo(
    code: 'BKL',
    name: 'Benign keratosis model class',
    description:
        'This is a broad dataset label, not a confirmed diagnosis or a single specific growth. Similar-looking spots can have different causes.',
    sourceName: 'American Academy of Dermatology: seborrheic keratoses',
    sourceUrl:
        'https://www.aad.org/public/diseases/a-z/seborrheic-keratoses-overview',
  ),
  LesionClassInfo(
    code: 'DF',
    name: 'Dermatofibroma',
    description:
        'Dermatofibromas are commonly benign fibrous nodules, but this model output cannot diagnose one or rule out another cause.',
    sourceName: 'DermNet: dermatofibroma',
    sourceUrl: 'https://dermnetnz.org/topics/dermatofibroma',
  ),
  LesionClassInfo(
    code: 'VASC',
    name: 'Vascular lesion model class',
    description:
        'This broad label does not identify a specific vascular lesion. Some examples, such as cherry angiomas, are benign; a clinician can assess an individual spot.',
    sourceName: 'DermNet: cherry angioma',
    sourceUrl: 'https://dermnetnz.org/topics/cherry-angioma',
  ),
];
