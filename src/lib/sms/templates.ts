/**
 * @fileOverview The school's outbound SMS copy, Kiswahili first.
 *
 * Guardians in Tanzania read SMS; they do not read email. Every template
 * below is written in Kiswahili and kept short on purpose — one GSM-7
 * segment (160 characters) wherever the facts allow, because a school on a
 * phone-bundle budget pays per segment and a parent on a small screen reads
 * one line at a time. The school signs each message with its short name so a
 * guardian knows which of their children's schools is writing.
 *
 * Values (names, balances, control numbers) come from the register through
 * `templateDataFor` in the mail room — one source of truth for both channels.
 */

import { templateDataFor } from '@/lib/email/audience'
import type { Recipient } from '@/lib/email/types'
import type { RenderedSms, SmsRecipient, SmsTemplateId } from './types'

export const SMS_TEMPLATE_IDS: SmsTemplateId[] = [
  'absence-alert',
  'fee-reminder',
  'payment-received',
  'report-card-ready',
]

/** Short brand the guardians already know from the school gate. */
export const SCHOOL_TAG = 'Shule Altra'

/** GSM-7: one segment is 160 characters, a concatenated run uses 153 each. */
const SEGMENT = 160
const SEGMENT_CONCAT = 153

export function segmentsOf(text: string): number {
  if (text.length <= SEGMENT) return 1
  return Math.ceil(text.length / SEGMENT_CONCAT)
}

/** `156000` → `TZS 156,000`. Local so SMS never imports the finance engine. */
export function formatTzs(amount: number): string {
  return `TZS ${Math.round(amount).toLocaleString('en-GB')}`
}

function str(value: unknown, fallback = ''): string {
  if (typeof value === 'string' && value.trim()) return value.trim()
  if (typeof value === 'number' && Number.isFinite(value)) return String(value)
  return fallback
}

function num(value: unknown): number {
  const parsed = typeof value === 'number' ? value : Number.parseInt(str(value), 10)
  return Number.isFinite(parsed) ? parsed : 0
}

/**
 * Renders one guardian's message. Every text names the learner (or the
 * amount) so a guardian with three children at the school knows which
 * conversation this is without opening anything.
 */
export function renderSms(
  template: SmsTemplateId,
  recipient: SmsRecipient,
  index: number
): RenderedSms {
  const data = templateDataFor(template, recipient as unknown as Recipient, index)
  const learner = recipient.learner || str(data['learner'], 'Mwanafunzi')
  const text = compose(template, learner, recipient, data)
  return { to: recipient, text, segments: segmentsOf(text) }
}

function compose(
  template: SmsTemplateId,
  learner: string,
  recipient: SmsRecipient,
  data: Record<string, unknown>
): string {
  switch (template) {
    case 'absence-alert': {
      const className = str(data['className'], recipient.className || 'shuleni')
      const date = str(data['date'], 'leo')
      return `${SCHOOL_TAG}: ${learner} (${className}) hayupo shuleni leo, ${date}. Tafadhali wasiliana na ofisi.`
    }
    case 'fee-reminder': {
      const balance = formatTzs(num(data['balance']))
      const control = str(data['controlNumber'], '')
      const tail = control ? ` Namba ya kudhibiti: ${control}.` : ''
      return `${SCHOOL_TAG}: Ada ya ${learner}: ${balance} haijalipwa.${tail}`
    }
    case 'payment-received': {
      const amount = formatTzs(num(data['amount']))
      const balance = formatTzs(num(data['balance']))
      return `${SCHOOL_TAG}: Malipo ${amount} yamepokelewa kwa ${learner}. Salio jipya ${balance}. Asante.`
    }
    case 'report-card-ready': {
      const className = str(data['className'], recipient.className || '')
      const division = str(data['division'], '')
      const where = className ? ` (${className})` : ''
      const grade = division ? ` Daraja: ${division}.` : ''
      return `${SCHOOL_TAG}: Ripoti ya ${learner}${where} tayari kuchukuliwa ofisini.${grade}`
    }
    default:
      return `${SCHOOL_TAG}: ${learner}`
  }
}
