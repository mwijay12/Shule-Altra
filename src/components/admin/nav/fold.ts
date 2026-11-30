/**
 * @fileOverview Geometry and rules for the resizable navigation rail.
 *
 * Kept free of React and the DOM so the fold, the throw and the drawer maths
 * can be checked from a plain script. Adapted from Hairline UI's Sidebar (MIT,
 * https://hairlineui.com/ui/sidebar) to this product's tokens and routes.
 */

export const RAIL_WIDTH = 64;
export const MIN_WIDTH = 220;
export const MAX_WIDTH = 360;
export const DEFAULT_WIDTH = 272;
/** The sidebar becomes a drawer below this much of its own frame. */
export const DRAWER_BELOW = 768;
const EDGE = 9;

export type SidebarFrame = { id: string; width: number; collapsed: boolean };

export function clampWidth(width: number, min = MIN_WIDTH, max = MAX_WIDTH): number {
  if (!Number.isFinite(width)) return DEFAULT_WIDTH;
  return Math.min(max, Math.max(min, Math.round(width)));
}

/**
 * Resolves the panel width the layout should paint. Below `minWidth` the fold
 * follows the pointer, so the width can sit anywhere between the rail and the
 * minimum; it only snaps at the ends.
 */
export function resolveWidth(width: number, collapsed: boolean, min = MIN_WIDTH): number {
  if (collapsed) return RAIL_WIDTH;
  return clampWidth(width, min, MAX_WIDTH);
}

/** Rubber bands past the ends inside the drag band, so the edge resists. */
export function rubberBand(value: number, min: number, max: number): number {
  if (value >= min && value <= max) return value;
  const bound = value > max ? max : min;
  const overshoot = value - bound;
  const limit = value > max ? 40 : Math.max(0, bound - RAIL_WIDTH);
  const damped = limit * (1 - 1 / (Math.abs(overshoot) / 70 + 1));
  return bound + Math.sign(overshoot) * Math.min(damped, Math.abs(overshoot));
}

/**
 * Where a released drag lands. The throw is projected, and the panel lands in
 * the rail or open; between the rail and `minWidth` the midpoint decides.
 */
export function resolveRelease(options: {
  width: number;
  velocity: number;
  min?: number;
}): { collapsed: boolean; width: number } {
  const min = options.min ?? MIN_WIDTH;
  const projected = options.width + options.velocity * 0.18;
  const midpoint = RAIL_WIDTH + (min - RAIL_WIDTH) / 2;
  if (projected < midpoint) return { collapsed: true, width: min };
  return { collapsed: false, width: clampWidth(Math.max(min, options.width), min) };
}

/** Below this much of its own frame, the sidebar is a drawer, not a rail. */
export function isDrawer(frameWidth: number, below = DRAWER_BELOW): boolean {
  return Number.isFinite(frameWidth) && frameWidth < below;
}

/* --------------------------------------------------------------------------
   Persistence. Two journeys only, so a school can share one frame.
   -------------------------------------------------------------------------- */

export const FRAME_COOKIE = 'sidebar-frame';

export function encodeFrame(frame: SidebarFrame): string {
  const width = clampWidth(frame.width);
  return `${(frame.id || 'main').replace(/[^a-zA-Z0-9_-]/g, '').slice(0, 24)}:${frame.collapsed ? 1 : 0}:${width}`;
}

export function decodeFrame(value: string | undefined | null): SidebarFrame {
  if (!value) return { id: 'main', width: DEFAULT_WIDTH, collapsed: false };
  const [id, folded, width] = value.split(':');
  return {
    id: id && id.length > 0 ? id : 'main',
    collapsed: folded === '1',
    width: clampWidth(Number(width) || DEFAULT_WIDTH),
  };
}

/* --------------------------------------------------------------------------
   Keyboard contract: the edge is a separator, rows are arrows.
   -------------------------------------------------------------------------- */

/** ← → nudge the edge; Enter folds or opens. Returns the next width, if any. */
export function edgeKey(
  key: string,
  width: number,
  collapsed: boolean,
): { width?: number; toggle?: boolean } {
  if (key === 'Enter' || key === ' ') return { toggle: true };
  if (key === 'ArrowLeft') return { width: Math.max(MIN_WIDTH - 8, width - 16) };
  if (key === 'ArrowRight') return { width: Math.min(MAX_WIDTH, width + 16) };
  return {};
}

/** Moves a row index through a flat list of focusable rows. */
export function moveRow(index: number, count: number, key: string): number | null {
  if (count <= 0) return null;
  if (key === 'ArrowDown') return index < 0 ? 0 : Math.min(count - 1, index + 1);
  if (key === 'ArrowUp') return index <= 0 ? 0 : index - 1;
  if (key === 'Home') return 0;
  if (key === 'End') return count - 1;
  return null;
}

/** ⌘B / Ctrl+B, but never while a field would mean bold. */
export function isToggleShortcut(event: {
  key: string;
  metaKey?: boolean;
  ctrlKey?: boolean;
  altKey?: boolean;
  shiftKey?: boolean;
  target?: EventTarget | null;
}): boolean {
  if (!(event.metaKey || event.ctrlKey) || event.altKey || event.shiftKey) return false;
  if (event.key.toLowerCase() !== 'b') return false;
  const target = event.target as HTMLElement | null;
  const tag = (target?.tagName ?? '').toUpperCase();
  if (target?.isContentEditable) return false;
  return !['INPUT', 'TEXTAREA', 'SELECT'].includes(tag);
}
