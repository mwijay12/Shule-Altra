'use client';

/**
 * @fileOverview Draggable priority fee follow-up list.
 * Single-level containment (flat divide-y list inside one 12px bordered panel),
 * tabular right-aligned TZS balances visible on all viewports, zero emojis.
 */

import * as React from 'react';
import { GripVertical, PhoneCall } from 'lucide-react';
import Link from 'next/link';
import { Reorder } from 'motion/react';
import { cn } from '@/lib/utils';
import { formatTZS } from '@/lib/finance-engine';
import { EmptyState } from '@/components/ui/empty-state';
import { useReducedMotion } from '@/hooks/use-reduced-motion';

export interface PriorityItem {
  id: string;
  name: string;
  className: string;
  balance: number;
  guardianPhone?: string;
}

export type FollowUpItem = PriorityItem;

interface PriorityBoardProps {
  items: PriorityItem[];
  onExport?: (item: PriorityItem) => void;
  onCall?: (item: PriorityItem) => void;
}

export function PriorityBoard({ items, onExport, onCall }: PriorityBoardProps) {
  const reducedMotion = useReducedMotion();
  const [order, setOrder] = React.useState<string[]>(() => items.map((item) => item.id));

  React.useEffect(() => {
    setOrder((prev) => {
      const existing = new Set(items.map((item) => item.id));
      const kept = prev.filter((id) => existing.has(id));
      const added = items.map((item) => item.id).filter((id) => !kept.includes(id));
      return [...kept, ...added];
    });
  }, [items]);

  const orderedItems = React.useMemo(() => {
    const map = new Map(items.map((item) => [item.id, item]));
    return order.map((id) => map.get(id)).filter((item): item is PriorityItem => Boolean(item));
  }, [items, order]);

  return (
    <div className="flex h-full min-w-0 flex-col rounded-xl border border-border bg-card">
      <div className="flex items-center justify-between gap-3 border-b border-border px-4 py-3.5 sm:px-5">
        <div className="min-w-0">
          <h3 className="text-sm font-semibold text-foreground">
            Fee follow-up queue
          </h3>
          <p className="mt-0.5 text-xs text-muted-foreground">
            Highest outstanding student balances. Drag to reprioritize.
          </p>
        </div>
        <Link
          href="/dashboard/finance"
          className="inline-flex min-h-9 shrink-0 items-center rounded-lg border border-border bg-card px-2.5 text-xs font-medium text-foreground transition-colors hover:bg-muted focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
        >
          View all
        </Link>
      </div>

      {orderedItems.length === 0 ? (
        <EmptyState
          title="No outstanding balances"
          description="Every enrolled student account is currently settled."
        />
      ) : (
        <Reorder.Group
          axis="y"
          values={order}
          onReorder={setOrder}
          as="div"
          className="divide-y divide-border"
        >
          {orderedItems.slice(0, 5).map((item, index) => (
            <Reorder.Item
              key={item.id}
              value={item.id}
              as="div"
              layout={reducedMotion ? undefined : 'position'}
              whileDrag={
                reducedMotion
                  ? undefined
                  : {
                      backgroundColor: 'hsl(var(--muted))',
                      zIndex: 20,
                    }
              }
              className={cn(
                'flex cursor-grab items-center gap-3 px-4 py-3 transition-colors hover:bg-muted/40 active:cursor-grabbing sm:px-5'
              )}
            >
              <GripVertical
                className="h-4 w-4 shrink-0 text-muted-foreground"
                aria-hidden="true"
              />
              <span className="grid h-6 w-6 shrink-0 place-items-center rounded-md bg-muted text-xs font-semibold tabular-nums text-muted-foreground">
                {index + 1}
              </span>
              <div className="min-w-0 flex-1">
                <p
                  className="truncate text-sm font-medium text-foreground"
                  title={item.name}
                >
                  {item.name}
                </p>
                <p className="text-xs text-muted-foreground">
                  {item.className} · {item.id}
                </p>
              </div>
              <div className="shrink-0 text-right">
                <p className="text-xs font-semibold tabular-nums text-foreground sm:text-sm">
                  {formatTZS(item.balance)}
                </p>
                <p className="text-[11px] text-muted-foreground">Due</p>
              </div>
              <button
                type="button"
                onClick={(event) => {
                  event.stopPropagation();
                  (onExport ?? onCall)?.(item);
                }}
                aria-label={onExport ? `Download fee statement for ${item.name}` : `Follow up with ${item.name}`}
                className="grid h-10 w-10 shrink-0 place-items-center rounded-lg border border-border bg-card text-foreground transition-colors hover:border-primary/40 hover:bg-primary hover:text-primary-foreground focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
              >
                <PhoneCall className="h-3.5 w-3.5" />
              </button>
            </Reorder.Item>
          ))}
        </Reorder.Group>
      )}
    </div>
  );
}
