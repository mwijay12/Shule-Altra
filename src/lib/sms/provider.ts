/**
 * @fileOverview Delivery: phone gateway first, Beem second, a dry run always.
 *
 * The provider is chosen by environment, never by a build flag — the same
 * contract the mail room keeps:
 *
 *   SMS_GATEWAY_URL                 → capcom6 android-sms-gateway over HTTP
 *                                     (local mode on the office phone needs
 *                                     no account at all; a private server or
 *                                     their cloud works with the same API)
 *   BEEM_API_KEY + BEEM_SECRET_KEY  → Beem's API (paid, TZS per segment,
 *                                     needs a TCRA-registered Sender ID)
 *   neither                         → dry run: every message is rendered in
 *                                     full and counted, nothing leaves.
 *
 * When both blocks are set the phone gateway wins: during the pilot the
 * school's own SIM bundle is cheaper than any per-message price, and
 * switching to Beem is deleting one env block and adding another — no code
 * changes, exactly like SMTP → Resend above it.
 *
 * Two guards keep a pilot honest:
 *
 *   – a per-send ceiling (`SMS_MAX_PER_SEND`, default 25) and a per-day
 *     budget (`SMS_DAILY_LIMIT`, default 100) held in the instance, because
 *     carriers throttle SIMs that burst and Beem bills per segment;
 *   – the demo register is invented, so a live provider refuses its numbers
 *     unless the operator says otherwise, in as many words.
 *
 * The daily counter resets at midnight Dar es Salaam time.
 */

import type { RenderedSms, SmsProviderId, SmsProviderStatus, SmsSendOutcome } from './types'

type Env = Record<string, string | undefined>

const clean = (value: string | undefined) => value?.trim().replace(/^['"]|['"]$/g, '') ?? ''

const intFrom = (value: string | undefined, fallback: number) => {
  const parsed = Number.parseInt(clean(value), 10)
  return Number.isFinite(parsed) && parsed > 0 ? parsed : fallback
}

/* -------------------------------------------------------------------------- */
/*  Configuration                                                             */
/* -------------------------------------------------------------------------- */

export type GatewayConfig = {
  /** API base, no trailing slash — `/messages` is appended when sending */
  url: string
  user: string
  pass: string
  /** JWT instead of basic auth, when the gateway issues one */
  token?: string
}

/**
 * Local mode (`http://192.168.1.10:8080`) often runs open on the LAN, so
 * credentials are optional here; the request only attaches auth when at
 * least one form is present. A private server or the public cloud will
 * reject unauthenticated calls loudly, which the send path reports.
 */
export function readGatewayConfig(env: Env = process.env): GatewayConfig | null {
  const url = clean(env.SMS_GATEWAY_URL).replace(/\/+$/, '')
  if (!url) return null
  const token = clean(env.SMS_GATEWAY_TOKEN) || undefined
  const user = clean(env.SMS_GATEWAY_USER)
  const pass = clean(env.SMS_GATEWAY_PASS)
  return { url, user, pass, token }
}

export type BeemConfig = {
  apiKey: string
  secretKey: string
  /** the TCRA-registered Sender ID shown on the guardian's handset */
  source: string
}

export function readBeemConfig(env: Env = process.env): BeemConfig | null {
  const apiKey = clean(env.BEEM_API_KEY)
  const secretKey = clean(env.BEEM_SECRET_KEY)
  if (!apiKey || !secretKey) return null
  return { apiKey, secretKey, source: clean(env.BEEM_SOURCE_ADDR) || 'SHULE' }
}

/** Phone gateway beats Beem beats dry run. Pure inference, no master switch. */
export function providerId(env: Env = process.env): SmsProviderId {
  if (readGatewayConfig(env)) return 'android-gateway'
  if (readBeemConfig(env)) return 'beem'
  return 'dry-run'
}

export function maxPerSend(env: Env = process.env): number {
  return intFrom(env.SMS_MAX_PER_SEND, 25)
}

export function dailyLimit(env: Env = process.env): number {
  return intFrom(env.SMS_DAILY_LIMIT, 100)
}

/* -------------------------------------------------------------------------- */
/*  Phone numbers                                                             */
/* -------------------------------------------------------------------------- */

/**
 * Tanzanian MSISDN → E.164. Guardians write numbers every way a human can:
 * `0754 123 456`, `+255 754 123 456`, `255754123456`, sometimes the bare
 * nine digits. Networks route on `+255…`; anything else is a failed send
 * discovered too late, so normalisation happens here, on the server, before
 * any audience is built. Returns null for anything that is not a mobile
 * number — landlines and short codes cannot receive these messages.
 */
export function normalisePhone(raw: unknown): string | null {
  if (typeof raw !== 'string') return null
  const compact = raw.trim().replace(/[\s().\-]/g, '')
  if (!compact) return null
  const body = compact.startsWith('+') ? compact.slice(1) : compact
  if (!/^\d+$/.test(body)) return null

  let national = ''
  if (body.length === 12 && body.startsWith('255')) national = body.slice(3)
  else if (body.length === 10 && body.startsWith('0')) national = body.slice(1)
  else if (body.length === 9) national = body
  else return null

  // Tanzanian mobile numbers begin 06x or 07x; 02x is a fixed line.
  if (!/^[67]\d{8}$/.test(national)) return null
  return `+255${national}`
}

/* -------------------------------------------------------------------------- */
/*  Daily budget                                                              */
/* -------------------------------------------------------------------------- */

/** UTC+3, the school's own midnight, not the server's. */
const EAT_OFFSET_MS = 3 * 60 * 60 * 1000

function todayInDar(): string {
  return new Date(Date.now() + EAT_OFFSET_MS).toISOString().slice(0, 10)
}

const spent = { day: todayInDar(), count: 0 }

function readSpent() {
  if (spent.day !== todayInDar()) {
    spent.day = todayInDar()
    spent.count = 0
  }
  return spent
}

/** Exposed so the smoke suite can prove the rollover without waiting a day. */
export function dailyUsage(): { day: string; used: number; limit: number; remaining: number } {
  const state = readSpent()
  const limit = dailyLimit()
  return { day: state.day, used: state.count, limit, remaining: Math.max(limit - state.count, 0) }
}

function noteDelivery(count: number) {
  const state = readSpent()
  state.count = Math.min(state.count + count, dailyLimit())
}

/* -------------------------------------------------------------------------- */
/*  Status                                                                    */
/* -------------------------------------------------------------------------- */

export function providerStatus(env: Env = process.env): SmsProviderStatus {
  const provider = providerId(env)
  const limits = {
    maxPerSend: maxPerSend(env),
    dailyLimit: intFrom(env.SMS_DAILY_LIMIT, 100),
    dailyRemaining: 0,
  }
  const usage = dailyUsage()
  limits.dailyLimit = usage.limit
  limits.dailyRemaining = usage.remaining

  if (provider === 'android-gateway') {
    const config = readGatewayConfig(env)!
    const auth = config.token ? 'token auth' : config.user ? 'basic auth' : 'no credentials — the gateway must be open on the LAN'
    return {
      provider,
      endpoint: config.url,
      note: `Phone gateway at ${config.url} (${auth}) — ${usage.remaining} of ${usage.limit} messages left in today's budget.`,
      limits,
    }
  }

  if (provider === 'beem') {
    const config = readBeemConfig(env)!
    return {
      provider,
      endpoint: 'apisms.beem.africa',
      note: `Beem connected, sender “${config.source}” — ${usage.remaining} of ${usage.limit} messages left in today's budget.`,
      limits,
    }
  }

  return {
    provider: 'dry-run',
    note: 'Dry run — messages are composed and counted but not delivered. Add SMS_GATEWAY_URL (a phone running the gateway app) or BEEM_API_KEY/BEEM_SECRET_KEY to deliver for real.',
    limits,
  }
}

/* -------------------------------------------------------------------------- */
/*  Test mode                                                                 */
/* -------------------------------------------------------------------------- */

/**
 * Before a school is live there are no guardians to message, just you and a
 * phone. With `SMS_TEST_MODE=true` every message is redirected to
 * `SMS_TEST_NUMBERS`, so the whole pipeline can be exercised against your
 * own handset without touching a single family's number.
 */
export function testNumbers(env: Env = process.env): { enabled: boolean; list: string[] } {
  const raw = clean(env.SMS_TEST_NUMBERS) || clean(env.SMS_TEST_TO)
  const list = raw
    .split(/[,;\n]/)
    .map((entry) => normalisePhone(entry))
    .filter((entry): entry is string => entry !== null)
  const enabled = clean(env.SMS_TEST_MODE).toLowerCase() === 'true' && list.length > 0
  return { enabled, list }
}

/* -------------------------------------------------------------------------- */
/*  The demo guard                                                            */
/* -------------------------------------------------------------------------- */

/**
 * The demo register is invented: `+255 754 123 456` is a name, not a
 * handset. Pointing a live gateway at twenty of those would spend real
 * bundle money delivering nonsense and, with Beem, a real invoice.
 *
 * So live delivery refuses unless the operator says, in as many words, that
 * they mean it. The dry run and the previews are untouched.
 */
export function demoDeliveryBlocked(env: Env = process.env): boolean {
  const optedIn = clean(env.SMS_ALLOW_DEMO_DELIVERY).toLowerCase() === 'true'
  const demoMode = clean(env.NEXT_PUBLIC_DEMO_MODE) !== 'false'
  return demoMode && !optedIn
}

/* -------------------------------------------------------------------------- */
/*  Payloads (exported for the smoke suite)                                   */
/* -------------------------------------------------------------------------- */

/** capcom6 android-sms-gateway: one call per message, numbers as a list. */
export function gatewayPayload(message: RenderedSms): { message: string; phoneNumbers: string[] } {
  return { message: message.text, phoneNumbers: [message.to.phone] }
}

/** Beem v1: destination without the `+`, Sender ID in the envelope. */
export function beemPayload(
  message: RenderedSms,
  source: string
): {
  source_addr: string
  schedule_time: string
  encoding: number
  message: string
  recipients: Array<{ recipient_id: number; destination: string }>
} {
  return {
    source_addr: source,
    schedule_time: '',
    encoding: 0,
    message: message.text,
    recipients: [{ recipient_id: 1, destination: message.to.phone.replace(/^\+/, '') }],
  }
}

function firstId(body: unknown): string | undefined {
  if (!body || typeof body !== 'object') return undefined
  const record = body as Record<string, unknown>
  const direct = record['id'] ?? record['messageId'] ?? record['message_id']
  if (typeof direct === 'string' && direct) return direct
  if (typeof direct === 'number') return String(direct)
  const list = (record['messages'] ?? (record['data'] as Record<string, unknown> | undefined)?.['messages']) as
    | Array<Record<string, unknown>>
    | undefined
  if (Array.isArray(list)) {
    const first = list[0]
    const id = first?.['id'] ?? first?.['messageId'] ?? first?.['message_id']
    if (typeof id === 'string' && id) return id
    if (typeof id === 'number') return String(id)
  }
  const data = record['data'] as Record<string, unknown> | undefined
  const dataId = data?.['message_id'] ?? data?.['id']
  if (typeof dataId === 'string' && dataId) return dataId
  if (typeof dataId === 'number') return String(dataId)
  return undefined
}

/* -------------------------------------------------------------------------- */
/*  Delivery                                                                  */
/* -------------------------------------------------------------------------- */

/** A phone on a desk and an aggregator's API both dislike bursts. */
const CONCURRENCY = 3
const PACE_MS = 150
const TIMEOUT_MS = 15_000

const basicAuth = (user: string, pass: string) =>
  `Basic ${Buffer.from(`${user}:${pass}`, 'utf8').toString('base64')}`

function gatewayHeaders(config: GatewayConfig): Record<string, string> {
  const headers: Record<string, string> = { 'content-type': 'application/json' }
  if (config.token) headers['Authorization'] = `Bearer ${config.token}`
  else if (config.user && config.pass) headers['Authorization'] = basicAuth(config.user, config.pass)
  return headers
}

/** Turns an HTTP refusal into something a bursar can act on. */
function explainGateway(status: number, body: unknown, url: string): string {
  const detail =
    body && typeof body === 'object'
      ? String((body as Record<string, unknown>)['message'] ?? (body as Record<string, unknown>)['description'] ?? '').trim()
      : ''
  if (status === 401 || status === 403) {
    return `The phone gateway rejected the credentials (HTTP ${status}). Check SMS_GATEWAY_USER/SMS_GATEWAY_PASS, or SMS_GATEWAY_TOKEN if the gateway issues JWTs.`
  }
  if (status === 404) {
    return `The phone gateway at ${url} answered 404 — check SMS_GATEWAY_URL points at the API base (local mode: host and port; a private server usually ends in /3rdparty/v1).`
  }
  return `The phone gateway refused the message (HTTP ${status}${detail ? `: ${detail}` : ''}).`
}

async function deliverGateway(messages: RenderedSms[]): Promise<SmsSendOutcome> {
  const config = readGatewayConfig()!
  const endpoint = `${config.url}/messages`
  const headers = gatewayHeaders(config)

  const ids: string[] = []
  let accepted = 0
  let failed = 0
  let error: string | undefined
  let stop = false

  const send = async (message: RenderedSms) => {
    if (stop) {
      failed += 1
      return
    }
    try {
      const response = await fetch(endpoint, {
        method: 'POST',
        headers,
        body: JSON.stringify(gatewayPayload(message)),
        signal: AbortSignal.timeout(TIMEOUT_MS),
      })
      const body: unknown = await response.json().catch(() => undefined)
      if (!response.ok) {
        failed += 1
        error = error ?? explainGateway(response.status, body, config.url)
        // Bad credentials fail the same way for every guardian. Stop after
        // the first one instead of hammering the gateway twenty times.
        if (response.status === 401 || response.status === 403) stop = true
        return
      }
      accepted += 1
      ids.push(firstId(body) ?? `gw-${Date.now()}-${accepted}`)
    } catch (cause) {
      failed += 1
      const detail = cause instanceof Error ? cause.message : String(cause)
      error = error ?? `Could not reach the phone gateway at ${config.url} (${detail}). Check that the phone is on the same network and the gateway app is running.`
      // An unreachable gateway fails alike for every message; one timeout is
      // enough evidence, twenty would take half an hour.
      stop = true
    }
  }

  for (let start = 0; start < messages.length && !stop; start += CONCURRENCY) {
    const wave = messages.slice(start, start + CONCURRENCY)
    await Promise.all(wave.map(send))
    if (start + CONCURRENCY < messages.length && !stop) {
      await new Promise((resolve) => setTimeout(resolve, PACE_MS))
    }
  }

  // Everything the loop never reached counts as failed too: a stopped run
  // reports the whole attempt honestly, not just the part it tried.
  const leftover = messages.length - accepted - failed
  if (leftover > 0) failed += leftover

  noteDelivery(accepted)
  return { provider: 'android-gateway', accepted, failed, ids, error }
}

async function deliverBeem(messages: RenderedSms[]): Promise<SmsSendOutcome> {
  const config = readBeemConfig()!
  const endpoint = 'https://apisms.beem.africa/v1/send'
  const headers: Record<string, string> = {
    'content-type': 'application/json',
    Authorization: basicAuth(config.apiKey, config.secretKey),
  }

  const ids: string[] = []
  let accepted = 0
  let failed = 0
  let error: string | undefined
  let stop = false

  const send = async (message: RenderedSms) => {
    if (stop) {
      failed += 1
      return
    }
    try {
      const response = await fetch(endpoint, {
        method: 'POST',
        headers,
        body: JSON.stringify(beemPayload(message, config.source)),
        signal: AbortSignal.timeout(TIMEOUT_MS),
      })
      const body = (await response.json().catch(() => undefined)) as
        | { status?: { code?: number | string; description?: string }; data?: Record<string, unknown> }
        | undefined
      const code = body?.status?.code === undefined ? undefined : Number(body.status.code)
      const refused = !response.ok || (code !== undefined && code !== 0)
      if (refused) {
        failed += 1
        const detail = body?.status?.description?.trim() ?? ''
        error =
          error ??
          (response.status === 401 || response.status === 403
            ? `Beem rejected the API keys (HTTP ${response.status}). Check BEEM_API_KEY and BEEM_SECRET_KEY.`
            : `Beem refused the message (HTTP ${response.status}${detail ? `: ${detail}` : ''}).`)
        if (response.status === 401 || response.status === 403) stop = true
        return
      }
      accepted += 1
      ids.push(firstId(body) ?? `beem-${Date.now()}-${accepted}`)
    } catch (cause) {
      failed += 1
      const detail = cause instanceof Error ? cause.message : String(cause)
      error = error ?? `Could not reach Beem (${detail}). Check the network and try again.`
      stop = true
    }
  }

  for (let start = 0; start < messages.length && !stop; start += CONCURRENCY) {
    const wave = messages.slice(start, start + CONCURRENCY)
    await Promise.all(wave.map(send))
    if (start + CONCURRENCY < messages.length && !stop) {
      await new Promise((resolve) => setTimeout(resolve, PACE_MS))
    }
  }

  const leftover = messages.length - accepted - failed
  if (leftover > 0) failed += leftover

  noteDelivery(accepted)
  return { provider: 'beem', accepted, failed, ids, error }
}

export async function deliver(messages: RenderedSms[]): Promise<SmsSendOutcome> {
  const provider = providerId()

  if (messages.length === 0) {
    return { provider, accepted: 0, failed: 0, ids: [] }
  }

  // Live provider + invented numbers = real bundle spent on nonsense.
  if (provider !== 'dry-run' && demoDeliveryBlocked()) {
    return {
      provider,
      accepted: 0,
      failed: 0,
      ids: [],
      error: `${messages.length} numbers come from the demo register and do not exist, so nothing left the school. Point the app at your real register (NEXT_PUBLIC_DEMO_MODE=false), or set SMS_ALLOW_DEMO_DELIVERY=true if you really do want to deliver to them.`,
    }
  }

  if (provider === 'android-gateway') return deliverGateway(messages)
  if (provider === 'beem') return deliverBeem(messages)

  return {
    provider: 'dry-run',
    accepted: 0,
    failed: 0,
    ids: messages.map((_, index) => `dry-${Date.now()}-${index}`),
  }
}
