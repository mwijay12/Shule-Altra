'use client';

/**
 * @fileOverview The school's own collection accounts, edited in one place.
 *
 * Written to `config/identity.paymentChannels` and read back by the fee
 * statement on web and by the identity stream on mobile — so what an
 * administrator types here is what a parent reads on paper.
 *
 * Deliberately not a free-text box: `normalisePaymentChannels` drops any row
 * without an account holder, and a parent who pays into an account number with
 * nobody's name attached has no way to check where the money went.
 */

import * as React from 'react';
import { Building2, Plus, Smartphone, Trash2 } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import { cn } from '@/lib/utils';
import { PAYMENT_CHANNEL_KINDS, PAYMENT_CHANNEL_LABELS, type PaymentChannel, type PaymentChannelKind } from '@/lib/payments/channels';

// Longer, parent-facing names than the shared short labels.
const KIND_LABEL: Record<PaymentChannelKind, string> = {
  LIPA_NAMBA: 'Lipa Namba (M-Pesa)',
  CRDB: 'CRDB Bank',
  NMB: 'NMB Bank',
  NBC: 'NBC Bank',
  TIGO_PESA: 'Mixx by Yas (Tigo Pesa)',
  AIRTEL_MONEY: 'Airtel Money',
  CLICKPESA: 'ClickPesa merchant',
  OTHER: 'Other',
};

const KIND_HINT: Record<PaymentChannelKind, { number: string; holder: string }> = {
  LIPA_NAMBA: { number: 'e.g. 5512345', holder: 'Name registered with M-Pesa' },
  CRDB: { number: 'e.g. 0150 1234 5678', holder: 'Account holder as the bank spells it' },
  NMB: { number: 'e.g. 2210 9876 5432', holder: 'Account holder as the bank spells it' },
  NBC: { number: 'e.g. 0123 4567 8901', holder: 'Account holder as the bank spells it' },
  TIGO_PESA: { number: 'e.g. 0754 123 456', holder: 'Name registered with the wallet' },
  AIRTEL_MONEY: { number: 'e.g. 0787 123 456', holder: 'Name registered with the wallet' },
  CLICKPESA: { number: 'Collection account, if issued', holder: 'Business name' },
  OTHER: { number: 'Account, Lipa Namba or wallet number', holder: 'Who holds this account' },
};

function blank(kind: PaymentChannelKind = 'LIPA_NAMBA'): PaymentChannel {
  return { kind, label: KIND_LABEL[kind], number: '', accountName: '', merchantId: '' };
}

export function PaymentChannelsEditor({
  value,
  onChange,
}: {
  value: PaymentChannel[];
  onChange: (next: PaymentChannel[]) => void;
}) {
  const rows = value.length ? value : [];

  const patch = (index: number, next: Partial<PaymentChannel>) => {
    onChange(rows.map((row, i) => (i === index ? { ...row, ...next } : row)));
  };

  return (
    <div className="space-y-4">
      {rows.length === 0 ? (
        <div className="rounded-2xl border border-dashed border-border/70 bg-muted/10 p-6 text-center">
          <p className="text-[13px] font-bold text-muted-foreground">
            No collection accounts yet. Without them a fee statement tells a parent to quote a control number but never says where to send the money.
          </p>
        </div>
      ) : (
        <div className="space-y-3">
          {rows.map((row, index) => {
            const isMerchant = row.kind === 'CLICKPESA';
            const hint = KIND_HINT[row.kind];
            return (
              <div
                key={`${row.kind}-${index}`}
                className="rounded-2xl border border-border/60 bg-muted/10 p-4 sm:p-5"
              >
                <div className="flex items-start justify-between gap-3">
                  <div className="flex items-center gap-2 text-primary">
                    {isMerchant ? <Building2 className="h-4 w-4" /> : <Smartphone className="h-4 w-4" />}
                    <span className="text-[11px] font-semibold uppercase tracking-wide">Channel {index + 1}</span>
                  </div>
                  <Button
                    type="button"
                    variant="ghost"
                    size="sm"
                    aria-label={`Remove channel ${index + 1}`}
                    onClick={() => onChange(rows.filter((_, i) => i !== index))}
                    className="h-8 rounded-full px-3 text-muted-foreground hover:text-destructive"
                  >
                    <Trash2 className="h-3.5 w-3.5" />
                  </Button>
                </div>

                <div className="mt-4 grid gap-4 md:grid-cols-2">
                  <div className="space-y-1.5">
                    <Label className="text-[12px] font-semibold text-muted-foreground ml-1">Channel</Label>
                    <Select
                      value={row.kind}
                      onValueChange={(next) =>
                        patch(index, {
                          kind: next as PaymentChannelKind,
                          // Keep a custom label the administrator typed; only
                          // replace one we generated ourselves.
                          label: Object.values(KIND_LABEL).includes(row.label) ? KIND_LABEL[next as PaymentChannelKind] : row.label,
                        })
                      }
                    >
                      <SelectTrigger className="h-11 rounded-xl bg-background/60 border-border/60 font-semibold text-xs">
                        <SelectValue />
                      </SelectTrigger>
                      <SelectContent className="rounded-xl">
                        {PAYMENT_CHANNEL_KINDS.map((kind) => (
                          <SelectItem key={kind} value={kind}>{KIND_LABEL[kind]}</SelectItem>
                        ))}
                      </SelectContent>
                    </Select>
                  </div>

                  <div className="space-y-1.5">
                    <Label className="text-[12px] font-semibold text-muted-foreground ml-1">Shown to parents as</Label>
                    <Input
                      value={row.label}
                      onChange={(e) => patch(index, { label: e.target.value })}
                      placeholder={KIND_LABEL[row.kind]}
                      className="h-11 rounded-xl bg-background/60 border-border/60 font-semibold"
                    />
                  </div>

                  {isMerchant ? (
                    <div className="space-y-1.5">
                      <Label className="text-[12px] font-semibold text-muted-foreground ml-1">ClickPesa merchant id</Label>
                      <Input
                        value={row.merchantId}
                        onChange={(e) => patch(index, { merchantId: e.target.value })}
                        placeholder="Merchant id from ClickPesa"
                        className="h-11 rounded-xl bg-background/60 border-border/60 font-mono text-xs"
                      />
                    </div>
                  ) : (
                    <div className="space-y-1.5">
                      <Label className="text-[12px] font-semibold text-muted-foreground ml-1">Number parents pay into</Label>
                      <Input
                        value={row.number}
                        onChange={(e) => patch(index, { number: e.target.value })}
                        placeholder={hint.number}
                        className="h-11 rounded-xl bg-background/60 border-border/60 font-mono text-xs"
                      />
                    </div>
                  )}

                  <div className="space-y-1.5">
                    <Label className="text-[12px] font-semibold text-muted-foreground ml-1">Account holder</Label>
                    <Input
                      value={row.accountName}
                      onChange={(e) => patch(index, { accountName: e.target.value })}
                      placeholder={hint.holder}
                      className={cn(
                        'h-11 rounded-xl bg-background/60 border-border/60 font-semibold',
                        !row.accountName && !row.merchantId && 'ring-1 ring-amber-400/60'
                      )}
                    />
                  </div>
                </div>

                {!row.accountName && !row.merchantId && (
                  <p className="mt-2 text-[11px] font-semibold text-amber-600">
                    A channel without an account holder is not printed — a parent cannot check the name before paying.
                  </p>
                )}
              </div>
            );
          })}
        </div>
      )}

      <Button
        type="button"
        variant="outline"
        onClick={() => onChange([...rows, blank()])}
        className="w-full h-11 rounded-xl border-dashed font-semibold text-[12px]"
      >
        <Plus className="mr-2 h-4 w-4" /> Add a collection account
      </Button>
    </div>
  );
}
