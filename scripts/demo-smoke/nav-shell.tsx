/**
 * Exercises the resizable navigation frame: the pure fold/throw maths, then the
 * panel itself in jsdom (fold with ⌘B, the edge separator, groups, the rail,
 * and the drawer below the frame's own width).
 */
import './dom';
import React, { act } from 'react';
import assert from 'node:assert/strict';
import { createRoot } from 'react-dom/client';
import { PathnameContext } from 'next/dist/shared/lib/hooks-client-context.shared-runtime';
import { AppRouterContext } from 'next/dist/shared/lib/app-router-context.shared-runtime';
import {
  DEFAULT_WIDTH,
  RAIL_WIDTH,
  MIN_WIDTH,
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
} from '../../src/components/admin/nav/fold';
import { buildSections, buildFooter } from '../../src/components/admin/nav/nav-model';
import { AppFrame } from '../../src/components/admin/nav/app-frame';
import { ResizableSidebar } from '../../src/components/admin/nav/resizable-sidebar';

(globalThis as any).EventTarget = window.EventTarget;

/* ------------------------------------------------------------------ maths */
assert.equal(clampWidth(100), MIN_WIDTH, 'a width below the minimum is not a width');
assert.equal(clampWidth(9999), 360);
assert.equal(clampWidth(Number.NaN), DEFAULT_WIDTH);
assert.equal(resolveWidth(300, false), 300);
assert.equal(resolveWidth(300, true), RAIL_WIDTH, 'folded means the rail, whatever width was saved');

// Rubber banding resists past the ends but never runs away.
assert.equal(rubberBand(260, 220, 360), 260);
assert.ok(rubberBand(400, 220, 360) > 360 && rubberBand(400, 220, 360) < 400);
assert.ok(rubberBand(120, 220, 360) < 220);

// Release: a throw toward the rail folds, a slow stop in the band opens.
assert.deepEqual(resolveRelease({ width: 150, velocity: -600 }), { collapsed: true, width: MIN_WIDTH });
assert.equal(resolveRelease({ width: 240, velocity: 0 }).collapsed, false);
// Midpoint between the rail and the minimum is 142px: below it the rail, above it open.
assert.equal(resolveRelease({ width: 130, velocity: 0 }).collapsed, true, 'the midpoint decides a slow release');
assert.equal(resolveRelease({ width: 150, velocity: 0 }).collapsed, false);

// Persistence round-trips, and a junk cookie lands on a usable frame.
const frame = { id: 'main', width: 314, collapsed: true };
assert.deepEqual(decodeFrame(encodeFrame(frame)), frame);
assert.deepEqual(decodeFrame(undefined), { id: 'main', width: DEFAULT_WIDTH, collapsed: false });
assert.deepEqual(decodeFrame('::abc').width, DEFAULT_WIDTH);
assert.equal(encodeFrame({ id: 'a b!', width: 300, collapsed: false }), 'ab:0:300');

// Keyboard.
assert.deepEqual(edgeKey('Enter', 300, false), { toggle: true });
assert.deepEqual(edgeKey('ArrowLeft', 300, false), { width: 284 });
assert.deepEqual(edgeKey('ArrowRight', 360, false), { width: 360 });
assert.equal(moveRow(0, 5, 'ArrowUp'), 0);
assert.equal(moveRow(4, 5, 'ArrowDown'), 4);
assert.equal(moveRow(1, 5, 'End'), 4);
assert.equal(moveRow(1, 5, 'x'), null);
assert.ok(isToggleShortcut({ key: 'b', metaKey: true }));
assert.ok(isToggleShortcut({ key: 'B', ctrlKey: true, target: { tagName: 'DIV' } as any }));
assert.equal(isToggleShortcut({ key: 'b', metaKey: true, target: { tagName: 'TEXTAREA' } as any }), false);
assert.equal(isToggleShortcut({ key: 'b', metaKey: true, shiftKey: true }), false);
assert.equal(isToggleShortcut({ key: 'b' }), false);
assert.ok(isDrawer(600));
assert.equal(isDrawer(1024), false);
assert.equal(isDrawer(600, 500), false, 'the drawer threshold is configurable');

/* ------------------------------------------------------------------- model */
const allowAll = () => true;
const sections = buildSections(allowAll, { students: 150, finance: 3, communications: 0 });
const academic = sections.find((section) => section.id === 'academic-operations');
assert.ok(academic, 'academic operations is a group');
assert.equal(academic!.items[0].children?.length, 4, 'with every page underneath');
assert.equal(academic!.items[0].children?.find((row) => row.id === 'students')?.badge, 150);
assert.equal(buildSections((module) => module !== 'finance', {}).some((section) =>
  section.items.some((item) => item.id === 'finance' || item.children?.some((child) => child.id === 'finance')),
), false, 'role scoping still hides modules');
assert.ok(buildFooter(allowAll).some((row) => row.id === 'help'));

/* -------------------------------------------------------------------- panel */
const container = document.getElementById('root')!;
const root = createRoot(container);
/** A second, untouched container for the small-frame mount. */
const smallHost = document.createElement('div');
smallHost.id = 'small-frame';
document.body.appendChild(smallHost);
const smallContainer = smallHost;
const flush = async (ms = 60) => act(async () => { await new Promise((resolve) => setTimeout(resolve, ms)); });
const q = <T extends Element>(selector: string) => container.querySelector<T>(selector);
const panel = () => q<HTMLElement>('[data-sidebar-panel]')!;
const edge = () => q<HTMLElement>('[role="separator"]')!;
const press = (key: string, init: KeyboardEventInit = {}, target: Element | Document = document) => {
  const event = new KeyboardEvent('keydown', { key, bubbles: true, cancelable: true, ...init });
  target.dispatchEvent(event);
  return event;
};

const router = {
  push: () => undefined,
  replace: () => undefined,
  refresh: () => undefined,
  back: () => undefined,
  forward: () => undefined,
  prefetch: () => undefined,
  bfcacheId: 'nav-check',
};

async function render(pathname: string, extra: Partial<React.ComponentProps<typeof AppFrame>> = {}) {
  await act(async () => {
    root.render(
      <AppRouterContext.Provider value={router as never}>
      <PathnameContext.Provider value={pathname}>
        <AppFrame
          canAccess={() => true}
          role="ADMIN"
          signOut={() => undefined}
          counts={{ students: 150, finance: 3 }}
          onOpenSearch={() => undefined}
          onOpenMobile={() => undefined}
          mobileOpen={false}
          onMobileOpenChange={() => undefined}
          {...extra}
        >
          <main>Page</main>
        </AppFrame>
      </PathnameContext.Provider>
      </AppRouterContext.Provider>,
    );
  });
  await flush();
}

/** Opens its own drawer, so Escape has state to close. */
function DrawerHarness() {
  const [open, setOpen] = React.useState(true);
  return (
    <ResizableSidebar
      sections={[{ id: 'a', label: 'A', items: [{ id: '/dashboard', label: 'Command deck', href: '/dashboard' }] }]}
      value="/dashboard"
      frame={{ id: 'main', width: DEFAULT_WIDTH, collapsed: false }}
      onFrameChange={() => undefined}
      header={<span>School</span>}
      scopeOptions={[{ id: 'main', label: 'main' }]}
      onScopeChange={() => undefined}
      drawerOpen={open}
      onDrawerOpenChange={setOpen}
    >
      <main>Page</main>
    </ResizableSidebar>
  );
}

async function main() {
  await render('/dashboard/finance');

  // Links (not a squeezed layout): the current page is marked for a reader.
  assert.ok(panel(), 'the panel renders beside the page');
  const current = container.querySelectorAll('[aria-current="page"]');
  assert.equal(current.length, 1, 'exactly one current row');
  assert.match(current[0].textContent ?? '', /Finance/);
  assert.match(current[0].getAttribute('aria-label') ?? current[0].textContent ?? '', /Finance/);
  assert.equal(panel().style.width, '272px', 'the open width is applied');
  assert.match(container.textContent ?? '', /Academic operations/, 'the group label is shown');
  assert.ok(q('[role="separator"]'), 'the edge exists');
  assert.equal(edge().getAttribute('aria-valuenow'), '272');
  assert.equal(edge().getAttribute('aria-valuemin'), String(RAIL_WIDTH));

  // The edge is a keyboard target: ← shrinks, Enter folds.
  await act(async () => press('ArrowLeft', {}, edge()));
  await flush();
  assert.equal(panel().style.width, '256px', 'arrow keys resize the edge');
  await act(async () => press('Enter', {}, edge()));
  await flush();
  assert.equal(panel().style.width, '64px', 'the panel folds to the rail');
  assert.ok(container.textContent?.includes('Finance'), 'rail labels stay in the accessibility tree');
  assert.equal(q('[aria-label="Expand sidebar"]') !== null, true, 'the fold control flips');

  // ⌘B opens it again, but never while typing in a field.
  const typeField = document.createElement('textarea');
  document.body.appendChild(typeField);
  await act(async () => press('b', { metaKey: true }, typeField));
  await flush();
  assert.equal(panel().style.width, '64px', 'Ctrl/⌘B inside a field means bold, not fold');
  typeField.remove();
  await act(async () => press('b', { metaKey: true }));
  await flush();
  assert.equal(panel().style.width, '256px', '⌘B unfolds the panel');

  // Groups: disclosure with aria-expanded, pages underneath, branches drawn.
  const group = Array.from(container.querySelectorAll('button[aria-expanded]')).find((button) =>
    (button.textContent ?? '').includes('Academic operations'),
  ) as HTMLButtonElement;
  assert.ok(group, 'the group is a disclosure button');
  assert.equal(group.getAttribute('aria-expanded'), 'true', 'a page inside opens its group');
  const groupPages = container.querySelector('#nav-group-academic') as HTMLElement;
  assert.equal(groupPages.hidden, false);
  assert.ok(groupPages.textContent?.includes('Attendance'));
  assert.ok(groupPages.querySelector('span[aria-hidden="true"]'), 'a branch is drawn from the group icon');
  await act(async () => group.click());
  await flush();
  assert.equal(container.querySelector('#nav-group-academic')!.hasAttribute('hidden'), true, 'clicking closes it');

  // Navigate elsewhere: the current row and its group follow.
  await render('/dashboard/ai-tools');
  assert.match(container.querySelectorAll('[aria-current="page"]')[0]?.textContent ?? '', /Shule Guide/);

  // Small frame: it becomes a drawer with a modal contract, not a squeezed rail.
  // jsdom measures every element as 0px, so stub the frame's own box.
  const originalRect = HTMLElement.prototype.getBoundingClientRect;
  HTMLElement.prototype.getBoundingClientRect = function measured() {
    return { width: 420, height: 800, top: 0, left: 0, right: 420, bottom: 800, x: 0, y: 0, toJSON: () => ({}) } as DOMRect;
  };
  (globalThis as any).ResizeObserver = class {
    constructor(private callback: ResizeObserverCallback) {}
    observe() {
      this.callback(
        [{ contentRect: { width: 420, height: 800 } } as unknown as ResizeObserverEntry],
        this as unknown as ResizeObserver,
      );
    }
    unobserve() {}
    disconnect() {}
  };
  // Reduced motion: the drawer keeps its modal contract and drops the travel,
  // which also means the exit does not wait on a frame in jsdom.
  const reduced = () =>
    ({
      matches: true,
      media: '(prefers-reduced-motion: reduce)',
      onchange: null,
      addListener: () => undefined,
      removeListener: () => undefined,
      addEventListener: () => undefined,
      removeEventListener: () => undefined,
      dispatchEvent: () => false,
    }) as unknown as MediaQueryList;
  window.matchMedia = reduced as typeof window.matchMedia;
  (globalThis as any).matchMedia = reduced;

  // A fresh mount at the small size: the frame, not the screen, decides.
  const small = createRoot(smallContainer);
  await act(async () => {
    small.render(
      <AppRouterContext.Provider value={router as never}>
        <PathnameContext.Provider value="/dashboard">
          <DrawerHarness>
          </DrawerHarness>
        </PathnameContext.Provider>
      </AppRouterContext.Provider>,
    );
  });
  await flush(200);
  const smallQ = (selector: string) => smallContainer.querySelector(selector);
  const dialog = smallQ('[role="dialog"]');
  assert.ok(dialog, 'below the frame threshold it is a dialog');
  assert.equal(dialog!.getAttribute('aria-modal'), 'true');
  assert.ok(smallQ('[aria-label="Close navigation"]'), 'the scrim closes it');
  await act(async () => press('Escape'));
  await flush(400);
  assert.equal(smallQ('[role="dialog"]'), null, 'Escape closes the drawer');
  HTMLElement.prototype.getBoundingClientRect = originalRect;
  console.log('Navigation frame checks passed');
}

main().then(
  () => process.exit(0),
  (error) => {
    console.error(error);
    process.exit(1);
  },
);
