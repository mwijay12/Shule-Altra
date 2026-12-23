/**
 * @fileOverview Level adaptation guard.
 *
 * Shule Altra must genuinely adapt to Chekechea (pre-primary), Primary,
 * O-Level and A-Level schools instead of being a re-skinned O-Level build:
 * per-level class tiers and subject groupings, NECTA CA/exam weighting,
 * grade scales and division rules, admissions validation, and parent-facing
 * grading captions. The demo school stays O-Level, so this suite also pins
 * the O-Level back-compat contract the rest of the smokes rely on.
 */
import assert from 'node:assert/strict';

import {
  A_LEVEL_COMBINATIONS,
  DEFAULT_LEVEL,
  LEVELS,
  LEVEL_OPTIONS,
  academicLevelLabel,
  combineAssessment,
  gradingLabelFor,
  nectaGradeFor,
  resolveLevel,
  type SchoolLevel,
} from '../../src/lib/academics/level';
import {
  ACADEMIC_LEVEL,
  ACADEMIC_LEVEL_LABEL,
  DEFAULT_CLASS,
  DEFAULT_SCHOOL_TYPE,
  O_LEVEL_CLASSES,
  classOptions,
  classOptionsFor,
} from '../../src/lib/academics/config';
import { classifyAcseeDivision, type SubjectGrade } from '../../src/lib/necta-logic';
import { DEMO_SCHEMA_VERSION, buildDemoDataset } from '../../src/lib/demo/seed-data';
import { oLevelStudentSchema, studentSchemaFor } from '../../src/lib/validations/student';
import { renderEmail, SCHOOL } from '../../src/lib/email/templates';

let failures = 0;
function check(label: string, run: () => void) {
  try {
    run();
    console.log(`OK   ${label}`);
  } catch (error: any) {
    failures += 1;
    console.log(`FAIL ${label}: ${String(error?.message).slice(0, 300)}`);
  }
}

const ALL_LEVELS: SchoolLevel[] = ['pre_primary', 'primary', 'o_level', 'a_level'];

// ── Registry shape ──────────────────────────────────────────────────────────
check('every school level is registered with distinct tiers and exams', () => {
  assert.deepEqual(Object.keys(LEVELS).sort(), [...ALL_LEVELS].sort());
  const tierSets = ALL_LEVELS.map((level) => LEVELS[level].tiers.join('|'));
  assert.equal(new Set(tierSets).size, ALL_LEVELS.length, 'tiers differ per level');
  assert.equal(LEVELS.pre_primary.exam, 'NONE');
  assert.equal(LEVELS.primary.exam, 'PSLE');
  assert.equal(LEVELS.o_level.exam, 'CSEE');
  assert.equal(LEVELS.a_level.exam, 'ACSEE');
  for (const level of ALL_LEVELS) {
    assert.ok(LEVELS[level].tiers.length > 0, `${level} has tiers`);
    assert.ok(LEVELS[level].subjects.length > 0, `${level} has subjects`);
    assert.ok(LEVELS[level].label && LEVELS[level].sublabel, `${level} has labels`);
  }
});

check('level options cover Chekechea, Primary, O-Level and Advance', () => {
  assert.deepEqual(LEVEL_OPTIONS.map((option) => option.value).sort(), [...ALL_LEVELS].sort());
  assert.match(LEVEL_OPTIONS[0].label, /Chekechea/);
});

// ── O-Level back-compat (the demo contract) ────────────────────────────────
check('O-Level exports still resolve to the seeded demo scope', () => {
  assert.equal(DEFAULT_LEVEL, 'o_level');
  assert.deepEqual([...O_LEVEL_CLASSES], ['Form 1', 'Form 2', 'Form 3', 'Form 4']);
  assert.equal(O_LEVEL_CLASSES, LEVELS.o_level.tiers);
  assert.equal(ACADEMIC_LEVEL, 'O-Level');
  assert.equal(ACADEMIC_LEVEL_LABEL, 'O-Level · Form 1–4');
  assert.equal(DEFAULT_SCHOOL_TYPE, 'secondary');
  assert.equal(DEFAULT_CLASS, 'Form 1');
  assert.deepEqual([...classOptions(undefined, { oLevelOnly: true })], [...O_LEVEL_CLASSES]);
  assert.deepEqual([...classOptionsFor('o_level')], [...O_LEVEL_CLASSES]);
});

// ── Form I–IV subject groupings ────────────────────────────────────────────
check('Form 1–4 subject groupings grow from eight to ten subjects', () => {
  const groups = LEVELS.o_level.subjectGroups!;
  assert.deepEqual(Object.keys(groups), ['Form 1', 'Form 2', 'Form 3', 'Form 4']);
  assert.equal(groups['Form 1'].length, 8);
  assert.equal(groups['Form 2'].length, 8);
  assert.equal(groups['Form 3'].length, 8);
  assert.ok(groups['Form 3'].includes('History'));
  assert.equal(groups['Form 4'].length, 10);
  for (const className of O_LEVEL_CLASSES) {
    for (const subject of groups[className]) {
      assert.ok(LEVELS.o_level.subjects.includes(subject), `${subject} known at O-Level`);
    }
  }
  // The demo seed draws its grade rows from these same groups.
  const dataset = buildDemoDataset();
  const gradeRows = Object.entries(dataset).filter(([path]) => path.includes('/grades/'));
  assert.ok(gradeRows.length > 0, 'demo grades exist');
  const form4 = gradeRows.find(([, row]) => row.class === 'Form 4');
  assert.ok(form4, 'Form 4 grades seeded');
  assert.ok(groups['Form 4'].includes(form4![1].subject), 'seeded subject sits in the Form 4 grouping');
});

// ── CA vs NECTA exam weighting ─────────────────────────────────────────────
check('CSEE and ACSEE weight CA at 30% with the final exam at 70%', () => {
  assert.deepEqual(LEVELS.o_level.assessment, { ca: 30, exam: 70 });
  assert.deepEqual(LEVELS.a_level.assessment, { ca: 30, exam: 70 });
  assert.equal(combineAssessment(80, 60, { ca: 30, exam: 70 }), 66);
  assert.equal(combineAssessment(0, 70, { ca: 30, exam: 70 }), 49);
  assert.equal(combineAssessment(100, 100, { ca: 30, exam: 70 }), 100);
});

check('PSLE and Chekechea publish no CA/exam split, so scores stand', () => {
  assert.equal(LEVELS.primary.assessment, null);
  assert.equal(LEVELS.pre_primary.assessment, null);
  assert.equal(combineAssessment(90, 55, null), 55);
});

check('each level grades on its own NECTA scale', () => {
  const csee = nectaGradeFor(LEVELS.o_level, 80);
  assert.equal(csee?.grade, 'A');
  assert.equal(csee?.points, 1);
  const acsee = nectaGradeFor(LEVELS.a_level, 80);
  assert.equal(acsee?.grade, 'A');
  const psle = nectaGradeFor(LEVELS.primary, 41);
  assert.equal(psle?.grade, 'A');
  assert.equal(nectaGradeFor(LEVELS.pre_primary, 80), null);
});

// ── A-Level combinations and divisions ─────────────────────────────────────
check('A-Level offers the standard combinations plus General Studies', () => {
  const combinations: readonly string[] = LEVELS.a_level.combinations!;
  for (const combo of ['PCM', 'PCB', 'HGE', 'ECA', 'HGK']) {
    assert.ok(combinations.includes(combo), `${combo} offered`);
  }
  assert.ok(LEVELS.a_level.subjects.includes('General Studies'), 'GS is compulsory');
  assert.deepEqual([...LEVELS.a_level.tiers], ['Form 5', 'Form 6']);
});

check('ACSEE divisions count only the three combination subjects', () => {
  const grade = (subject: string, score: number): SubjectGrade => {
    const detail = nectaGradeFor(LEVELS.a_level, score)!;
    return { subject, score, grade: detail.grade, points: detail.points };
  };
  // C + C + D = 3 + 3 + 4 = 10 → Division II (NECTA rule, checked 2026-12-07).
  const trio = [grade('Physics', 62), grade('Chemistry', 66), grade('Mathematics', 52)];
  const withGs = [...trio, grade('General Studies', 90)];
  const result = classifyAcseeDivision(withGs);
  assert.equal(result.totalPoints, 10);
  assert.equal(result.division, 'II');
  // General Studies never moves the division.
  assert.equal(classifyAcseeDivision(trio).division, result.division);
  // Three A principals = 3 points → Division I.
  assert.equal(classifyAcseeDivision([grade('Physics', 85), grade('Chemistry', 82), grade('Mathematics', 91)]).division, 'I');
  // Two subjects only → incomplete, not a guessed division.
  assert.equal(classifyAcseeDivision(trio.slice(0, 2)).division, '0');
});

// ── Level resolution (identity documents, aliases) ─────────────────────────
check('resolveLevel reads labels, ids, aliases and school documents', () => {
  assert.equal(resolveLevel('o_level').id, 'o_level');
  assert.equal(resolveLevel('O-Level').id, 'o_level');
  assert.equal(resolveLevel('A-Level').id, 'a_level');
  assert.equal(resolveLevel('Advance').id, 'a_level');
  assert.equal(resolveLevel('Primary').id, 'primary');
  assert.equal(resolveLevel('Standard 7').id, 'primary');
  assert.equal(resolveLevel('Pre-Primary').id, 'pre_primary');
  assert.equal(resolveLevel('Chekechea').id, 'pre_primary');
  assert.equal(resolveLevel('Elimu ya Awali').id, 'pre_primary');
  assert.equal(resolveLevel({ academicLevel: 'Primary' }).id, 'primary');
  assert.equal(resolveLevel({ level: 'a_level' }).id, 'a_level');
  assert.equal(resolveLevel({ type: 'primary' }).id, 'primary');
  assert.equal(resolveLevel({ type: 'secondary' }).id, 'o_level');
  assert.equal(resolveLevel(undefined).id, 'o_level');
  assert.equal(resolveLevel('not a level').id, 'o_level');
});

check('labels and grading captions follow the level', () => {
  assert.equal(academicLevelLabel('o_level'), 'O-Level · Form 1–4');
  assert.equal(academicLevelLabel('primary'), 'Primary · Standard 1–7');
  assert.equal(academicLevelLabel('a_level'), 'A-Level · Form 5–6');
  assert.equal(gradingLabelFor('o_level'), 'NECTA CSEE');
  assert.equal(gradingLabelFor('a_level'), 'NECTA ACSEE');
  assert.equal(gradingLabelFor('primary'), 'NECTA PSLE');
  assert.equal(gradingLabelFor('pre_primary'), 'School-based');
});

// ── Admissions validation per level ────────────────────────────────────────
check('admissions accept only the tiers of the chosen level', () => {
  const base = {
    id: 'ALT-TEST-001',
    name: 'Test Learner',
    type: 'Day' as const,
    gender: 'Male' as const,
    dateOfBirth: '2013-01-01',
    guardianName: 'Guardian Name',
    guardianPhone: '0712345678',
  };
  const primary = studentSchemaFor('primary');
  assert.equal(primary.safeParse({ ...base, class: 'Standard 7' }).success, true);
  assert.equal(primary.safeParse({ ...base, class: 'Form 1' }).success, false);
  const oLevel = studentSchemaFor('o_level');
  assert.equal(oLevel.safeParse({ ...base, class: 'Form 4' }).success, true);
  assert.equal(oLevel.safeParse({ ...base, class: 'Standard 7' }).success, false);
  const aLevel = studentSchemaFor('a_level');
  assert.equal(aLevel.safeParse({ ...base, class: 'Form 5' }).success, true);
  assert.equal(aLevel.safeParse({ ...base, class: 'Form 1' }).success, false);
  const prePrimary = studentSchemaFor('pre_primary');
  assert.equal(prePrimary.safeParse({ ...base, class: 'Baby Class' }).success, true);
  assert.equal(prePrimary.safeParse({ ...base, class: 'Form 1' }).success, false);
  // The demo's exported schema is still the O-Level one.
  assert.equal(oLevelStudentSchema.safeParse({ ...base, class: 'Form 1' }).success, true);
  assert.equal(oLevelStudentSchema.safeParse({ ...base, class: 'Standard 7' }).success, false);
});

// ── Seeded identity carries the level ──────────────────────────────────────
check('demo identity and school documents record the O-Level default', () => {
  assert.ok(DEMO_SCHEMA_VERSION >= 8, 'schema records the school level');
  const dataset = buildDemoDataset();
  const identity = dataset['schools/school-001/config/identity'];
  const school = dataset['schools/school-001'];
  assert.equal(identity.level, 'o_level');
  assert.equal(identity.academicLevel, 'O-Level');
  assert.equal(identity.type, 'secondary');
  assert.deepEqual(identity.tiers, [...O_LEVEL_CLASSES]);
  assert.equal(school.level, 'o_level');
  assert.equal(school.academicLevel, 'O-Level');
  assert.equal(resolveLevel(identity).id, 'o_level');
});

// ── Level-aware demo datasets (the Settings switcher reseeds around these) ─
function studentsOf(dataset: Record<string, any>) {
  return Object.entries(dataset)
    .filter(([path]) => path.includes('/students/'))
    .map(([, row]) => row);
}
function gradesOf(dataset: Record<string, any>) {
  return Object.entries(dataset)
    .filter(([path]) => path.includes('/grades/'))
    .map(([, row]) => row);
}

check('the O-Level demo keeps its original contract', () => {
  const dataset = buildDemoDataset();
  const students = studentsOf(dataset);
  assert.equal(students.length, 150);
  const named = students.find((student) => student.id === 'ALT-2026-005');
  assert.equal(named?.name, 'AUGUSTINO CASTRO SWAI');
  assert.equal(named?.class, 'Form 1');
  assert.equal(named?.totalFeesExpected, 450_000);
  const identity = dataset['schools/school-001/config/identity'];
  assert.equal(identity.name, 'SHULE ALTRA SECONDARY SCHOOL');
  assert.deepEqual(identity.tiers, ['Form 1', 'Form 2', 'Form 3', 'Form 4']);
});

check('a switched Primary demo reseeds coherently', () => {
  const dataset = buildDemoDataset('primary');
  const students = studentsOf(dataset);
  assert.equal(students.length, 150);
  for (const student of students) {
    assert.ok(LEVELS.primary.tiers.includes(student.class), `${student.class} is a Standard tier`);
    const born = Number(String(student.dateOfBirth).slice(0, 4));
    assert.ok(born >= 2013 && born <= 2019, `Standard learners born ${born}`);
    assert.ok(student.totalFeesExpected >= 200_000 && student.totalFeesExpected <= 250_000, 'primary fee scale');
  }
  const identity = dataset['schools/school-001/config/identity'];
  assert.equal(identity.level, 'primary');
  assert.equal(identity.type, 'primary');
  assert.equal(identity.name, 'SHULE ALTRA PRIMARY SCHOOL');
  assert.deepEqual(identity.tiers, [...LEVELS.primary.tiers]);
  const grades = gradesOf(dataset);
  assert.ok(grades.length > 0);
  for (const row of grades) {
    assert.ok(LEVELS.primary.subjects.includes(row.subject), `${row.subject} is a primary subject`);
    if (row.examType === 'Mock') assert.equal(row.class, 'Standard 7', 'only Standard 7 sits the mock');
  }
  const rebuilt = buildDemoDataset('primary');
  assert.deepEqual(
    studentsOf(rebuilt).map((student) => [student.id, student.name, student.class]),
    students.map((student) => [student.id, student.name, student.class]),
    'primary seed is deterministic'
  );
});

check('an A-Level demo rotates combinations and mocks Form 6', () => {
  const dataset = buildDemoDataset('a_level');
  const students = studentsOf(dataset);
  assert.equal(students.length, 150);
  const codes = Object.keys(A_LEVEL_COMBINATIONS);
  for (const student of students) {
    assert.ok(['Form 5', 'Form 6'].includes(student.class), `${student.class} is an A-Level tier`);
    const born = Number(String(student.dateOfBirth).slice(0, 4));
    assert.ok(born >= 2008 && born <= 2009, `Form 5–6 learners born ${born}`);
    assert.ok(student.totalFeesExpected === 650_000, 'A-Level fee scale');
    assert.ok(
      student.combination != null && codes.includes(student.combination),
      `${student.id} carries combination ${student.combination}`
    );
  }
  const grades = gradesOf(dataset);
  const midTerm = new Map<string, string[]>();
  for (const row of grades) {
    if (row.examType !== 'Mid-Term') continue;
    const list = midTerm.get(row.studentId) ?? [];
    list.push(row.subject);
    midTerm.set(row.studentId, list);
  }
  assert.equal(midTerm.size, students.length, 'every learner has Mid-Term rows');
  // Each learner's grades sit exactly in General Studies + their combination.
  for (const student of students) {
    const expected = ['General Studies', ...A_LEVEL_COMBINATIONS[student.combination as string]]
      .sort()
      .join('|');
    const actual = [...(midTerm.get(student.id) ?? [])].sort().join('|');
    assert.equal(actual, expected, `${student.id} grades sit in combination ${student.combination}`);
  }
  const distinctCombos = new Set(
    [...midTerm.values()].map((subjects) => [...subjects].sort().join('|'))
  );
  assert.ok(distinctCombos.size >= 2, 'the cohort carries more than one combination');
  for (const row of grades) {
    if (row.examType === 'Mock') assert.equal(row.class, 'Form 6', 'only Form 6 sits the mock');
  }
  const identity = dataset['schools/school-001/config/identity'];
  assert.equal(identity.level, 'a_level');
  assert.equal(identity.type, 'secondary');
  assert.equal(identity.name, 'SHULE ALTRA SECONDARY SCHOOL');
});

check('a Chekechea demo runs with school-based grades only', () => {
  const dataset = buildDemoDataset('pre_primary');
  const students = studentsOf(dataset);
  assert.equal(students.length, 150);
  for (const student of students) {
    assert.ok(['Baby Class', 'Middle Class', 'Pre-Primary'].includes(student.class), `${student.class} is a Chekechea tier`);
    const born = Number(String(student.dateOfBirth).slice(0, 4));
    assert.ok(born >= 2020 && born <= 2022, `pre-primary learners born ${born}`);
    assert.equal(student.totalFeesExpected, 150_000, 'Chekechea fee scale');
  }
  const grades = gradesOf(dataset);
  assert.ok(grades.length > 0);
  for (const row of grades) {
    assert.ok(LEVELS.pre_primary.subjects.includes(row.subject), `${row.subject} is a pre-primary activity`);
    assert.notEqual(row.examType, 'Mock', 'Chekechea sits no mock exam');
  }
  const identity = dataset['schools/school-001/config/identity'];
  assert.equal(identity.level, 'pre_primary');
  assert.equal(identity.type, 'pre_primary');
  assert.equal(identity.name, 'SHULE ALTRA PRE-PRIMARY SCHOOL');
  assert.deepEqual(identity.tiers, [...LEVELS.pre_primary.tiers]);
});

// ── Parent notifications adapt their grading caption ───────────────────────
check('report-card emails caption the grading matrix of the level', () => {
  const ctx = {
    recipient: { email: 'guardian@example.co.tz', name: 'Amina Hassan', learner: 'Learner One', className: 'Form 2' },
    school: SCHOOL,
    demo: true,
    linkBase: 'https://example.test',
  };
  const oLevelMail = renderEmail('report-card-ready', ctx, {});
  assert.match(oLevelMail.text, /NECTA CSEE/);
  const primaryMail = renderEmail('report-card-ready', ctx, { level: 'Primary' });
  assert.match(primaryMail.text, /NECTA PSLE/);
  assert.doesNotMatch(primaryMail.text, /NECTA CSEE/);
  const aLevelMail = renderEmail('report-card-ready', ctx, { level: 'a_level' });
  assert.match(aLevelMail.text, /NECTA ACSEE/);
  const prePrimaryMail = renderEmail('report-card-ready', ctx, { level: 'Chekechea' });
  assert.match(prePrimaryMail.text, /School-based/);
});

console.log(failures === 0 ? '\nSCHOOL LEVEL ADAPTATION PASSED' : `\n${failures} LEVEL CHECK(S) FAILED`);
process.exit(failures === 0 ? 0 : 1);
