/**
 * Payment channels: the school's own collection accounts.
 *
 * These fixtures are the contract. `mobile/shule_altra/test/payment_channels_test.dart`
 * asserts the same rows against `SchoolIdentity.fromDocument`, so a change to
 * one parser that is not made to the other fails on the side that was forgotten.
 */
import './dom'
import assert from 'node:assert/strict'
import {
  MAX_PAYMENT_HOLDER,
  MAX_PAYMENT_NUMBER,
  PAYMENT_CHANNEL_KINDS,
  describePaymentChannel,
  normalisePaymentChannels,
  paymentChannelsFromIdentity,
} from '@/lib/payments/channels'

// ── fixtures shared with the Dart test ───────────────────────────────────────
export const FIXTURE_IDENTITY = {
  name: 'SHULE ALTRA SECONDARY SCHOOL',
  paymentChannels: [
    { kind: 'LIPA_NAMBA', label: 'M-Pesa Lipa Namba', number: '5512345', accountName: 'SHULE ALTRA' },
    { kind: 'CRDB', number: '0150 1234 5678', accountName: 'SHULE ALTRA' },
    { kind: 'NMB', label: 'NMB Bank', accountName: 'SHULE ALTRA' }, // no number: dropped
    { kind: 'CLICKPESA', label: 'ClickPesa', merchantId: 'M-77120', accountName: 'SHULE ALTRA' },
    { kind: 'OTHER', label: 'School office', number: '0754 000 111', accountName: '' }, // no holder: dropped
    { kind: 'LIPA_NAMBA', label: 'Duplicate', number: '5512345', accountName: 'SHULE ALTRA' }, // dup: dropped
    { kind: 'bogus', label: 'M-Pesa', number: '0754 999 888', accountName: 'SHULE ALTRA' }, // kind falls back
    null,
    'not an object',
    { kind: 'CRDB', number: 'x'.repeat(MAX_PAYMENT_NUMBER + 1), accountName: 'SHULE ALTRA' }, // too long: dropped
    { kind: 'NBC', number: '0123 4567 8901', accountName: 'y'.repeat(MAX_PAYMENT_HOLDER + 1) }, // holder too long: dropped
  ],
}

export const EXPECTED = [
  { kind: 'LIPA_NAMBA', label: 'M-Pesa Lipa Namba', number: '5512345', accountName: 'SHULE ALTRA', merchantId: '' },
  { kind: 'CRDB', label: 'CRDB Bank', number: '0150 1234 5678', accountName: 'SHULE ALTRA', merchantId: '' },
  { kind: 'CLICKPESA', label: 'ClickPesa', number: '', accountName: 'SHULE ALTRA', merchantId: 'M-77120' },
  { kind: 'OTHER', label: 'M-Pesa', number: '0754 999 888', accountName: 'SHULE ALTRA', merchantId: '' },
]

async function main() {
  // 1. The fixture survives with exactly the four payable, complete rows.
  const channels = normalisePaymentChannels(FIXTURE_IDENTITY.paymentChannels)
  assert.deepEqual(channels, EXPECTED, 'normalised channels must match the shared fixture')

  // 2. Anything unusable is dropped, never printed.
  assert.equal(channels.length, 4)
  for (const channel of channels) {
    assert.ok(channel.number || channel.merchantId, 'every printed channel is payable')
    assert.ok(channel.accountName.length > 0, 'every printed channel names its holder')
    assert.ok((PAYMENT_CHANNEL_KINDS as readonly string[]).includes(channel.kind), 'every kind is known')
    assert.ok(channel.number.length <= MAX_PAYMENT_NUMBER)
  }

  // 3. A document with no channels yields null, so the statement keeps its old wording.
  assert.equal(paymentChannelsFromIdentity({ name: 'x' }), null)
  assert.equal(paymentChannelsFromIdentity(null), null)
  assert.equal(paymentChannelsFromIdentity({ paymentChannels: [] }), null)
  assert.equal(paymentChannelsFromIdentity({ paymentChannels: 'nope' }), null)
  assert.equal(paymentChannelsFromIdentity(FIXTURE_IDENTITY)?.length, 4)

  // 4. Order is the school's, not ours: an administrator's first account prints first.
  assert.equal(channels[0].kind, 'LIPA_NAMBA', 'Lipa Namba listed first stays first')

  // 5. A merchant-only channel prints its merchant id, since there is no number.
  const clickpesa = describePaymentChannel(channels[2])
  assert.match(clickpesa, /merchant M-77120/)
  assert.equal(describePaymentChannel(channels[0]), 'M-Pesa Lipa Namba · 5512345 · SHULE ALTRA')

  // 6. A bare `{ kind, number }` row pasted by hand still works when a holder is given.
  const loose = normalisePaymentChannels([
    { kind: 'nmb', number: ' 2210 9876 5432 ', holder: 'SHULE ALTRA' },
    { label: 'Lipa Namba', number: '5512345', name: 'SHULE ALTRA' },
  ])
  assert.equal(loose.length, 2)
  assert.equal(loose[0].kind, 'NMB')
  assert.equal(loose[0].number, '2210 9876 5432', 'numbers are trimmed, not rewritten')
  assert.equal(loose[1].kind, 'LIPA_NAMBA', 'a label with no kind is still recognised')

  console.log('PAYMENT CHANNELS PASSED (4 payable of 11 rows, shared fixture)')
}

main().catch((error) => {
  console.error(error)
  process.exitCode = 1
})
