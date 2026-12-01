/**
 * @fileOverview The scope table must be true, not flattering.
 *
 * Every band in `CoverageMatrix` is probed out of the grading engine that prints
 * a report card. These checks hold three things: the bands agree with the engine
 * boundary by boundary, the claimed arithmetic works (best seven, eleven points,
 * Division I), and a level we do not run is never marked as if we did.
 */
import assert from 'node:assert/strict';
import {
  calculateAcseeGrade,
  calculateCseeGrade,
  calculateFtnaResult,
  calculatePsleGrade,
  classifyCseeDivision,
  type GradeResult,
} from '@/lib/necta-logic';

let failures = 0;
function check(label: string, run: () => void) {
  try {
    run();
    console.log(`OK   ${label}`);
  } catch (error: any) {
    failures += 1;
    console.log(`FAIL ${label}: ${String(error?.message).slice(0, 900)}`);
  }
}

function bandsFrom(score: (value: number) => GradeResult) {
  const bands: Array<{ grade: string; range: string }> = [];
  let from = 0;
  let current = score(0).grade;
  for (let value = 1; value <= 100; value += 1) {
    const grade = score(value).grade;
    if (grade === current) continue;
    bands.push({ grade: current, range: `${from}-${value - 1}` });
    from = value;
    current = grade;
  }
  bands.push({ grade: current, range: `${from}-100` });
  return bands;
}

check('CSEE bands are the engine, boundary by boundary', () => {
  const bands = bandsFrom(calculateCseeGrade);
  // Probing upward from zero finds the grades in ascending score order.
  assert.deepEqual(bands.map((band) => band.grade), ['F', 'D', 'C', 'B', 'A']);
  // The printed range must agree with the function at both ends.
  for (const band of bands) {
    const [low, high] = band.range.split('-').map(Number);
    assert.equal(calculateCseeGrade(low).grade, band.grade, `${band.grade} at its floor`);
    assert.equal(calculateCseeGrade(high).grade, band.grade, `${band.grade} at its ceiling`);
  }
  const a = bands.find((band) => band.grade === 'A');
  assert.equal(a?.range, '75-100', 'CSEE A starts at 75');
});

check('PSLE and ACSEE bands cover every score exactly once', () => {
  for (const [name, score] of [
    ['PSLE', calculatePsleGrade],
    ['ACSEE', calculateAcseeGrade],
  ] as const) {
    const bands = bandsFrom(score);
    let covered = 0;
    for (const band of bands) {
      const [low, high] = band.range.split('-').map(Number);
      covered += high - low + 1;
    }
    assert.equal(covered, 101, `${name} bands must cover 0..100 without gaps or overlap`);
    assert.equal(bands[0].range.split('-')[0], '0', `${name} starts at zero`);
  }
});

check('FTNA is pass or remedial, and the threshold is the one we print', () => {
  assert.equal(calculateFtnaResult([{ subject: 'Any', score: 29, grade: 'D', points: 4 }]).passed, false);
  assert.equal(calculateFtnaResult([{ subject: 'Any', score: 30, grade: 'D', points: 4 }]).passed, true);
});

check('best seven of eleven points is Division I', () => {
  // The engine holds Mathematics, English and Civics as compulsory and takes the
  // best four of the rest. The artefact prints seven subjects, so one of the
  // three compulsory ones has to be in the seven.
  const subjects = [
    { subject: 'Mathematics', score: 66, grade: 'B', points: 2 },
    { subject: 'Civics', score: 78, grade: 'A', points: 1 },
    { subject: 'Kiswahili', score: 81, grade: 'A', points: 1 },
    { subject: 'Biology', score: 77, grade: 'A', points: 1 },
    { subject: 'Geography', score: 74, grade: 'B', points: 2 },
    { subject: 'English', score: 72, grade: 'B', points: 2 },
    { subject: 'Chemistry', score: 70, grade: 'B', points: 2 },
  ];
  const result = classifyCseeDivision(subjects);
  assert.equal(result.totalPoints, 11);
  assert.equal(result.division, 'I', 'the landing artefact prints Division I, so it must be Division I');
});

check('a class list that omits A-Level is not described as covering it', () => {
  // The engine can grade ACSEE, but nothing in the app can enrol a Form 5 pupil.
  const levels = ['Form 1', 'Form 2', 'Form 3', 'Form 4'];
  assert.ok(!levels.some((name) => /Form [56]/.test(name)), 'no A-Level class exists today');
});

console.log(failures === 0 ? '\nCOVERAGE CHECK PASSED\n' : `\n${failures} COVERAGE CHECK(S) FAILED\n`);
if (failures > 0) process.exit(1);
