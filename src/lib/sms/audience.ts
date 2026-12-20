/**
 * @fileOverview Who an SMS goes to, resolved on the server, never on the
 * client — the same rule the mail room keeps.
 *
 * The browser may ask for "the absence alert"; it may not hand the server a
 * list of numbers. Everything below is derived from the school's own
 * register with the same audience functions the email channel uses, so one
 * policy decides who hears about what, and a tampered request cannot widen
 * the audience. Guardians without a usable mobile number are dropped here,
 * not halfway through a send.
 */

import { EMAIL_POLICY } from '@/lib/email/audience'
import type { AudienceId } from '@/lib/email/types'
import { buildDemoDataset } from '@/lib/demo/seed-data'
import { normalisePhone } from './provider'
import type { SmsRecipient, SmsTemplateId } from './types'

type Collection = Record<string, any>

function buckets(): Record<string, Collection[]> {
  const dataset = buildDemoDataset() as Record<string, Collection>
  const out: Record<string, Collection[]> = {}
  for (const [path, data] of Object.entries(dataset)) {
    const parts = path.split('/')
    if (parts.length !== 4) continue
    const name = parts[2]
    ;(out[name] ??= []).push({ id: parts[3], ...data })
  }
  return out
}

/** A guardian with a number the networks can actually route to. */
function guardianSms(learner: Collection): SmsRecipient | null {
  const phone = normalisePhone(learner.guardianPhone)
  if (!phone) return null
  return {
    phone,
    name: String(learner.guardianName ?? 'Parent / Guardian').replace(/\s+/g, ' '),
    learner: String(learner.name ?? 'Learner'),
    className: String(learner.class ?? ''),
  }
}

const withPhone = (list: Array<SmsRecipient | null>): SmsRecipient[] =>
  list.filter((entry): entry is SmsRecipient => entry !== null)

/**
 * The SMS channel only serves guardians: absence alerts, fees, receipts and
 * report cards. Staff briefings stay on email — teachers read their inbox,
 * and every segment on the pilot's SIM bundle is money.
 */
export function buildSmsAudience(id: AudienceId): SmsRecipient[] {
  const data = buckets()
  const learners = data.students ?? []

  switch (id) {
    case 'fee-defaulters':
      return withPhone(
        learners
          .filter((learner) => Number(learner.balance ?? 0) > 0)
          .sort((a, b) => Number(b.balance ?? 0) - Number(a.balance ?? 0))
          .map(guardianSms)
      )

    case 'absent-today':
      return withPhone(
        learners.filter((learner) => learner.attendanceStatus === 'Absent').map(guardianSms)
      )

    case 'term-results':
      return withPhone(
        learners
          .filter((learner) => (data.grades ?? []).some((grade) => grade.studentId === learner.id))
          .map(guardianSms)
      )

    default:
      return []
  }
}

/** One policy table for both channels: who may send what, and why. */
export function smsPolicy(template: SmsTemplateId) {
  return EMAIL_POLICY[template]
}
