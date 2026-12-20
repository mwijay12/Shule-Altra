/**
 * @fileOverview The school's outbound SMS room.
 *
 *   GET  → what this role may send, to how many guardians, whether the
 *          channel is live (phone gateway or Beem) or a dry run, and what
 *          is left of today's budget.
 *   POST → recompute the audience from the register, then deliver.
 *
 * The role comes from the same httpOnly cookie the document gate uses, so
 * one sign-in governs everything a staff member can do. Recipients are
 * always recomputed here from the school's own data — the browser never
 * supplies a list of numbers — and `mode: "preview"` renders the exact text
 * that would leave the phone without sending it.
 *
 * Sending is refused before it starts when the audience is bigger than one
 * click allows or bigger than what is left of today's quota: a pilot SIM
 * that bursts gets throttled by the operator, and a Beem balance spends
 * just as fast either way. Every send leaves an audit line: who, what, how
 * many, through which provider, and whether the provider actually took
 * responsibility for the messages.
 */

import { NextResponse } from 'next/server'
import { randomUUID } from 'node:crypto'

import { serverRole } from '@/lib/auth/server-session'
import { ROLE_LABEL } from '@/lib/documents/registry'
import { canSendTemplate, EMAIL_POLICY } from '@/lib/email/audience'
import { TEMPLATE_TITLES } from '@/lib/email/templates'
import { buildSmsAudience, smsPolicy } from '@/lib/sms/audience'
import { deliver, providerStatus, testNumbers } from '@/lib/sms/provider'
import { renderSms, segmentsOf, SMS_TEMPLATE_IDS } from '@/lib/sms/templates'
import type { SmsTemplateId } from '@/lib/sms/types'

export const dynamic = 'force-dynamic'
export const runtime = 'nodejs'

/** Rendering ceiling; the provider's own ceiling may be lower still. */
const MAX_RECIPIENTS = 50
const COOLDOWN_MS = 4_000
const lastSend = new Map<string, number>()

function isTemplate(value: unknown): value is SmsTemplateId {
  return typeof value === 'string' && (SMS_TEMPLATE_IDS as string[]).includes(value)
}

export async function GET() {
  const role = await serverRole()
  if (!role) {
    return NextResponse.json(
      { error: 'Sign in to the school to see the SMS room.' },
      { status: 401 }
    )
  }
  const status = providerStatus()

  const templates = SMS_TEMPLATE_IDS.map((id) => {
    const policy = smsPolicy(id)
    const allowed = canSendTemplate(role, id)
    const recipients = buildSmsAudience(policy.audience)
    return {
      id,
      title: TEMPLATE_TITLES[id],
      audience: policy.audience,
      audienceSize: recipients.length,
      /** how many would actually go today, given the channel's ceiling */
      sendable: Math.min(recipients.length, status.limits.maxPerSend, status.limits.dailyRemaining),
      sample: recipients[0]?.phone ?? null,
      allowed,
      reason: policy.reason,
      roles: policy.roles.map((entry) => ROLE_LABEL[entry]),
    }
  })

  const test = testNumbers()

  return NextResponse.json({
    provider: status.provider,
    endpoint: status.endpoint ?? null,
    note: status.note,
    limits: status.limits,
    testMode: { enabled: test.enabled, recipients: test.list },
    role,
    roleLabel: ROLE_LABEL[role],
    templates,
  })
}

export async function POST(request: Request) {
  const role = await serverRole()

  if (!role) {
    return NextResponse.json(
      { error: 'Sign in to the school before messaging guardians.' },
      { status: 401 }
    )
  }

  let payload: { template?: unknown; mode?: unknown } | null = null
  try {
    payload = await request.json()
  } catch {
    return NextResponse.json({ error: 'Expected a JSON body' }, { status: 400 })
  }

  const template = payload?.template
  if (!isTemplate(template)) {
    return NextResponse.json({ error: 'Unknown template' }, { status: 400 })
  }

  const policy = EMAIL_POLICY[template]
  if (!canSendTemplate(role, template)) {
    return NextResponse.json(
      {
        error: `“${TEMPLATE_TITLES[template]}” carries ${policy.reason.toLowerCase()}, so it stays with ${policy.roles
          .map((entry) => ROLE_LABEL[entry])
          .join(', ')}.`,
      },
      { status: 403 }
    )
  }

  const mode: string = payload?.mode === 'send' ? 'send' : 'preview'
  const status = providerStatus()
  const everyone = buildSmsAudience(policy.audience)

  if (everyone.length === 0) {
    return NextResponse.json({ error: 'Nobody matches this audience today.' }, { status: 409 })
  }

  // Explain the gap before rendering: a 90-guardian alert from a 25-a-click
  // channel is a quota problem, not a template problem.
  const ceiling = Math.min(MAX_RECIPIENTS, status.limits.maxPerSend, status.limits.dailyRemaining)
  const recipients = everyone.slice(0, ceiling)

  if (mode === 'send' && everyone.length > ceiling) {
    const reason =
      status.limits.dailyRemaining < status.limits.maxPerSend
        ? `only ${status.limits.dailyRemaining} messages are left in today's ${status.limits.dailyLimit}-message budget`
        : `this channel allows ${status.limits.maxPerSend} recipients per click`
    return NextResponse.json(
      {
        error: `${everyone.length} guardians match, but ${reason}. Send the first ${recipients.length} now, raise SMS_MAX_PER_SEND, or wait for tomorrow's budget.`,
        audienceSize: everyone.length,
        sendable: recipients.length,
        limits: status.limits,
      },
      { status: 413 }
    )
  }

  const rendered = recipients.map((recipient, index) =>
    renderSms(template, recipient, index)
  )

  const test = testNumbers()

  if (mode === 'preview') {
    // The preview shows the first guardian's exact text even when today's
    // budget is already spent — the refusal only belongs to real sends.
    const sample = renderSms(template, everyone[0], 0)
    return NextResponse.json({
      mode: 'preview',
      template,
      title: TEMPLATE_TITLES[template],
      recipients: everyone.length,
      sendable: recipients.length,
      text: sample.text,
      segments: sample.segments,
      to: sample.to.phone,
      provider: status.provider,
      note: status.note,
      testMode: test.enabled ? test.list : null,
    })
  }

  // Test mode: keep the rendered school message, change only the envelope.
  const messages = test.enabled
    ? test.list.map((phone) => ({
        ...rendered[0],
        to: { ...rendered[0].to, phone },
        text: `[TEST] ${rendered[0].text}`,
        segments: segmentsOf(`[TEST] ${rendered[0].text}`),
      }))
    : rendered

  // A human pressed "send": keep two sends of the same template apart.
  const key = `${status.provider}:${role}:${template}`
  const last = lastSend.get(key) ?? 0
  if (Date.now() - last < COOLDOWN_MS) {
    return NextResponse.json(
      { error: 'That message was just sent. Give it a few seconds before sending again.' },
      { status: 429 }
    )
  }
  lastSend.set(key, Date.now())

  const auditId = randomUUID()
  const checkedAt = new Date().toISOString()
  const result = await deliver(messages)

  // Nothing left the building and the provider said why: that is a refusal,
  // not a partial success, so the buttons stay honest.
  if (result.accepted === 0 && result.error) {
    console.warn(
      '[sms:refused]',
      JSON.stringify({ auditId, role, template, provider: result.provider, error: result.error })
    )
    return NextResponse.json(
      {
        error: result.error,
        auditId,
        provider: result.provider,
        attempted: messages.length,
        accepted: 0,
        failed: result.failed,
        limits: providerStatus().limits,
      },
      { status: 502 }
    )
  }
  const after = providerStatus()

  // The audit line is the record: who sent what, to how many, through which
  // provider, and whether the provider took responsibility for it.
  console.info(
    '[sms]',
    JSON.stringify({
      auditId,
      at: checkedAt,
      role,
      template,
      audience: policy.audience,
      attempted: messages.length,
      testMode: test.enabled,
      provider: result.provider,
      accepted: result.accepted,
      failed: result.failed,
      error: result.error,
      ids: result.ids.slice(0, 3),
    })
  )

  return NextResponse.json({
    mode: 'send',
    auditId,
    checkedAt,
    template,
    title: TEMPLATE_TITLES[template],
    audience: policy.audience,
    audienceSize: everyone.length,
    attempted: messages.length,
    accepted: result.accepted,
    failed: result.failed,
    provider: result.provider,
    note: after.note,
    limits: after.limits,
    testMode: test.enabled ? test.list : null,
    sentTo: test.enabled ? test.list : undefined,
    error: result.error,
    text: messages[0]?.text,
    segments: segmentsOf(messages[0]?.text ?? ''),
  })
}
