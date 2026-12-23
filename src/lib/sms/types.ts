/**
 * @fileOverview The shape of an outbound school SMS.
 *
 * Kept provider-agnostic, exactly like the mail room: a school in Mwanza may
 * run a phone on a desk, Beem's API, or nothing at all, and none of the
 * templates below should care which. The guardian-facing subset of the mail
 * templates is reused so one policy decides who may notify families about
 * what — through whichever channel is configured.
 */

import type { EmailTemplateId } from '@/lib/email/types'

/** The guardian-facing templates that fit inside an SMS. */
export type SmsTemplateId = Extract<
  EmailTemplateId,
  'absence-alert' | 'fee-reminder' | 'payment-received' | 'report-card-ready'
>

/** Who physically carries the message. Chosen by environment, never by a flag. */
export type SmsProviderId = 'dry-run' | 'android-gateway' | 'beem'

export type SmsRecipient = {
  /** E.164, normalised on the server — the browser never supplies numbers */
  phone: string
  name: string
  /** the learner this guardian belongs to, when the message is about one child */
  learner?: string
  className?: string
}

export type RenderedSms = {
  to: SmsRecipient
  text: string
  /** how many billable segments this text occupies on a Tanzanian network */
  segments: number
}

/** What `deliver()` reports back before the route dresses it up. */
export type SmsSendOutcome = {
  provider: SmsProviderId
  /** messages the provider took responsibility for (a dry run takes none) */
  accepted: number
  failed: number
  /** ids returned by the provider, or local preview ids in a dry run */
  ids: string[]
  /** first error worth showing a human, if the provider refused anything */
  error?: string
}

export type SmsLimits = {
  /** largest audience one click may address */
  maxPerSend: number
  dailyLimit: number
  dailyRemaining: number
}

export type SmsProviderStatus = {
  provider: SmsProviderId
  /** a short human sentence the UI shows verbatim */
  note: string
  /** where the message physically leaves from, when that is knowable */
  endpoint?: string
  limits: SmsLimits
}
