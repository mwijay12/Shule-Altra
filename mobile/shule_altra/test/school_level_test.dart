/// School level profiles: tiers, labels, grading captions, fee scales and
/// document resolution — the mobile mirror of the website's level module
/// (`src/lib/academics/level.ts`). Keep the two in sync.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:shule_altra_mobile/data/school_level.dart';

void main() {
  test('O-Level keeps the demo contract', () {
    expect(kDefaultSchoolLevel, SchoolLevel.oLevel);
    expect(SchoolLevel.oLevel.tiers, ['Form 1', 'Form 2', 'Form 3', 'Form 4']);
    expect(SchoolLevel.oLevel.fullLabel, 'O-Level · Form 1–4');
    expect(SchoolLevel.oLevel.gradingLabel, 'NECTA CSEE');
    expect(SchoolLevel.oLevel.exam, 'CSEE');
    expect(SchoolLevel.oLevel.assessmentWeights, [30, 70]);
    expect(SchoolLevel.oLevel.subjectsForClass('Form 1'), hasLength(8));
    expect(SchoolLevel.oLevel.subjectsForClass('Form 3'), contains('History'));
    expect(SchoolLevel.oLevel.subjectsForClass('Form 4'), hasLength(10));
    expect(SchoolLevel.oLevel.annualFeeFor('Form 1'), 450000);
    expect(SchoolLevel.oLevel.annualFeeFor('Form 4'), 600000);
  });

  test('every level carries tiers, subjects and a grading caption', () {
    for (final level in SchoolLevel.values) {
      expect(level.tiers, isNotEmpty, reason: level.name);
      expect(level.subjects, isNotEmpty, reason: level.name);
      expect(level.label, isNotEmpty, reason: level.name);
      expect(level.sublabel, isNotEmpty, reason: level.name);
      expect(level.gradingLabel, isNotEmpty, reason: level.name);
      expect(level.tiers.toSet().length, level.tiers.length, reason: level.name);
    }
    expect(SchoolLevel.primary.tiers, hasLength(7));
    expect(SchoolLevel.primary.exam, 'PSLE');
    expect(SchoolLevel.primary.gradingLabel, 'NECTA PSLE');
    expect(SchoolLevel.primary.assessmentWeights, isNull,
        reason: 'PSLE publishes no CA/exam split');
    expect(SchoolLevel.aLevel.tiers, ['Form 5', 'Form 6']);
    expect(SchoolLevel.aLevel.exam, 'ACSEE');
    expect(SchoolLevel.aLevel.gradingLabel, 'NECTA ACSEE');
    expect(SchoolLevel.aLevel.subjects, contains('General Studies'));
    expect(SchoolLevel.aLevel.assessmentWeights, [30, 70]);
    expect(SchoolLevel.prePrimary.exam, 'NONE');
    expect(SchoolLevel.prePrimary.gradingLabel, 'School-based');
    expect(SchoolLevel.prePrimary.assessmentWeights, isNull);
    expect(SchoolLevel.prePrimary.annualFeeFor('Baby Class'), 150000);
    expect(SchoolLevel.primary.annualFeeFor('Standard 7'), 250000);
    expect(SchoolLevel.aLevel.annualFeeFor('Form 5'), 650000);
  });

  test('resolveSchoolLevel reads labels, aliases, documents and classes', () {
    expect(resolveSchoolLevel('o_level'), SchoolLevel.oLevel);
    expect(resolveSchoolLevel('O-Level'), SchoolLevel.oLevel);
    expect(resolveSchoolLevel('Advance'), SchoolLevel.aLevel);
    expect(resolveSchoolLevel('A-Level'), SchoolLevel.aLevel);
    expect(resolveSchoolLevel('Primary'), SchoolLevel.primary);
    expect(resolveSchoolLevel('Standard 7'), SchoolLevel.primary);
    expect(resolveSchoolLevel('Chekechea'), SchoolLevel.prePrimary);
    expect(resolveSchoolLevel('Elimu ya Awali'), SchoolLevel.prePrimary);
    expect(resolveSchoolLevel({'academicLevel': 'Primary'}), SchoolLevel.primary);
    expect(resolveSchoolLevel({'level': 'a_level'}), SchoolLevel.aLevel);
    expect(resolveSchoolLevel({'type': 'primary'}), SchoolLevel.primary);
    expect(resolveSchoolLevel({'type': 'pre_primary'}), SchoolLevel.prePrimary);
    expect(resolveSchoolLevel({'type': 'secondary'}), SchoolLevel.oLevel);
    expect(resolveSchoolLevel(null), SchoolLevel.oLevel);
    expect(resolveSchoolLevel('not a level'), SchoolLevel.oLevel);
    expect(resolveSchoolLevel('Form 2'), SchoolLevel.oLevel);
    expect(resolveSchoolLevel('Form 6'), SchoolLevel.aLevel);
  });
}
