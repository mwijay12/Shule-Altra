/**
 * @fileOverview How this school actually takes money.
 *
 * Every school has its own collection accounts, and a fee statement that does
 * not print them sends a parent to the bank without the one number they need.
 * The home is `schools/{schoolId}/config/identity`, under `paymentChannels`:
 * that path is already readable by any signed-in staff member and writable only
 * by an administrator (`firestore.rules`, `match /config/identity`), and both
 * surfaces already subscribe to the document — web through `useDoc(identityRef)`,
 * mobile through `watchIdentity()`. So the channels reach both fee statements
 * without a rule change and without a second fetch.
 *
 *   paymentChannels: [
 *     { kind: 'LIPA_NAMBA', label: 'M-Pesa Lipa Namba', number: '5512345', accountName: 'SHULE ALTRA' },
 *     { kind: 'CRDB',       label: 'CRDB Bank',         number: '0150 1234 5678', accountName: 'SHULE ALTRA' },
 *     { kind: 'NMB',        label: 'NMB Bank',          number: '2210 9876 5432', accountName: 'SHULE ALTRA' },
 *     { kind: 'CLICKPESA',  label: 'ClickPesa',         merchantId: '…', accountName: 'SHULE ALTRA' },
 *   ]
 *
 * Anything that does not survive `normalisePaymentChannels` is dropped rather
 * than printed: a wrong account number on a school's letterhead is worse than a
 * missing one, because a parent will pay into it.
 *
 * `mobile/shule_altra/lib/data/demo_school_store.dart` parses the same document
 * into the same rules. The two cannot share code across the language boundary,
 * so each is tested against the same fixtures — see
 * `scripts/demo-smoke/payment-channels.ts` and
 * `mobile/shule_altra/test/payment_channels_test.dart`.
 */

export const PAYMENT_CHANNEL_KINDS = [
  'LIPA_NAMBA',
  'CRDB',
  'NMB',
  'NBC',
  'TIGO_PESA',
  'AIRTEL_MONEY',
  'CLICKPESA',
  'OTHER',
] as const;

export type PaymentChannelKind = (typeof PAYMENT_CHANNEL_KINDS)[number];

export interface PaymentChannel {
  kind: PaymentChannelKind;
  /** What the parent should call it, e.g. "M-Pesa Lipa Namba". */
  label: string;
  /** The number a parent dials or quotes. Empty for a merchant-only channel. */
  number: string;
  /** Account holder, spelled as the bank or telco spells it. */
  accountName: string;
  /** ClickPesa merchant id, when that is the channel. */
  merchantId: string;
}

export const PAYMENT_CHANNEL_LABELS: Record<PaymentChannelKind, string> = {
  LIPA_NAMBA: 'Lipa Namba',
  CRDB: 'CRDB Bank',
  NMB: 'NMB Bank',
  NBC: 'NBC Bank',
  TIGO_PESA: 'Mixx by Yas',
  AIRTEL_MONEY: 'Airtel Money',
  CLICKPESA: 'ClickPesa',
  OTHER: 'Other',
};

/** Longest account/reference either surface will print. */
export const MAX_PAYMENT_NUMBER = 40;

/** Longest account holder name; a real one is far shorter. */
export const MAX_PAYMENT_HOLDER = 80;

function str(value: unknown): string {
  return typeof value === 'string' ? value.trim() : '';
}

function isKind(value: string): value is PaymentChannelKind {
  return (PAYMENT_CHANNEL_KINDS as readonly string[]).includes(value);
}

/**
 * Reads `identity.paymentChannels` into printable channels, in the order the
 * school entered them. Accepts full {@link PaymentChannel} objects and the
 * shorter `{ kind, number, accountName }` row an administrator might paste in.
 */
export function normalisePaymentChannels(raw: unknown): PaymentChannel[] {
  if (!Array.isArray(raw)) return [];
  const seen = new Set<string>();
  const out: PaymentChannel[] = [];

  for (const entry of raw) {
    if (!entry || typeof entry !== 'object') continue;
    const row = entry as Record<string, unknown>;

    const declared = str(row.kind).toUpperCase();
    const kind: PaymentChannelKind = isKind(declared)
      ? declared
      : (PAYMENT_CHANNEL_KINDS.find((k) => k === str(row.label).toUpperCase().replace(/[\s-]+/g, '_')) ?? 'OTHER');

    const number = str(row.number) || str(row.accountNumber) || str(row.lipaNamba);
    const merchantId = str(row.merchantId);
    const accountName = str(row.accountName) || str(row.holder) || str(row.name);
    const label = str(row.label) || PAYMENT_CHANNEL_LABELS[kind];

    if (number.length > MAX_PAYMENT_NUMBER) continue;
    if (accountName.length > MAX_PAYMENT_HOLDER) continue;
    // A channel with neither a number nor a merchant id cannot be paid into.
    if (!number && !merchantId) continue;
    // Say who holds the account, or a parent cannot check the name before paying.
    if (!accountName) continue;

    const key = `${kind}|${number}|${merchantId}|${accountName}`;
    if (seen.has(key)) continue;
    seen.add(key);

    out.push({ kind, label, number, accountName, merchantId });
  }

  return out;
}

/** One line a PDF prints, e.g. "M-Pesa Lipa Namba · 5512345 · SHULE ALTRA". */
export function describePaymentChannel(channel: PaymentChannel): string {
  const parts = [channel.label];
  if (channel.number) parts.push(channel.number);
  if (channel.merchantId && !channel.number) parts.push(`merchant ${channel.merchantId}`);
  if (channel.accountName) parts.push(channel.accountName);
  return parts.join(' · ');
}

/**
 * The channels a fee statement should print, or null when the school has
 * configured none — callers keep their old wording rather than inventing an
 * account number.
 */
export function paymentChannelsFromIdentity(identity: unknown): PaymentChannel[] | null {
  if (!identity || typeof identity !== 'object') return null;
  const channels = normalisePaymentChannels((identity as Record<string, unknown>).paymentChannels);
  return channels.length ? channels : null;
}
