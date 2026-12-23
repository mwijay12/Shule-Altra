/**
 * School level profiles — the single source of truth for how Shule Altra
 * adapts to Chekechea (pre-primary), Primary, O-Level and A-Level schools.
 *
 * Facts pinned from official sources (December 2026):
 * - Structure: pre-primary ("Elimu ya Awali"; commonly Baby/Middle/Pre-Primary
 *   classes, one year in government schools), primary Standard 1–7 with PSLE
 *   at the end, O-Level Form 1–4 with CSEE (the Form II national exam feeds
 *   CSEE continuous assessment), A-Level Form 5–6 with ACSEE — three principal
 *   combination subjects plus compulsory General Studies.
 * - Weighting: NECTA CSEE and ACSEE combine school-based continuous assessment
 *   (CA) at 30% with the final examination at 70% (NECTA Act 2019
 *   competence-based share; NECTA circulars republished 2024). The ETP 1995
 *   rule of 50/50 is the historical rule and no longer how results are tallied.
 *   PSLE publishes no CA/exam split, so recorded subject scores stand as-is.
 * - ACSEE divisions: from the three combination subjects only (General Studies
 *   is graded but never counts), A=1 … F=7, fewer points is better —
 *   I: 3–9, II: 10–12, III: 13–17, IV: 18–19, 0: 20–21 (NECTA examination
 *   guide, checked against published results).
 * - O-Level subject groupings: Form 1–2 core eight, Form 3 adds History,
 *   Form 4 adds History + Commerce (max ten subjects at one CSEE sitting).
 *
 * The demo school stays on `o_level`, so every derived default keeps the
 * existing O-Level behaviour byte-identical.
 */

import {
  calculateAcseeGrade,
  getCSEEGrade,
  getPSLEGrade,
  type GradeResult,
} from '@/lib/necta-logic';

export type SchoolLevel = 'pre_primary' | 'primary' | 'o_level' | 'a_level';
export type NectaExam = 'CSEE' | 'ACSEE' | 'PSLE' | 'NONE';

/** NECTA continuous-assessment share (percent) and final-exam share (percent). */
export interface AssessmentWeights {
  readonly ca: number;
  readonly exam: number;
}

export interface LevelProfile {
  readonly id: SchoolLevel;
  /** Short display name, e.g. `O-Level`. */
  readonly label: string;
  /** Class span shown after the label, e.g. `Form 1–4`. */
  readonly sublabel: string;
  /** School category stored on the school document. */
  readonly type: 'pre_primary' | 'primary' | 'secondary';
  /** Classes/streams a school of this level enrolls (authoritative for admissions). */
  readonly tiers: readonly string[];
  /** National exam that grades the level, or NONE when there is none. */
  readonly exam: NectaExam;
  /** Full subject pool for the level. */
  readonly subjects: readonly string[];
  /** Per-class subject groupings (O-Level Form 1–4 today). */
  readonly subjectGroups?: Readonly<Record<string, readonly string[]>>;
  /** CA/exam split; null when the exam body publishes no split (PSLE, Chekechea). */
  readonly assessment: AssessmentWeights | null;
  /** Principal combinations offered (A-Level only). */
  readonly combinations?: readonly string[];
  readonly features: {
    readonly nationalExam: boolean;
    readonly divisions: boolean;
    readonly ftnaCheckpoint: boolean;
    readonly guardianExamAlerts: boolean;
  };
}

const O_LEVEL_GROUPS = {
  'Form 1': ['Mathematics', 'English', 'Kiswahili', 'Civics', 'Physics', 'Chemistry', 'Biology', 'Geography'],
  'Form 2': ['Mathematics', 'English', 'Kiswahili', 'Civics', 'Physics', 'Chemistry', 'Biology', 'Geography'],
  'Form 3': ['Mathematics', 'English', 'Kiswahili', 'Civics', 'Physics', 'Chemistry', 'Biology', 'History'],
  'Form 4': ['Mathematics', 'English', 'Kiswahili', 'Civics', 'Physics', 'Chemistry', 'Biology', 'Geography', 'History', 'Commerce'],
} as const;

const PRIMARY_SUBJECTS = [
  'Kiswahili',
  'English',
  'Mathematics',
  'Science and Technology',
  'Social Studies',
  'Vocational Skills',
  'Civics and Moral Education',
] as const;

export const LEVELS = {
  pre_primary: {
    id: 'pre_primary',
    label: 'Pre-Primary',
    sublabel: 'Elimu ya Awali',
    type: 'pre_primary',
    // Government pre-primary is commonly one year ("Pre-Primary"); private
    // schools often run Baby → Middle → Pre-Primary. All three are offered.
    tiers: ['Baby Class', 'Middle Class', 'Pre-Primary'],
    exam: 'NONE',
    subjects: [
      'Early Literacy',
      'Numeracy',
      'Creative Play',
      'Physical Development',
      'Social and Emotional Learning',
      'Health and Nutrition',
    ],
    assessment: null,
    features: {
      nationalExam: false,
      divisions: false,
      ftnaCheckpoint: false,
      guardianExamAlerts: false,
    },
  },
  primary: {
    id: 'primary',
    label: 'Primary',
    sublabel: 'Standard 1–7',
    type: 'primary',
    tiers: ['Standard 1', 'Standard 2', 'Standard 3', 'Standard 4', 'Standard 5', 'Standard 6', 'Standard 7'],
    exam: 'PSLE',
    subjects: PRIMARY_SUBJECTS,
    subjectGroups: Object.fromEntries(
      ['Standard 1', 'Standard 2', 'Standard 3', 'Standard 4', 'Standard 5', 'Standard 6', 'Standard 7'].map((tier) => [tier, PRIMARY_SUBJECTS])
    ),
    // NECTA publishes no CA/exam split for PSLE — recorded scores stand.
    assessment: null,
    features: {
      nationalExam: true,
      divisions: false,
      ftnaCheckpoint: false,
      guardianExamAlerts: true,
    },
  },
  o_level: {
    id: 'o_level',
    label: 'O-Level',
    sublabel: 'Form 1–4',
    type: 'secondary',
    tiers: ['Form 1', 'Form 2', 'Form 3', 'Form 4'],
    exam: 'CSEE',
    subjects: [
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
    subjectGroups: O_LEVEL_GROUPS,
    // Current NECTA rule: CA 30% + final exam 70% (see file header).
    assessment: { ca: 30, exam: 70 },
    features: {
      nationalExam: true,
      divisions: true,
      ftnaCheckpoint: true,
      guardianExamAlerts: true,
    },
  },
  a_level: {
    id: 'a_level',
    label: 'A-Level',
    sublabel: 'Form 5–6',
    type: 'secondary',
    tiers: ['Form 5', 'Form 6'],
    exam: 'ACSEE',
    subjects: [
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
    // Same 30/70 CA split as CSEE (NECTA circulars republished 2024).
    assessment: { ca: 30, exam: 70 },
    combinations: [
      'PCM',
      'PCB',
      'PGM',
      'EGM',
      'CBG',
      'CBA',
      'CBN',
      'HGL',
      'HGK',
      'HKL',
      'KLF',
      'ECA',
      'HGE',
    ],
    features: {
      nationalExam: true,
      divisions: true,
      ftnaCheckpoint: false,
      guardianExamAlerts: true,
    },
  },
} as const satisfies Record<SchoolLevel, LevelProfile>;

export type { LevelProfile as SchoolLevelProfile };

/**
 * Principal subjects behind each A-Level combination code (TIE list).
 * The compulsory General Studies sits outside every combination.
 */
export const A_LEVEL_COMBINATIONS: Readonly<Record<string, readonly string[]>> = {
  PCM: ['Physics', 'Chemistry', 'Mathematics'],
  PCB: ['Physics', 'Chemistry', 'Biology'],
  PGM: ['Physics', 'Geography', 'Mathematics'],
  EGM: ['Economics', 'Geography', 'Mathematics'],
  CBG: ['Chemistry', 'Biology', 'Geography'],
  CBA: ['Chemistry', 'Biology', 'Agriculture'],
  CBN: ['Chemistry', 'Biology', 'Food and Human Nutrition'],
  HGL: ['History', 'Geography', 'English Language'],
  HGK: ['History', 'Geography', 'Kiswahili'],
  HKL: ['History', 'Kiswahili', 'English Language'],
  KLF: ['Kiswahili', 'English Language', 'French'],
  ECA: ['Economics', 'Commerce', 'Accountancy'],
  HGE: ['History', 'Geography', 'Economics'],
};

export const DEFAULT_LEVEL: SchoolLevel = 'o_level';

export const LEVEL_OPTIONS: ReadonlyArray<{ value: SchoolLevel; label: string }> = [
  { value: 'pre_primary', label: 'Pre-Primary (Chekechea)' },
  { value: 'primary', label: 'Primary · Standard 1–7' },
  { value: 'o_level', label: 'O-Level · Form 1–4' },
  { value: 'a_level', label: 'A-Level · Form 5–6' },
];

/** Accepted spellings of a level, normalised to lowercase with hyphens. */
const LEVEL_ALIASES: Readonly<Record<string, SchoolLevel>> = {
  'pre-primary': 'pre_primary',
  preprimary: 'pre_primary',
  chekechea: 'pre_primary',
  'elimu-ya-awali': 'pre_primary',
  nursery: 'pre_primary',
  kindergarten: 'pre_primary',
  primary: 'primary',
  msingi: 'primary',
  psle: 'primary',
  standard: 'primary',
  'o-level': 'o_level',
  olevel: 'o_level',
  ordinary: 'o_level',
  'ordinary-level': 'o_level',
  csee: 'o_level',
  ftna: 'o_level',
  'a-level': 'a_level',
  alevel: 'a_level',
  advance: 'a_level',
  advanced: 'a_level',
  'advanced-level': 'a_level',
  acsee: 'a_level',
};

function normaliseLevelKey(value: string): string {
  return value.trim().toLowerCase().replace(/[\s_]+/g, '-');
}

/**
 * Resolve any level-shaped input — a level id (`o_level`), a display label
 * (`O-Level`), an alias (`Advance`, `Chekechea`), a school/identity document
 * (`{ academicLevel }`, `{ level }`, `{ type }`) — into its profile.
 * Unknown input falls back to the demo's O-Level default.
 */
export function resolveLevel(input?: unknown): LevelProfile {
  const raw =
    typeof input === 'string'
      ? input
      : input && typeof input === 'object'
        ? ((input as Record<string, unknown>).level ??
          (input as Record<string, unknown>).academicLevel ??
          (input as Record<string, unknown>).academic_level)
        : undefined;

  if (typeof raw === 'string' && raw.trim()) {
    const key = normaliseLevelKey(raw);
    const id = LEVEL_ALIASES[key] ?? LEVEL_ALIASES[raw.trim().toLowerCase()];
    if (id) return LEVELS[id];
    // Class names double as level hints (AI scan, imported registers):
    // "Standard 7" → primary, "Form 2" → O-Level, "Form 5" → A-Level.
    if (key.startsWith('standard')) return LEVELS.primary;
    const form = /^form-(\d+)$/.exec(key);
    if (form) {
      const year = Number(form[1]);
      if (year >= 1 && year <= 4) return LEVELS.o_level;
      if (year >= 5 && year <= 6) return LEVELS.a_level;
    }
  }

  if (input && typeof input === 'object') {
    const type = (input as Record<string, unknown>).type;
    if (type === 'pre_primary') return LEVELS.pre_primary;
    if (type === 'primary') return LEVELS.primary;
    if (type === 'secondary') return LEVELS.o_level;
  }

  return LEVELS[DEFAULT_LEVEL];
}

export function levelProfile(level: SchoolLevel): LevelProfile {
  return LEVELS[level];
}

export function tiersFor(level: SchoolLevel): readonly string[] {
  return LEVELS[level].tiers;
}

/** `O-Level · Form 1–4` style label for any level. */
export function academicLevelLabel(level: SchoolLevel): string {
  const profile = LEVELS[level];
  return `${profile.label} · ${profile.sublabel}`;
}

/** Report/email grading caption: `NECTA CSEE`, `NECTA PSLE`, `School-based`. */
export function gradingLabelFor(level: SchoolLevel): string {
  switch (LEVELS[level].exam) {
    case 'CSEE':
      return 'NECTA CSEE';
    case 'ACSEE':
      return 'NECTA ACSEE';
    case 'PSLE':
      return 'NECTA PSLE';
    default:
      return 'School-based';
  }
}

/**
 * Combine a continuous-assessment mark with a final-exam mark using the
 * level's NECTA weights. With no published split (PSLE, Chekechea) the
 * recorded exam score stands.
 */
export function combineAssessment(
  ca: number,
  exam: number,
  weights: AssessmentWeights | null
): number {
  if (!weights) return Math.round(exam * 10) / 10;
  const weighted = (ca * weights.ca + exam * weights.exam) / 100;
  return Math.round(weighted * 10) / 10;
}

/** NECTA grade for a level's exam scale; null when the level has no exam. */
export function nectaGradeFor(profile: LevelProfile, score: number): GradeResult | null {
  switch (profile.exam) {
    case 'CSEE':
      return getCSEEGrade(score);
    case 'ACSEE':
      return calculateAcseeGrade(score);
    case 'PSLE':
      return getPSLEGrade(score);
    default:
      return null;
  }
}
