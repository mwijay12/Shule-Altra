import { z } from 'zod';
import { DEFAULT_LEVEL, LEVELS, type SchoolLevel } from '@/lib/academics/level';

export const studentSchema = z.object({
  id: z.string().min(3, 'ID required'),
  name: z.string()
    .min(2, 'Name must be at least 2 characters')
    .max(100, 'Name too long')
    .transform(val => val.toUpperCase().trim()),
  class: z.string().min(1, 'Select a class'),
  type: z.enum(['Boarder', 'Day']),
  gender: z.enum(['Male', 'Female']),
  dateOfBirth: z.string().min(1, 'Date of birth required'),
  guardianName: z.string().min(2, 'Guardian name required'),
  guardianPhone: z.string()
    .min(10, 'Phone must be at least 10 digits')
    .regex(/^(\+255|0)\d{9}$/, 'Must be a valid Tanzanian phone number (e.g., 0712345678 or +255712345678)'),
  guardianEmail: z.string().trim().max(254).refine(value => !value || z.string().email().safeParse(value).success, 'Enter a valid email address or leave it blank').optional(),
  enrollmentDate: z.string().optional(),
  /** A-Level only: principal combination code (PCM, HGE, …) for Form 5–6. */
  combination: z.string().trim().max(8).optional(),
});

export type StudentFormData = z.infer<typeof studentSchema>;

/**
 * Admission validation for a school's level: the class must be one of that
 * level's tiers (Standard 1–7 for primary, Form 1–4 for O-Level, …).
 */
export function studentSchemaFor(level: SchoolLevel = DEFAULT_LEVEL) {
  const tiers = LEVELS[level].tiers;
  return studentSchema.extend({
    class: z.enum(tiers as unknown as [string, ...string[]], {
      errorMap: () => ({ message: `Select one of: ${tiers.join(', ')}` }),
    }),
  });
}

/** Demo admissions are O-level only; live schools keep their configured tiers. */
export const oLevelStudentSchema = studentSchemaFor('o_level');

const ALL_LEVEL_TIERS = [...new Set(
  (['pre_primary', 'primary', 'o_level', 'a_level'] as const).flatMap((level) => LEVELS[level].tiers)
)];

/**
 * Demo enrollment resolver: accepts any tier of any registered level. The
 * register's tier selector still offers only the school's active level, so a
 * switched demo (Primary, A-Level, …) enrolls cleanly while the pure
 * O-Level schema above keeps its strict contract for tests and live use.
 */
export const demoStudentSchema = studentSchema.extend({
  class: z.enum(ALL_LEVEL_TIERS as unknown as [string, ...string[]], {
    errorMap: () => ({ message: `Select one of: ${ALL_LEVEL_TIERS.join(', ')}` }),
  }),
});
