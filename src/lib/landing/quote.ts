/**
 * @fileOverview What a school year costs, derived rather than posted.
 *
 * There is no rate card in this repository and this file does not invent one.
 * The only fee figure the product stands behind is the one the demo school
 * prints on a learner's receipt, so the quote derives every line from that
 * ledger and says which line is a published price and which is an example.
 *
 * The arithmetic is therefore one sentence: the ledger charges a fixed term fee
 * per class, three terms make a year, and the platform fee is charged per
 * learner on the roll. Change the ledger and the quote changes with it.
 *
 * Primary and A-Level are quotable even though neither can be enrolled today
 * (see `coverage.ts`): a school can ask what the year would cost, and the plan
 * hands over only the levels the class list actually holds.
 */
import { O_LEVEL_CLASSES } from '@/lib/academics/config'

/** Terms in a Tanzanian school year, per the demo ledger's per-term charges. */
export const TERMS_PER_YEAR = 3

/**
 * The platform fee, per learner per year.
 *
 * This is the one number in this file that is a decision rather than a
 * derivation: the ledger says what the school collects, not what the software
 * costs. It is deliberately an even 5,000 and the page labels it as an example
 * until the studio sets the real rate.
 */
export const PLATFORM_FEE_PER_LEARNER = 5_000

export type PlanId = 'awali' | 'msingi' | 'sekondari' | 'chuo'

export type LevelId = 'nursery' | 'primary' | 'olevel' | 'alevel' | 'college'

export interface Plan {
  id: PlanId
  /** The plan's name, in Kiswahili, because that is what a head teacher says. */
  name: string
  /** What the plan is for, in one line. */
  role: string
  /** The classes a school on this plan buys. */
  includes: string[]
  /** The level this plan is named for. */
  level: LevelId
}

/**
 * One plan per level, in the order a learner climbs them. The names are the
 * levels' own names: Awali is the first class, Msingi is primary, Sekondari is
 * secondary, Chuo is college. Nothing is held back between them, so the plan a
 * school lands on changes what it is buying, never what the product does.
 */
export const PLANS: Plan[] = [
  {
    id: 'awali',
    name: 'Awali',
    role: 'Nursery and pre-primary',
    includes: ['Baby class to pre-primary', 'Register, fees, attendance'],
    level: 'nursery',
  },
  {
    id: 'msingi',
    name: 'Msingi',
    role: 'Primary school',
    includes: ['Standard 1–7', 'PSLE bands'],
    level: 'primary',
  },
  {
    id: 'sekondari',
    name: 'Sekondari',
    role: 'Secondary school',
    includes: ['Form 1–4', 'NECTA matrices, divisions, boarding, transport'],
    level: 'olevel',
  },
  {
    id: 'chuo',
    name: 'Chuo',
    role: 'College and tertiary',
    includes: ['Certificate to diploma', 'Register, fees, transcripts'],
    level: 'college',
  },
]

/** The levels the wizard offers, in the order a school grows through them. */
export const LEVELS: Array<{ id: LevelId; label: string; classes: string; quotable: boolean }> = [
  {
    id: 'nursery',
    label: 'Nursery',
    classes: 'Baby class to pre-primary',
    quotable: true,
  },
  { id: 'primary', label: 'Primary', classes: 'Standard 1–7', quotable: true },
  { id: 'olevel', label: 'O-Level', classes: O_LEVEL_CLASSES.join(', '), quotable: true },
  { id: 'alevel', label: 'A-Level', classes: 'Form 5–6', quotable: true },
  { id: 'college', label: 'College', classes: 'Certificate to diploma', quotable: false },
]

/**
 * The ledger's per-term fee, by level.
 *
 * O-Level is the published figure: the demo school charges TZS 450,000 a term
 * for Forms 1–2 and 600,000 for Forms 3–4, and that is what a receipt in the
 * demo prints. The other levels have no ledger entry, so the same price is
 * carried across as an example and the page says so on the line.
 */
export const LEDGER_TERM_FEE: Record<LevelId, { amount: number; published: boolean }> = {
  nursery: { amount: 450_000, published: false },
  primary: { amount: 450_000, published: false },
  olevel: { amount: 450_000, published: true },
  alevel: { amount: 600_000, published: false },
  college: { amount: 600_000, published: false },
}

export interface QuoteInput {
  level: LevelId
  /** Learners on the roll for a school, children in the household for Chuo. */
  learners: number
  campuses: number
}

export interface QuoteLine {
  key: 'platform'
  label: string
  detail: string
  amount: number
  /** False when the line is an example rate rather than a figure the ledger holds. */
  published: boolean
}

/** The school's own money, shown for context and never added to our price. */
export interface FeeLine {
  label: string
  detail: string
  amount: number
  published: boolean
}

export interface Quote {
  input: QuoteInput
  plan: Plan
  /** What the school pays us for a year, recalculated from the roll. */
  lines: QuoteLine[]
  total: number
  perTerm: number
  /** The school's own ledger, at the same roll, printed beside the price. */
  fees: FeeLine[]
  /** A stable, human-readable reference, derived from the inputs. */
  number: string
  /** True only for the level the class list actually holds today. */
  enrollable: boolean
}

const clamp = (value: number, low: number, high: number) =>
  Math.min(high, Math.max(low, Math.round(Number.isFinite(value) ? value : low)))

/**
 * The plan the chosen level sits on. A-Level shares Sekondari: it is the same
 * school, one exam further on; a college is its own plan.
 */
export function planFor(level: LevelId): Plan {
  const id: PlanId =
    level === 'nursery' ? 'awali' : level === 'primary' ? 'msingi' : level === 'college' ? 'chuo' : 'sekondari'
  return PLANS.find((plan) => plan.id === id) ?? PLANS[2]
}

/** A three-part reference: plan, roll, campuses. Same inputs, same quote. */
export function quoteNumber(plan: PlanId, learners: number, campuses: number) {
  const code = plan.slice(0, 3).toUpperCase()
  return `SA-${code}-${learners}-${campuses}`
}

export function buildQuote(input: QuoteInput): Quote {
  const learners = clamp(input.learners, 1, 5_000)
  const campuses = clamp(input.campuses, 1, 9)
  const plan = planFor(input.level)
  const ledger = LEDGER_TERM_FEE[input.level]

  const tuitionYear = ledger.amount * TERMS_PER_YEAR
  const platform = PLATFORM_FEE_PER_LEARNER * learners
  const collected = tuitionYear * learners * campuses

  return {
    input: { level: input.level, learners, campuses },
    plan,
    lines: [
      {
        key: 'platform',
        label: 'Shule Altra, per learner',
        detail: `TZS ${PLATFORM_FEE_PER_LEARNER.toLocaleString('en-US')} a year × ${learners.toLocaleString('en-US')} learners`,
        amount: platform,
        published: false,
      },
    ],
    total: platform,
    perTerm: Math.round(platform / TERMS_PER_YEAR),
    fees: [
      {
        label: 'School fees, per learner',
        detail: `TZS ${ledger.amount.toLocaleString('en-US')} a term × ${TERMS_PER_YEAR} terms`,
        amount: tuitionYear,
        published: ledger.published,
      },
      {
        label: 'The whole roll, a year',
        detail: `per learner × ${learners.toLocaleString('en-US')} learners${campuses > 1 ? ` × ${campuses} campuses` : ''}`,
        amount: collected,
        published: ledger.published,
      },
    ],
    number: quoteNumber(plan.id, learners, campuses),
    enrollable: input.level === 'olevel',
  }
}

/** `TZS 1,365,000`, grouped the way the rest of the product prints money. */
export function formatQuoteTZS(amount: number) {
  return `TZS ${Math.round(amount).toLocaleString('en-US')}`
}

/**
 * The objections a bursar raises before a price is agreed, answered in the
 * order they are raised. Kept here so the page and its smoke read one list.
 */
export const QUOTE_FAQ: Array<{ q: string; a: string }> = [
  {
    q: 'Why is there no price list?',
    a: 'Because a school is not one size. The form prices the roll you actually run and prints a reference; that reference is what the studio quotes back to you in writing.',
  },
  {
    q: 'Which figures are fixed?',
    a: 'School fees are the school’s own: the ledger prints whatever the school charges. The TZS 5,000 per learner a year for Shule Altra is an example until the studio sets the rate, and the quote labels it that way.',
  },
  {
    q: 'In what currency, and how is it paid?',
    a: 'TZS only, billed by term, against a control number. No card is held, and nothing is charged in a foreign currency.',
  },
  {
    q: 'Is there a long contract?',
    a: 'No. A school can leave at the end of any term and take its data with it: the register, the ledger and every document export without asking us.',
  },
  {
    q: 'What about a second campus?',
    a: 'One licence covers every campus, priced on the total roll, so a second gate does not double the bill. The reference records how many campuses the roll spans.',
  },
]
