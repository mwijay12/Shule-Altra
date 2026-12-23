/**
 * @fileOverview Proves the SMS channel fails loudly, cheaply and honestly.
 *
 * The suite cannot reach a real phone or Beem's API from CI (and should not),
 * but the expensive failure modes are all local: an unreachable gateway must
 * return a result instead of throwing, must stop after the first refused
 * connection instead of trying forty more, and must count every message it
 * never sent. With nothing configured the very same call is a dry run, and
 * the demo register must never reach a live provider by accident.
 *
 * Run with: npm run demo:sms
 */

import { buildSmsAudience } from '@/lib/sms/audience'
import {
  beemPayload,
  dailyUsage,
  demoDeliveryBlocked,
  deliver,
  gatewayPayload,
  normalisePhone,
  providerId,
  providerStatus,
  readBeemConfig,
  readGatewayConfig,
  testNumbers,
} from '@/lib/sms/provider'
import { renderSms, segmentsOf, SMS_TEMPLATE_IDS } from '@/lib/sms/templates'
import type { RenderedSms } from '@/lib/sms/types'

let failures = 0
const check = (ok: boolean, label: string, detail = '') => {
  if (!ok) failures += 1
  console.log(`${ok ? 'OK  ' : 'FAIL'} ${label}${detail ? ` · ${detail}` : ''}`)
}

const saved = { ...process.env }
const clearSmsEnv = () => {
  for (const key of Object.keys(process.env)) {
    if (
      key.startsWith('SMS_') ||
      key.startsWith('BEEM_') ||
      key === 'NEXT_PUBLIC_DEMO_MODE'
    ) {
      delete process.env[key]
    }
  }
}

const sample: RenderedSms = {
  to: { phone: '+255754123456', name: 'Neema Mushi', learner: 'Neema Mushi', className: 'Form 2 A' },
  text: 'Shule Altra: Neema Mushi (Form 2 A) hayupo shuleni leo, 20/12/2026. Tafadhali wasiliana na ofisi.',
  segments: 1,
}

async function main() {
  /* --- 1. phone numbers ------------------------------------------------- */
  check(normalisePhone('0754 123 456') === '+255754123456', 'spaced local number normalises')
  check(normalisePhone('+255 712 345 678') === '+255712345678', 'spaced international number normalises')
  check(normalisePhone('255754123456') === '+255754123456', 'bare country-code number normalises')
  check(normalisePhone('754123456') === '+255754123456', 'bare nine-digit number normalises')
  check(normalisePhone('0612345678') === '+255612345678', '06x mobile normalises')
  check(normalisePhone('022 215 0044') === null, 'landline is refused')
  check(normalisePhone('12345') === null, 'too-short junk is refused')
  check(normalisePhone(null) === null, 'non-strings are refused')
  check(normalisePhone('075412345678901') === null, 'over-long junk is refused')

  /* --- 2. provider selection -------------------------------------------- */
  clearSmsEnv()
  check(providerId() === 'dry-run', 'nothing configured is a dry run')
  check(providerStatus().provider === 'dry-run', 'status agrees with the picker')
  check(
    providerStatus().note.includes('SMS_GATEWAY_URL'),
    'the dry-run note names the env var that turns it on'
  )

  process.env.SMS_GATEWAY_URL = 'http://192.168.1.10:8080/'
  check(providerId() === 'android-gateway', 'a gateway URL selects the phone gateway')
  check(
    readGatewayConfig()?.url === 'http://192.168.1.10:8080',
    'the trailing slash is stripped before /messages is appended'
  )
  check(providerStatus().note.includes('192.168.1.10:8080'), 'status names the gateway')

  process.env.BEEM_API_KEY = 'ak'
  process.env.BEEM_SECRET_KEY = 'sk'
  check(providerId() === 'android-gateway', 'the phone gateway beats Beem when both are set')
  delete process.env.SMS_GATEWAY_URL
  check(providerId() === 'beem', 'Beem is selected when only its keys are set')
  check(readBeemConfig()?.source === 'SHULE', 'a missing Sender ID falls back to SHULE')
  process.env.BEEM_SOURCE_ADDR = 'SHULEALT'
  check(readBeemConfig()?.source === 'SHULEALT', 'the configured Sender ID is used')
  delete process.env.BEEM_SECRET_KEY
  check(providerId() === 'dry-run', 'half a Beem block is still a dry run')

  /* --- 3. segments and copy --------------------------------------------- */
  check(segmentsOf('x'.repeat(160)) === 1, '160 characters is one segment')
  check(segmentsOf('x'.repeat(161)) === 2, '161 characters is two segments')
  check(segmentsOf('x'.repeat(306)) === 2, '306 characters is two segments')
  check(segmentsOf('x'.repeat(307)) === 3, '307 characters is three segments')

  const absent = renderSms(
    'absence-alert',
    { phone: '+255754123456', name: 'Neema Mushi', learner: 'Neema Mushi', className: 'Form 2 A' },
    0
  )
  check(absent.text.includes('Neema Mushi'), 'the absence alert names the learner')
  check(absent.text.includes('Shule Altra'), 'the message is signed by the school')
  check(absent.segments === segmentsOf(absent.text), 'the segment count matches the text')
  check(absent.text.length <= 160, 'a typical absence alert fits one segment', `${absent.text.length} chars`)

  const fee = renderSms(
    'fee-reminder',
    { phone: '+255754123456', name: 'Juma Ally', learner: 'Juma Ally', className: 'Form 1 B' },
    0
  )
  check(/TZS [\d,]+/.test(fee.text), 'the fee reminder carries an amount', fee.text)
  check(fee.text.includes('CP-'), 'the fee reminder carries a control number')

  for (const id of SMS_TEMPLATE_IDS) {
    const one = renderSms(id, absent.to, 3)
    check(one.text.length > 0 && one.text.startsWith('Shule Altra:'), `template ${id} renders signed copy`)
  }

  /* --- 4. payloads ------------------------------------------------------- */
  const gw = gatewayPayload(sample)
  check(gw.message === sample.text, 'gateway payload carries the text')
  check(gw.phoneNumbers[0] === '+255754123456', 'gateway payload keeps E.164')

  const beem = beemPayload(sample, 'SHULEALT')
  check(beem.source_addr === 'SHULEALT', 'beem payload carries the Sender ID')
  check(beem.recipients[0].destination === '255754123456', 'beem destination drops the plus')
  check(beem.encoding === 0, 'beem payload asks for plain GSM-7')

  /* --- 5. dry run delivers nothing -------------------------------------- */
  clearSmsEnv()
  const dry = await deliver([sample, sample, sample])
  check(dry.provider === 'dry-run', 'deliver without config is a dry run')
  check(dry.accepted === 0, 'a dry run accepts nothing', `accepted=${dry.accepted}`)
  check(dry.failed === 0, 'a dry run does not report failures')
  check(dry.ids.length === 3, 'a dry run still shows what would have gone')
  check(!dry.error, 'a dry run has no error to show')

  /* --- 6. the demo register never reaches a live provider ---------------- */
  clearSmsEnv()
  process.env.SMS_GATEWAY_URL = 'http://192.168.1.10:8080'
  check(demoDeliveryBlocked() === true, 'demo numbers are blocked by default')
  const refused = await deliver([sample])
  check(refused.accepted === 0, 'the demo guard refuses before any network call')
  check(refused.error?.includes('demo register') === true, 'the refusal explains itself')

  process.env.SMS_ALLOW_DEMO_DELIVERY = 'true'
  check(demoDeliveryBlocked() === false, 'SMS_ALLOW_DEMO_DELIVERY opens the gate')
  process.env.NEXT_PUBLIC_DEMO_MODE = 'false'
  delete process.env.SMS_ALLOW_DEMO_DELIVERY
  check(demoDeliveryBlocked() === false, 'a live school (demo mode off) is never blocked')

  /* --- 7. an unreachable gateway fails loudly and once -------------------- */
  process.env.SMS_GATEWAY_URL = 'http://127.0.0.1:1'
  process.env.SMS_GATEWAY_USER = 'alt'
  process.env.SMS_GATEWAY_PASS = 'secret'
  check(providerStatus().note.includes('basic auth'), 'status reports the auth mode')

  const batch = Array.from({ length: 6 }, (_, index) => ({
    ...sample,
    text: `${sample.text} #${index}`,
  }))
  const started = Date.now()
  const dead = await deliver(batch)
  const elapsed = Date.now() - started

  check(dead.provider === 'android-gateway', 'result is tagged android-gateway')
  check(dead.accepted === 0, 'nothing was accepted by a dead port', `accepted=${dead.accepted}`)
  check(dead.failed === batch.length, 'every message is accounted for', `failed=${dead.failed}`)
  check(dead.error?.includes('127.0.0.1:1') === true, 'the error names the gateway', dead.error ?? '')
  check(elapsed < 20_000, 'the run stops instead of timing out per message', `${elapsed}ms`)

  /* --- 8. test mode redirects the envelope ------------------------------- */
  clearSmsEnv()
  process.env.SMS_TEST_MODE = 'true'
  process.env.SMS_TEST_NUMBERS = '0754 123 456, +255 712 345 678, garbage'
  const test = testNumbers()
  check(test.enabled === true, 'test mode switches on with numbers present')
  check(
    test.list.length === 2 && test.list[0] === '+255754123456',
    'test numbers are normalised and junk is dropped',
    JSON.stringify(test.list)
  )
  process.env.SMS_TEST_MODE = 'false'
  check(testNumbers().enabled === false, 'test mode switches off with the flag')

  /* --- 9. audiences come from the register, phones intact ---------------- */
  clearSmsEnv()
  const absentAudience = buildSmsAudience('absent-today')
  const feeAudience = buildSmsAudience('fee-defaulters')
  check(absentAudience.length > 0, 'absent-today has guardians today', `n=${absentAudience.length}`)
  check(feeAudience.length > 0, 'fee-defaulters has guardians today', `n=${feeAudience.length}`)
  check(
    absentAudience.every((entry) => /^\+255[67]\d{8}$/.test(entry.phone)),
    'every audience phone is E.164 mobile'
  )
  check(buildSmsAudience('all-teachers').length === 0, 'staff audiences stay off the SMS channel')

  /* --- 10. the budget is intact ------------------------------------------ */
  const usage = dailyUsage()
  check(/^\d{4}-\d{2}-\d{2}$/.test(usage.day), 'the budget day is a calendar date', usage.day)
  check(usage.remaining === Math.max(usage.limit - usage.used, 0), 'remaining is consistent')
  check(usage.used === 0, 'no dry run spent the budget', `used=${usage.used}`)

  if (failures > 0) {
    console.error(`\n${failures} SMS check(s) failed.`)
    process.exit(1)
  }
  console.log('\nSMS suite passed.')
}

main()
  .catch((cause) => {
    console.error('SMS suite crashed:', cause)
    process.exit(1)
  })
  .finally(() => {
    for (const key of Object.keys(process.env)) {
      if (key.startsWith('SMS_') || key.startsWith('BEEM_') || key === 'NEXT_PUBLIC_DEMO_MODE') {
        delete process.env[key]
      }
    }
    Object.assign(process.env, saved)
  })
