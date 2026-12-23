/// School level profiles — how Shule Altra adapts to Chekechea (pre-primary),
/// Primary, O-Level and A-Level schools.
///
/// Mirrors `src/lib/academics/level.ts` on the web side; keep the two in sync.
/// Facts pinned from official sources (December 2026): Primary runs Standard
/// 1–7 with PSLE, O-Level Form 1–4 with CSEE (CA 30% + exam 70%), A-Level
/// Form 5–6 with ACSEE (three combination subjects + General Studies), and
/// Chekechea carries no national exam — grades stay school-based.
library;

/// The four school levels the product supports.
enum SchoolLevel {
  prePrimary,
  primary,
  oLevel,
  aLevel,
}

const Map<SchoolLevel, String> kLevelLabels = <SchoolLevel, String>{
  SchoolLevel.prePrimary: 'Pre-Primary',
  SchoolLevel.primary: 'Primary',
  SchoolLevel.oLevel: 'O-Level',
  SchoolLevel.aLevel: 'A-Level',
};

/// Class span shown after the label, e.g. `Form 1–4`.
const Map<SchoolLevel, String> kLevelSublabels = <SchoolLevel, String>{
  SchoolLevel.prePrimary: 'Elimu ya Awali',
  SchoolLevel.primary: 'Standard 1–7',
  SchoolLevel.oLevel: 'Form 1–4',
  SchoolLevel.aLevel: 'Form 5–6',
};

/// Classes a school of this level enrolls — authoritative for admissions,
/// registers, roll call and timetables.
const Map<SchoolLevel, List<String>> kClassTiers = <SchoolLevel, List<String>>{
  SchoolLevel.prePrimary: <String>['Baby Class', 'Middle Class', 'Pre-Primary'],
  SchoolLevel.primary: <String>[
    'Standard 1',
    'Standard 2',
    'Standard 3',
    'Standard 4',
    'Standard 5',
    'Standard 6',
    'Standard 7',
  ],
  SchoolLevel.oLevel: <String>['Form 1', 'Form 2', 'Form 3', 'Form 4'],
  SchoolLevel.aLevel: <String>['Form 5', 'Form 6'],
};

/// National exam that grades the level (`NONE` for Chekechea).
const Map<SchoolLevel, String> kLevelExam = <SchoolLevel, String>{
  SchoolLevel.prePrimary: 'NONE',
  SchoolLevel.primary: 'PSLE',
  SchoolLevel.oLevel: 'CSEE',
  SchoolLevel.aLevel: 'ACSEE',
};

/// Subject pool for each level (TIE curricula).
const Map<SchoolLevel, List<String>> kLevelSubjects = <SchoolLevel, List<String>>{
  SchoolLevel.prePrimary: <String>[
    'Early Literacy',
    'Numeracy',
    'Creative Play',
    'Physical Development',
    'Social and Emotional Learning',
    'Health and Nutrition',
  ],
  SchoolLevel.primary: <String>[
    'Kiswahili',
    'English',
    'Mathematics',
    'Science and Technology',
    'Social Studies',
    'Vocational Skills',
    'Civics and Moral Education',
  ],
  SchoolLevel.oLevel: <String>[
    'Mathematics',
    'English',
    'Kiswahili',
    'Civics',
    'Physics',
    'Chemistry',
    'Biology',
    'Geography',
    'History',
    'Commerce',
    'Bookkeeping',
    'Agriculture',
    'Information and Computer Studies',
    'Fine Art',
    'Music',
    'Home Economics',
    'French',
    'Bible Knowledge',
    'Islamic Religious Knowledge',
  ],
  SchoolLevel.aLevel: <String>[
    'General Studies',
    'Physics',
    'Chemistry',
    'Biology',
    'Mathematics',
    'Geography',
    'History',
    'Kiswahili',
    'English Language',
    'Economics',
    'Commerce',
    'Accountancy',
    'Agriculture',
    'French',
    'Food and Human Nutrition',
  ],
};

/// Form I–IV subject groupings: eight subjects in Forms 1–2, History added in
/// Form 3, ten subjects (History + Commerce) in Form 4 — the NECTA CSEE path.
const Map<String, List<String>> kOLevelSubjectGroups = <String, List<String>>{
  'Form 1': <String>[
    'Mathematics',
    'English',
    'Kiswahili',
    'Civics',
    'Physics',
    'Chemistry',
    'Biology',
    'Geography',
  ],
  'Form 2': <String>[
    'Mathematics',
    'English',
    'Kiswahili',
    'Civics',
    'Physics',
    'Chemistry',
    'Biology',
    'Geography',
  ],
  'Form 3': <String>[
    'Mathematics',
    'English',
    'Kiswahili',
    'Civics',
    'Physics',
    'Chemistry',
    'Biology',
    'History',
  ],
  'Form 4': <String>[
    'Mathematics',
    'English',
    'Kiswahili',
    'Civics',
    'Physics',
    'Chemistry',
    'Biology',
    'Geography',
    'History',
    'Commerce',
  ],
};

/// NECTA continuous-assessment and final-exam shares (percent) for CSEE and
/// ACSEE — CA 30% + exam 70% (NECTA Act 2019 competence-based share; NECTA
/// circulars republished 2024). PSLE and Chekechea publish no split, so the
/// map omits them and recorded scores stand as-is.
const Map<SchoolLevel, List<int>> kAssessmentWeights = <SchoolLevel, List<int>>{
  SchoolLevel.oLevel: <int>[30, 70],
  SchoolLevel.aLevel: <int>[30, 70],
};

/// Annual fees per class (TZS) for each level's demo scale — matches the
/// website seed (`LEVEL_DEMO` in `src/lib/demo/seed-data.ts`).
const Map<SchoolLevel, Map<String, double>> kAnnualFeesByLevel =
    <SchoolLevel, Map<String, double>>{
  SchoolLevel.prePrimary: <String, double>{
    'Baby Class': 150000,
    'Middle Class': 150000,
    'Pre-Primary': 150000,
  },
  SchoolLevel.primary: <String, double>{
    'Standard 1': 200000,
    'Standard 2': 200000,
    'Standard 3': 200000,
    'Standard 4': 200000,
    'Standard 5': 250000,
    'Standard 6': 250000,
    'Standard 7': 250000,
  },
  SchoolLevel.oLevel: <String, double>{
    'Form 1': 450000,
    'Form 2': 450000,
    'Form 3': 600000,
    'Form 4': 600000,
  },
  SchoolLevel.aLevel: <String, double>{
    'Form 5': 650000,
    'Form 6': 650000,
  },
};

/// The demo school and the app default stay O-Level until a school's own
/// document says otherwise.
const SchoolLevel kDefaultSchoolLevel = SchoolLevel.oLevel;

extension SchoolLevelProfile on SchoolLevel {
  /// Short display name, e.g. `O-Level`.
  String get label => kLevelLabels[this]!;

  /// Class span shown after the label, e.g. `Form 1–4`.
  String get sublabel => kLevelSublabels[this]!;

  /// `O-Level · Form 1–4` style label.
  String get fullLabel => '$label · $sublabel';

  /// Classes this level enrolls.
  List<String> get tiers => kClassTiers[this]!;

  /// National exam code (`CSEE`, `ACSEE`, `PSLE`, `NONE`).
  String get exam => kLevelExam[this]!;

  /// Subject pool for the level.
  List<String> get subjects => kLevelSubjects[this]!;

  /// CA/exam split (`[30, 70]`), or null when the exam body publishes none.
  List<int>? get assessmentWeights => kAssessmentWeights[this];

  /// Caption shown on report cards and parent messages.
  String get gradingLabel => switch (this) {
        SchoolLevel.oLevel => 'NECTA CSEE',
        SchoolLevel.aLevel => 'NECTA ACSEE',
        SchoolLevel.primary => 'NECTA PSLE',
        SchoolLevel.prePrimary => 'School-based',
      };

  /// Subjects a class sits — Form I–IV follow the NECTA groupings, other
  /// levels use the level pool (and A-Level adds the learner's combination).
  List<String> subjectsForClass(String className) => switch (this) {
        SchoolLevel.oLevel => kOLevelSubjectGroups[className] ?? subjects,
        _ => subjects,
      };

  /// Annual fee for a class at this level (falls back to the level's first
  /// fee so a renamed tier never throws).
  double annualFeeFor(String className) {
    final fees = kAnnualFeesByLevel[this] ?? kAnnualFeesByLevel[SchoolLevel.oLevel]!;
    return fees[className] ?? fees.values.first;
  }
}

/// Resolve any level-shaped input — a level id (`o_level`), a display label
/// (`O-Level`), an alias (`Advance`, `Chekechea`), a school/identity document
/// (`{ academicLevel }`, `{ level }`, `{ type }`) or a class name
/// (`Standard 7`, `Form 2`) — into its profile. Unknown input falls back to
/// the O-Level default.
SchoolLevel resolveSchoolLevel(Object? raw) {
  String? text;
  if (raw is SchoolLevel) return raw;
  if (raw is String) {
    text = raw;
  } else if (raw is Map) {
    final value = raw['level'] ?? raw['academicLevel'] ?? raw['academic_level'];
    if (value is String) {
      text = value;
    } else {
      final type = raw['type'];
      if (type == 'pre_primary') return SchoolLevel.prePrimary;
      if (type == 'primary') return SchoolLevel.primary;
      if (type == 'secondary') return SchoolLevel.oLevel;
    }
  }
  if (text == null || text.trim().isEmpty) return kDefaultSchoolLevel;

  final key = text.trim().toLowerCase().replaceAll(RegExp(r'[\s_]+'), '-');
  const aliases = <String, SchoolLevel>{
    'pre-primary': SchoolLevel.prePrimary,
    'preprimary': SchoolLevel.prePrimary,
    'chekechea': SchoolLevel.prePrimary,
    'elimu-ya-awali': SchoolLevel.prePrimary,
    'nursery': SchoolLevel.prePrimary,
    'kindergarten': SchoolLevel.prePrimary,
    'primary': SchoolLevel.primary,
    'msingi': SchoolLevel.primary,
    'psle': SchoolLevel.primary,
    'o-level': SchoolLevel.oLevel,
    'olevel': SchoolLevel.oLevel,
    'ordinary': SchoolLevel.oLevel,
    'ordinary-level': SchoolLevel.oLevel,
    'csee': SchoolLevel.oLevel,
    'ftna': SchoolLevel.oLevel,
    'a-level': SchoolLevel.aLevel,
    'alevel': SchoolLevel.aLevel,
    'advance': SchoolLevel.aLevel,
    'advanced': SchoolLevel.aLevel,
    'advanced-level': SchoolLevel.aLevel,
    'acsee': SchoolLevel.aLevel,
  };
  final alias = aliases[key] ?? aliases[text.trim().toLowerCase()];
  if (alias != null) return alias;

  // Class names double as level hints: "Standard 7" → primary,
  // "Form 2" → O-Level, "Form 5" → A-Level.
  if (key.startsWith('standard')) return SchoolLevel.primary;
  final form = RegExp(r'^form-(\d+)$').firstMatch(key);
  if (form != null) {
    final year = int.parse(form.group(1)!);
    if (year >= 1 && year <= 4) return SchoolLevel.oLevel;
    if (year >= 5 && year <= 6) return SchoolLevel.aLevel;
  }
  return kDefaultSchoolLevel;
}
