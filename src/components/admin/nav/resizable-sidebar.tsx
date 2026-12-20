'use client';

/**
 * @fileOverview Resizable, foldable navigation panel.
 *
 * Adapted from Hairline UI's Sidebar (MIT, https://hairlineui.com/ui/sidebar)
 * to this product's tokens, routes and role scoping:
 *
 *  - Folding runs the panel to a 64px rail on one critically damped spring.
 *    Icons never move; labels fade as the edge passes, section names become
 *    short rules and counts land on the icon's corner as pills.
 *  - The edge is a draggable separator: drag to set the width, keep going to
 *    fold, and the projected throw decides where it lands. It is focusable and
 *    arrow keys resize it.
 *  - In the rail, pointing at a row grows a grey fill out into the label, so
 *    there are no tooltips to wait for.
 *  - The current page's fill glides from row to row.
 *  - Below 768px of the frame it is a drawer with a scrim, Escape and focus
 *    return; ⌘B / Ctrl+B toggles it everywhere, except inside a field.
 *  - Reduced motion keeps every state and drops the travel.
 */

import * as React from 'react';
import { useT } from '@/lib/i18n/locale-context';
import Link from 'next/link';
import { AnimatePresence, motion } from 'motion/react';
import { ChevronDown, PanelLeftClose, PanelLeftOpen } from 'lucide-react';
import { cn } from '@/lib/utils';
import { useReducedMotion } from '@/hooks/use-reduced-motion';
import { EASE_OUT_QUART } from '@/lib/motion/tokens';
import {
  DRAWER_BELOW,
  RAIL_WIDTH,
  clampWidth,
  decodeFrame,
  edgeKey,
  encodeFrame,
  isDrawer,
  isToggleShortcut,
  moveRow,
  resolveRelease,
  resolveWidth,
  rubberBand,
  FRAME_COOKIE,
  type SidebarFrame,
} from './fold';

export type NavRow = {
  id: string;
  label: string;
  hint?: string;
  icon?: React.ReactNode;
  href?: string;
  badge?: number;
  dot?: boolean;
  children?: NavRow[];
};

export type NavSection = { id: string; label: string; items: NavRow[] };

type ResizableSidebarProps = {
  sections: NavSection[];
  footer?: NavRow[];
  /** Current page, as a route. */
  value: string;
  /** Fold state and width, saved as one cookie so two journeys share a frame. */
  frame: SidebarFrame;
  onFrameChange: (frame: SidebarFrame) => void;
  /** Folds to a drawer below this width of the shell's frame. */
  drawerBelow?: number;
  header: React.ReactNode;
  /** Rendered above the footer, hidden in the rail. */
  notice?: React.ReactNode;
  footerSlot?: React.ReactNode;
  /** Rendered above the scrolling rows, e.g. search and workspace. */
  topSlot?: React.ReactNode;
  /** Optional: a surface without a frame picker simply does not pass this. */
  scopeOptions?: { id: string; label: string }[];
  onScopeChange?: (id: string) => void;
  onNavigate?: () => void;
  /** Sheet state for the drawer; the shell owns it so the topbar can open it. */
  drawerOpen: boolean;
  onDrawerOpenChange: (open: boolean) => void;
  children: React.ReactNode;
  className?: string;
};

const SPRING_FOLD = { type: 'spring', stiffness: 420, damping: 42, mass: 0.8 } as const;

/** Depth of the row currently under the pointer, for the rail's grown label. */
function useRailPeek(enabled: boolean) {
  const [peek, setPeek] = React.useState<string | null>(null);
  const timer = React.useRef<number | undefined>(undefined);
  const show = React.useCallback(
    (id: string) => {
      if (!enabled) return;
      window.clearTimeout(timer.current);
      setPeek(id);
    },
    [enabled],
  );
  const scheduleHide = React.useCallback(() => {
    window.clearTimeout(timer.current);
    timer.current = window.setTimeout(() => setPeek(null), 220);
  }, []);
  React.useEffect(() => () => window.clearTimeout(timer.current), []);
  return { peek, show, scheduleHide };
}

export function ResizableSidebar({
  /** Optional, so a frame can be mounted without page children. */
  children: pageChildren,
  sections,
  footer = [],
  value,
  frame,
  onFrameChange,
  drawerBelow = DRAWER_BELOW,
  header,
  notice,
  footerSlot,
  topSlot,
  scopeOptions = [],
  onScopeChange,
  onNavigate,
  drawerOpen,
  onDrawerOpenChange,
  className,
}: ResizableSidebarProps) {
  const t = useT();
  const reduceMotion = useReducedMotion();
  const shellRef = React.useRef<HTMLDivElement | null>(null);
  const panelRef = React.useRef<HTMLDivElement | null>(null);
  const wasDrawer = React.useRef(false);
  const wasDrawerMode = React.useRef(false);
  const asideRef = React.useRef<HTMLElement | null>(null);
  const [shellWidth, setShellWidth] = React.useState(1280);
  const [dragging, setDragging] = React.useState(false);
  const dragRef = React.useRef<{ startX: number; startWidth: number; lastX: number; lastT: number; velocity: number } | null>(null);
  const [openGroups, setOpenGroups] = React.useState<string[]>(() =>
    sections.flatMap((section) => section.items.filter((item) => item.children?.length).map((item) => item.id)),
  );
  const { peek, show, scheduleHide } = useRailPeek(frame.collapsed);

  const drawerMode = isDrawer(shellWidth, drawerBelow);
  const drawerActive = drawerMode && drawerOpen;
  const collapsed = frame.collapsed && !drawerMode;
  const width = drawerMode ? 296 : resolveWidth(frame.width, frame.collapsed);

  const save = React.useCallback(
    (next: SidebarFrame) => {
      onFrameChange(next);
      try {
        document.cookie = `${FRAME_COOKIE}=${encodeFrame(next)}; path=/; max-age=31536000; samesite=lax`;
      } catch {
        /* a blocked cookie only costs the remembered frame */
      }
    },
    [onFrameChange],
  );

  /* The frame decides rail or drawer, not the screen. */
  React.useEffect(() => {
    const node = shellRef.current;
    if (!node || typeof ResizeObserver === 'undefined') return;
    const observer = new ResizeObserver((entries) => {
      const box = entries[0]?.contentRect;
      if (box) setShellWidth(box.width);
    });
    observer.observe(node);
    // jsdom lays nothing out; a real browser always reports a box here.
    setShellWidth(node.getBoundingClientRect().width || window.innerWidth);
    return () => observer.disconnect();
  }, []);

  /* ⌘B / Ctrl+B, except where it means bold. */
  React.useEffect(() => {
    const onKey = (event: KeyboardEvent) => {
      if (!isToggleShortcut(event)) return;
      event.preventDefault();
      if (drawerMode) onDrawerOpenChange(!drawerOpen);
      else save({ ...frame, collapsed: !frame.collapsed });
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [drawerMode, drawerOpen, frame, onDrawerOpenChange, save]);

  /* The drawer is a modal: focus in, inert page, Escape out, focus back. */
  const panelNodeRef = React.useRef<HTMLDivElement | null>(null);
  React.useEffect(() => {
    if (!drawerActive) return;
    const panel = panelNodeRef.current;
    panel?.querySelector<HTMLElement>('[data-nav-row], button, a')?.focus();
    const onKey = (event: KeyboardEvent) => {
      if (event.key !== 'Escape') return;
      event.preventDefault();
      onDrawerOpenChange(false);
    };
    // The dialog and the panel share this subtree, so Escape has to be heard
    // on the way up from a row before it reaches the shell.
    panel?.addEventListener('keydown', onKey);
    document.addEventListener('keydown', onKey);
    return () => {
      panel?.removeEventListener('keydown', onKey);
      document.removeEventListener('keydown', onKey);
    };
  }, [drawerActive, onDrawerOpenChange]);

  /* Crossing back into panel mode closes the drawer, but mounting in panel
     mode must not swallow a drawer the page has already opened. */
  React.useEffect(() => {
    if (wasDrawerMode.current && !drawerMode && drawerOpen) onDrawerOpenChange(false);
    wasDrawerMode.current = drawerMode;
  }, [drawerMode, drawerOpen, onDrawerOpenChange]);

  React.useEffect(() => {
    if (drawerActive) return;
    if (wasDrawer.current) {
      const opener = document.querySelector<HTMLElement>('[data-drawer-trigger]');
      opener?.focus();
    }
    wasDrawer.current = drawerActive;
  }, [drawerActive]);

  /* Drag the edge: resize, fold, throw. */
  const beginDrag = (event: React.PointerEvent<HTMLDivElement>) => {
    if (drawerMode || event.button !== 0) return;
    event.preventDefault();
    dragRef.current = {
      startX: event.clientX,
      startWidth: frame.collapsed ? RAIL_WIDTH : frame.width,
      lastX: event.clientX,
      lastT: performance.now(),
      velocity: 0,
    };
    setDragging(true);
    (event.target as HTMLElement).setPointerCapture?.(event.pointerId);
  };

  const onDragMove = (event: React.PointerEvent<HTMLDivElement>) => {
    const drag = dragRef.current;
    if (!drag) return;
    const now = performance.now();
    const delta = event.clientX - drag.startX;
    if (now - drag.lastT > 8) {
      drag.velocity = (event.clientX - drag.lastX) / (now - drag.lastT);
      drag.lastX = event.clientX;
      drag.lastT = now;
    }
    const raw = drag.startWidth + delta;
    if (raw < RAIL_WIDTH + 8) {
      save({ ...frame, collapsed: true, width: frame.width });
      return;
    }
    const next = rubberBand(raw, 220, 360);
    save({ ...frame, collapsed: false, width: Math.round(next) });
  };

  const endDrag = () => {
    const drag = dragRef.current;
    dragRef.current = null;
    setDragging(false);
    if (!drag) return;
    if (frame.collapsed) return;
    const landing = resolveRelease({ width: frame.width, velocity: drag.velocity });
    save({ ...frame, collapsed: landing.collapsed, width: landing.width });
  };

  const toggle = React.useCallback(() => {
    save({ ...frame, collapsed: !frame.collapsed });
  }, [frame, save]);

  /* Rows. */
  const flatRows = React.useMemo(
    () =>
      sections.flatMap((section) =>
        section.items.flatMap((item) => [
          item,
          ...(item.children && openGroups.includes(item.id) ? item.children : []),
        ]),
      ),
    [sections, openGroups],
  );

  const rowsKeyDown = (event: React.KeyboardEvent<HTMLDivElement>) => {
    if (!['ArrowDown', 'ArrowUp', 'Home', 'End'].includes(event.key)) return;
    const nodes = Array.from(
      event.currentTarget.querySelectorAll<HTMLElement>('[data-nav-row]'),
    );
    if (nodes.length === 0) return;
    const from = nodes.findIndex((node) => node === document.activeElement);
    const next = moveRow(from, nodes.length, event.key);
    if (next === null) return;
    event.preventDefault();
    nodes[next]?.focus();
  };

  const isActive = (row: NavRow) =>
    value === row.href ||
    (row.href !== undefined && row.href !== '/dashboard' && value.startsWith(`${row.href}/`));

  const activeParent = sections
    .flatMap((section) => section.items)
    .find((item) => item.children?.some((child) => isActive(child)));

  React.useEffect(() => {
    if (activeParent) {
      setOpenGroups((groups) => (groups.includes(activeParent.id) ? groups : [...groups, activeParent.id]));
    }
    // Only react to a new page, not to the list identity.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [value]);

  const renderRow = (row: NavRow, depth = 0) => {
    const active = isActive(row);
    const groupOpen = openGroups.includes(row.id);
    const showLabel = !collapsed || peek === row.id;
    const Icon = row.icon;
    const content = (
      <>
        <span className="relative z-10 flex h-5 w-5 shrink-0 items-center justify-center">
          {Icon}
          {row.badge ? (
            <span
              className={cn(
                'absolute -right-2 -top-1.5 grid min-w-[15px] place-items-center rounded-full bg-primary px-1 text-[10px] font-semibold leading-[15px] text-primary-foreground ring-2 ring-card',
                !collapsed && 'hidden',
              )}
              aria-hidden="true"
            >
              {row.badge > 99 ? '99+' : row.badge}
            </span>
          ) : null}
          {row.dot ? (
            <span className="absolute -right-0.5 -top-0.5 h-1.5 w-1.5 rounded-full bg-primary ring-2 ring-card" aria-hidden="true" />
          ) : null}
        </span>
        <span
          className={cn(
            'relative z-10 min-w-0 flex-1 truncate text-left transition-opacity',
            showLabel ? 'opacity-100' : 'opacity-0',
          )}
          style={{ transitionDuration: reduceMotion ? '0ms' : '140ms' }}
        >
          {row.label}
        </span>
        {row.badge ? (
          <span
            className={cn(
              'relative z-10 rounded-full border border-border px-1.5 text-[11px] font-medium tabular-nums text-muted-foreground',
              !showLabel && 'hidden',
            )}
          >
            {row.badge}
          </span>
        ) : null}
      </>
    );

    const shared = cn(
      'group relative flex h-9 w-full items-center gap-2.5 rounded-lg pl-2.5 pr-2 text-[13px] font-medium transition-colors',
      depth > 0 && 'h-8 pl-2',
      active ? 'text-foreground' : 'text-muted-foreground hover:text-foreground',
      'focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-offset-1 focus-visible:ring-offset-card',
    );

    const fill = active ? (
      <motion.span
        layoutId="nav-current-fill"
        className="absolute inset-0 rounded-lg bg-primary/10"
        transition={reduceMotion ? { duration: 0 } : { type: 'spring', stiffness: 380, damping: 34 }}
      />
    ) : (
      <span
        className={cn(
          'absolute inset-0 rounded-lg bg-muted opacity-0 transition-opacity duration-200 group-hover:opacity-100',
          reduceMotion && 'transition-none',
        )}
      />
    );

    if (row.children?.length) {
      return (
        <div key={row.id} className="relative">
          <button
            type="button"
            data-nav-row
            aria-expanded={groupOpen}
            aria-controls={`nav-group-${row.id}`}
            onPointerEnter={() => show(row.id)}
            onPointerLeave={scheduleHide}
            onClick={() => {
              if (collapsed) {
                save({ ...frame, collapsed: false });
                setOpenGroups((groups) => (groups.includes(row.id) ? groups : [...groups, row.id]));
                return;
              }
              setOpenGroups((groups) =>
                groups.includes(row.id) ? groups.filter((id) => id !== row.id) : [...groups, row.id],
              );
            }}
            className={cn(shared, active || groupOpen ? 'text-foreground' : undefined)}
          >
            {fill}
            {content}
            <ChevronDown
              className={cn(
                'relative z-10 h-3.5 w-3.5 shrink-0 transition-transform',
                groupOpen && 'rotate-180',
                !showLabel && 'hidden',
              )}
            />
          </button>
          <div id={`nav-group-${row.id}`} hidden={!groupOpen}>
            <div className="relative mt-0.5 space-y-0.5">
              {/* The branch from the group's icon to its pages. */}
              <span
                aria-hidden="true"
                className="pointer-events-none absolute bottom-2 left-[21px] top-0 w-px bg-border"
              />
              {row.children.map((child) => renderRow(child, depth + 1))}
            </div>
          </div>
        </div>
      );
    }

    const row2 = row.href ? (
      <Link
        key={row.id}
        href={row.href}
        data-nav-row
        aria-current={active ? 'page' : undefined}
        onPointerEnter={() => show(row.id)}
        onPointerLeave={scheduleHide}
        onFocus={() => show(row.id)}
        onBlur={scheduleHide}
        onClick={onNavigate}
        className={shared}
      >
        {fill}
        {content}
        {depth > 0 ? (
          <span
            aria-hidden="true"
            className={cn(
              'absolute left-[21px] top-1/2 h-px w-2.5 -translate-y-1/2',
              active ? 'bg-primary/40' : 'bg-border',
            )}
          />
        ) : null}
      </Link>
    ) : (
      <button key={row.id} type="button" data-nav-row className={shared}>
        {fill}
        {content}
      </button>
    );

    return (
      <div key={row.id} className="relative">
        {row2}
        {/* In the rail the label grows out of the row instead of a tooltip. */}
        {collapsed ? (
          <span
            aria-hidden="true"
            className={cn(
              'pointer-events-none absolute left-[46px] top-1/2 z-30 h-7 -translate-y-1/2 items-center whitespace-nowrap rounded-md border border-border bg-card px-2 text-[12px] font-medium text-foreground opacity-0 shadow-sm transition-opacity',
              peek === row.id && 'opacity-100',
            )}
            style={{ transitionDuration: reduceMotion ? '0ms' : '180ms', display: peek === row.id ? 'flex' : 'none' }}
          >
            {row.label}
            {row.badge ? (
              <span className="ml-1.5 rounded-full bg-primary px-1.5 text-[10px] font-semibold text-primary-foreground">
                {row.badge}
              </span>
            ) : null}
          </span>
        ) : null}
      </div>
    );
  };

  const panel = (
    <div ref={panelRef} className="flex h-full min-h-0 flex-col">
      <div className={cn('shrink-0', collapsed ? 'px-2 pt-3' : 'px-3 pt-3')}>{header}</div>

      {topSlot ? <div className={cn('shrink-0', collapsed ? 'px-2 pt-2' : 'px-3 pt-2')}>{topSlot}</div> : null}

      <div className="mt-2 flex shrink-0 items-center justify-between gap-2 px-2">
        <button
          type="button"
          onClick={() => (drawerMode ? onDrawerOpenChange(false) : toggle())}
          aria-expanded={!collapsed}
          aria-controls="desktop-dashboard-navigation"
          aria-label={collapsed ? 'Expand sidebar' : 'Collapse sidebar'}
          className={cn(
            'grid h-8 w-8 place-items-center rounded-lg text-muted-foreground transition-colors hover:bg-muted hover:text-foreground focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring',
            'focus-visible:ring-offset-1',
          )}
        >
          {collapsed ? <PanelLeftOpen className="h-4 w-4" /> : <PanelLeftClose className="h-4 w-4" />}
        </button>
        {!collapsed ? (
          <label className="relative min-w-0 flex-1">
            <span className="sr-only">School scope</span>
            <select
              value={frame.id}
              onChange={(event) => onScopeChange?.(event.target.value)}
              className="h-8 w-full cursor-pointer appearance-none truncate rounded-lg border border-border bg-card pl-2 pr-6 text-[11px] font-medium text-muted-foreground transition-colors hover:text-foreground focus:outline-none focus-visible:ring-2 focus-visible:ring-ring"
            >
              {scopeOptions.map((option) => (
                <option key={option.id} value={option.id}>
                  {option.label}
                </option>
              ))}
            </select>
            <ChevronDown className="pointer-events-none absolute right-1.5 top-1/2 h-3 w-3 -translate-y-1/2 text-muted-foreground" />
          </label>
        ) : null}
      </div>

      <nav
        id="desktop-dashboard-navigation"
        aria-label={t("Menyu ya dashibodi", "Dashboard navigation")}
        onKeyDown={rowsKeyDown}
        className="mt-2 min-h-0 flex-1 overflow-y-auto overflow-x-visible overscroll-contain px-2 pb-3"
      >
        {sections.map((section) => {
          if (section.items.length === 0) return null;
          return (
            <div key={section.id} className="pb-3">
              <div className="flex h-6 items-center px-2.5">
                {collapsed ? (
                  <span className="h-px w-4 bg-border" aria-hidden="true" />
                ) : (
                  <p className="text-[11px] font-semibold uppercase tracking-[0.08em] text-muted-foreground/70">
                    {section.label}
                  </p>
                )}
                <span className="sr-only">{section.label}</span>
              </div>
              <div className="space-y-0.5">{section.items.map((row) => renderRow(row))}</div>
            </div>
          );
        })}

        {footer.length > 0 ? (
          <div className="mt-1 space-y-0.5 border-t border-border pt-2">
            {footer.map((row) => renderRow(row))}
          </div>
        ) : null}
      </nav>

      {notice && !collapsed ? <div className="shrink-0 px-3 pb-2">{notice}</div> : null}
      {footerSlot ? <div className="shrink-0 border-t border-border px-2 py-2">{footerSlot}</div> : null}
    </div>
  );

  return (
    <div ref={shellRef} className={cn('flex h-[100dvh] w-full overflow-hidden bg-background', className)}>
      <aside
        ref={asideRef}
        data-sidebar-panel
        aria-label={t("Dashibodi", "Dashboard")}
        className={cn(
          'relative shrink-0 border-r border-border bg-card',
          drawerMode ? 'hidden' : 'block',
          !dragging && 'transition-[width] duration-300 motion-reduce:transition-none',
        )}
        style={{ width }}
      >
        {panel}
        {/* The edge: drag to resize or fold; arrow keys do the same. */}
        <div
          role="separator"
          aria-orientation="vertical"
          aria-label={t("Badilisha ukubwa wa menyu", "Resize navigation")}
          aria-valuenow={width}
          aria-valuemin={RAIL_WIDTH}
          aria-valuemax={360}
          tabIndex={0}
          onPointerDown={beginDrag}
          onPointerMove={onDragMove}
          onPointerUp={endDrag}
          onPointerCancel={endDrag}
          onDoubleClick={toggle}
          onKeyDown={(event) => {
            const action = edgeKey(event.key, frame.width, frame.collapsed);
            if (action.toggle) {
              event.preventDefault();
              toggle();
            } else if (action.width !== undefined) {
              event.preventDefault();
              save({ ...frame, collapsed: false, width: clampWidth(Math.max(240, action.width)) });
            }
          }}
          className="group absolute -right-1 top-0 z-20 h-full w-2 cursor-col-resize touch-none focus-visible:outline-none"
        >
          <span
            className={cn(
              'absolute right-0.5 top-0 h-full w-px bg-transparent transition-colors group-hover:bg-border group-focus-visible:bg-ring',
              dragging && 'bg-primary',
            )}
          />
        </div>
      </aside>

      <div
        className="flex h-full min-h-0 min-w-0 flex-1 flex-col"
        {...(drawerActive ? { inert: true } : {})}
      >
        {pageChildren}
      </div>

      <AnimatePresence>
        {drawerActive ? (
          <motion.div
            key="drawer"
            className="fixed inset-0 z-50"
            initial={{ opacity: 0 }}
            animate={{ opacity: 1 }}
            exit={{ opacity: 0 }}
            transition={{ duration: reduceMotion ? 0 : 0.18, ease: EASE_OUT_QUART }}
          >
            <button
              type="button"
              aria-label={t("Funga menyu", "Close navigation")}
              onClick={() => onDrawerOpenChange(false)}
              className="absolute inset-0 bg-black/45"
            />
            <motion.div
              role="dialog"
              aria-modal="true"
              aria-label="Dashboard navigation"
              initial={{ x: '-100%' }}
              animate={{ x: 0 }}
              exit={{ x: '-100%' }}
              transition={reduceMotion ? { duration: 0 } : { type: 'spring', stiffness: 420, damping: 40 }}
              className="relative h-full w-[86vw] max-w-[320px] border-r border-border bg-card shadow-2xl"
            >
              <div
                ref={panelNodeRef}
                className="h-full"
                onClick={(event) => {
                  if ((event.target as HTMLElement).closest('[data-nav-row]')) onDrawerOpenChange(false);
                }}
              >
                {panel}
              </div>
            </motion.div>
          </motion.div>
        ) : null}
      </AnimatePresence>
    </div>
  );
}

function readFrameCookie(): string | undefined {
  if (typeof document === 'undefined') return undefined;
  try {
    return document.cookie
      .split('; ')
      .find((entry) => entry.startsWith(`${FRAME_COOKIE}=`))
      ?.split('=')[1];
  } catch {
    return undefined;
  }
}

/**
 * The saved frame, read once before the panel paints. The shell only mounts
 * behind its loader, so there is no server render to disagree with and no
 * flash of the default width.
 */
export function useSavedFrame(initial?: string): [SidebarFrame, (frame: SidebarFrame) => void] {
  const [frame, setFrame] = React.useState<SidebarFrame>(() =>
    decodeFrame(readFrameCookie() ?? initial),
  );
  return [frame, setFrame];
}

export { DRAWER_BELOW };
