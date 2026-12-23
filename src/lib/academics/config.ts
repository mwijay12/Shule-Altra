/**
 * The school's academic scope. Keep the registry, enrollment form, assessment
 * filters and timetable on these same options, never mix primary and O-level
 * classes in the default school.
 *
 * The demo school's scope is the O-Level profile from `./level`; every export
 * below derives from it so a level change in one place stays consistent. Live
 * schools resolve their own profile through `resolveLevel` (identity docs
 * carry `academicLevel` / `level`, falling back to the school `type`).
 */

import {
  DEFAULT_LEVEL,
  LEVELS,
  LEVEL_OPTIONS,
  academicLevelLabel,
  levelProfile,
  resolveLevel,
  tiersFor,
  type LevelProfile,
  type SchoolLevel,
} from './level';

export const O_LEVEL_CLASSES = LEVELS.o_level.tiers;

export type OLevelClass = (typeof O_LEVEL_CLASSES)[number];

export const DEFAULT_CLASS: OLevelClass = 'Form 1';
export const DEFAULT_SCHOOL_TYPE = LEVELS.o_level.type;
export const ACADEMIC_LEVEL = LEVELS.o_level.label;
export const ACADEMIC_LEVEL_LABEL = `${ACADEMIC_LEVEL} · ${LEVELS.o_level.sublabel}`;

export function isOLevelClass(value: unknown): value is OLevelClass {
  return O_LEVEL_CLASSES.some((className) => className === value);
}

/**
 * Default to O-level. Live Firebase schools may keep their configured tiers;
 * the demo deliberately ignores an old mixed-level cache and offers Form 1–4.
 */
export function classOptions(
  configured?: readonly string[],
  { oLevelOnly = false }: { oLevelOnly?: boolean } = {}
): readonly string[] {
  const options = oLevelOnly
    ? (configured ?? []).filter((value) => O_LEVEL_CLASSES.some((className) => className === value))
    : (configured ?? []);
  return options.length > 0 ? options : O_LEVEL_CLASSES;
}

/** Class options for an explicit school level (admissions, registers, timetables). */
export function classOptionsFor(level: SchoolLevel, configured?: readonly string[]): readonly string[] {
  const tiers = tiersFor(level);
  const options = (configured ?? []).filter((value) => tiers.some((className) => className === value));
  return options.length > 0 ? options : tiers;
}

export {
  DEFAULT_LEVEL,
  LEVEL_OPTIONS,
  LEVELS,
  academicLevelLabel,
  levelProfile,
  resolveLevel,
  tiersFor,
};
export type { LevelProfile, SchoolLevel };
