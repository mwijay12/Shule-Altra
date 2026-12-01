'use client';

/**
 * @fileOverview Morphing chart: bars, line and area as one set of marks.
 *
 * Resting bars are stacks of 2px hairlines over a faint column. Choosing Line
 * condenses each bar up into a bead and strings a thread through them; Area
 * pours the fill down from the line; from Bars the bars widen until they touch
 * and melt into the wash. The morph is a function of the switch's position, so
 * the thumb can be dragged and the chart follows frame by frame, and changing
 * your mind mid-morph runs it back from where it is.
 *
 * Adapted from Hairline UI's Morphing chart (MIT,
 * https://hairlineui.com/ui/morphing-chart) to this product's hairlines, the
 * `--chart-*` tokens, `useReducedMotion` and a hidden data table.
 */

import * as React from 'react';
import { motion, useInView } from 'motion/react';
import { cn } from '@/lib/utils';
import { EASE_OUT_QUART } from '@/lib/motion/tokens';
import { GlidingTooltip } from '@/components/motion/chart-interaction';
import { useReducedMotion } from '@/hooks/use-reduced-motion';
import {
  DEFAULT_PLOT,
  SHAPES,
  areaPath,
  compact,
  curveYAt,
  layoutPoints,
  monotonePath,
  morphFrame,
  nearestShape,
  niceMax,
  plotExtent,
  shapePosition,
  visibleLabels,
  type ChartShape,
  type Point,
} from './chart-geometry';

export type MorphingChartProps = {
  labels: string[];
  values: number[];
  /** Longer names for the readout, e.g. "October 2025". Defaults to labels. */
  titles?: string[];
  shape?: ChartShape;
  defaultShape?: ChartShape;
  onShapeChange?: (shape: ChartShape) => void;
  title?: string;
  caption?: string;
  /** The accessible name, when the surface already prints the heading itself. */
  ariaLabel?: string;
  /** Set false when the surrounding card already prints the title and total. */
  heading?: boolean;
  /** How the figure and the readout read. The axis uses the same in compact form. */
  format?: (value: number) => string;
  /** Axis text for a value; the total uses `format`. */
  formatAxis?: (value: number) => string;
  className?: string;
  /** Plot height in px. */
  height?: number;
  /** A secondary series drawn faintly behind the marks, e.g. the target. */
  reference?: number;
  referenceLabel?: string;
  /** A second measured series (pending), drawn as a dashed thread from its values. */
  secondary?: readonly number[];
  secondaryLabel?: string;
  /** Dim this chart while another surface owns the pointer; 1 keeps it lit. */
  dimmed?: number;
  /** Mount only once on screen, so the entrance is actually seen. */
  defer?: boolean;
  /** The mark ink; defaults to the primary action colour. */
  color?: string;
  /**
   * Show the newest value in a tooltip that glides from mark to mark. Off by
   * default, because the chart already prints the reading above the plot.
   */
  tooltip?: boolean;
  /** Extra rows under the chart; the page's own legend. */
  footer?: React.ReactNode;
};

const GAP = 2;
const HAIRLINE_STEP = 3;

/** Rows of 2px hairlines for a column of a given height. */
function hairlineRows(height: number): number {
  if (height < 3) return 0;
  return Math.max(1, Math.floor((height + GAP) / HAIRLINE_STEP));
}

export function MorphingChart({
  labels,
  values,
  titles,
  shape,
  defaultShape = 'bars',
  onShapeChange,
  title = 'Revenue',
  caption,
  ariaLabel,
  heading = true,
  format = (value) => value.toLocaleString('en-US'),
  formatAxis = compact,
  className,
  height = 232,
  reference,
  referenceLabel,
  secondary,
  secondaryLabel,
  dimmed = 1,
  defer = false,
  tooltip = false,
  color,
  footer,
}: MorphingChartProps) {
  const reduceMotion = useReducedMotion();
  const [innerShape, setInnerShape] = React.useState<ChartShape>(defaultShape);
  const activeShape = shape ?? innerShape;
  const [width, setWidth] = React.useState(640);
  const wrapRef = React.useRef<HTMLDivElement | null>(null);
  const svgRef = React.useRef<SVGSVGElement | null>(null);
  const [box, setBox] = React.useState<{ width: number; height: number }>({ width: 0, height: 0 });
  const [hover, setHover] = React.useState<number | null>(null);
  const [reading, setReading] = React.useState<number | null>(null);

  // The morph position is animated; the switch's thumb is dragged directly.
  const target = shapePosition(activeShape);
  // The morph position, in shape units: 0 bars, 1 line, 2 area.
  const [position, setPosition] = React.useState<number>(target);
  const positionRef = React.useRef(position);
  const rafRef = React.useRef<number>(0);
  const [scrubbing, setScrubbing] = React.useState(false);

  React.useEffect(() => {
    positionRef.current = position;
  }, [position]);

  const animateTo = React.useCallback(
    (next: number) => {
      if (rafRef.current) cancelAnimationFrame(rafRef.current);
      if (reduceMotion) {
        setPosition(next);
        return;
      }
      const from = positionRef.current;
      if (Math.abs(next - from) < 0.001) return;
      const started = performance.now();
      const duration = 460 + Math.abs(next - from) * 400;
      const step = (now: number) => {
        const t = Math.min(1, (now - started) / duration);
        // easeInOutCubic, so a morph that is reversed continues from its frame.
        const eased = t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2;
        setPosition(from + (next - from) * eased);
        if (t < 1) rafRef.current = requestAnimationFrame(step);
        else rafRef.current = 0;
      };
      rafRef.current = requestAnimationFrame(step);
    },
    [reduceMotion],
  );

  React.useEffect(() => {
    if (!scrubbing) animateTo(target);
  }, [animateTo, scrubbing, target]);

  React.useEffect(() => () => {
    if (rafRef.current) cancelAnimationFrame(rafRef.current);
  }, []);

  React.useEffect(() => {
    const node = wrapRef.current;
    if (!node || typeof ResizeObserver === 'undefined') return;
    const observer = new ResizeObserver((entries) => {
      const next = entries[0]?.contentRect.width;
      if (next && next > 0) setWidth(next);
    });
    observer.observe(node);
    return () => observer.disconnect();
  }, []);

  const plot = React.useMemo(
    () => ({
      width,
      height,
      paddingLeft: width < 420 ? 34 : DEFAULT_PLOT.paddingLeft,
      paddingRight: DEFAULT_PLOT.paddingRight,
      paddingTop: DEFAULT_PLOT.paddingTop,
      paddingBottom: DEFAULT_PLOT.paddingBottom,
    }),
    [width, height],
  );

  const points = React.useMemo(() => layoutPoints(values, plot), [values, plot]);
  const extent = plotExtent(plot);
  const frame = React.useMemo(
    () => morphFrame(points, position, extent.right - extent.left, extent.bottom),
    [points, position, extent],
  );
  const max = niceMax(values);
  const baseline = extent.bottom;
  const total = values.reduce((sum, value) => sum + (Number.isFinite(value) ? Math.max(0, value) : 0), 0);
  const shown = hover ?? reading;
  const shownPoint = shown !== null ? points[shown] : null;
  const shownTitle = shown !== null ? titles?.[shown] ?? labels[shown] ?? '' : '';
  const lineFull = monotonePath(points);
  const curveXs = points.map((point) => point.x);
  const curveYs = points.map((point) => point.y);

  // The second measured series shares the same x positions and the same axis.
  const secondaryPoints = React.useMemo(() => {
    if (!secondary || secondary.length === 0) return null;
    const safe = values.map((value, index) => {
      const next = secondary[index];
      return Number.isFinite(next) ? Math.max(0, next as number) : Math.max(0, value);
    });
    const top = niceMax([...values, ...safe]);
    return points.map((point, index) => ({
      index,
      x: point.x,
      value: safe[index],
      y: extent.bottom - (safe[index] / Math.max(1, top)) * (extent.bottom - extent.top),
    }));
  }, [secondary, values, points, extent]);

  // Deferred mount: the marks appear when the card is on screen, so the
  // entrance is seen rather than played to an empty viewport.
  const seen = useInView(wrapRef, { once: true, amount: 0.2 });
  const ready = !defer || reduceMotion || seen;

  // Where the gliding tooltip sits, measured from the svg's own box.
  const measure = React.useCallback(() => {
    const node = svgRef.current;
    if (!node) return;
    const rect = node.getBoundingClientRect();
    if (rect.width > 0 && rect.height > 0) setBox({ width: rect.width, height: rect.height });
  }, []);

  React.useLayoutEffect(() => {
    measure();
    if (typeof window === 'undefined') return;
    window.addEventListener('resize', measure);
    return () => window.removeEventListener('resize', measure);
  }, [measure, width]);

  const shownIndex = shown !== null && points[shown] ? shown : null;
  const tooltipAnchor = shownIndex !== null && box.width > 0 ? points[shownIndex] : null;

  const choose = (next: ChartShape) => {
    if (next === activeShape) return;
    if (shape === undefined) setInnerShape(next);
    onShapeChange?.(next);
  };

  /* Drag the thumb: the chart follows the finger frame by frame. */
  const scrubRef = React.useRef<{ startX: number; startPosition: number; lastX: number; lastT: number; velocity: number } | null>(null);

  const onThumbDown = (event: React.PointerEvent<HTMLButtonElement>) => {
    if (reduceMotion) return;
    event.currentTarget.setPointerCapture?.(event.pointerId);
    scrubRef.current = {
      startX: event.clientX,
      startPosition: positionRef.current,
      lastX: event.clientX,
      lastT: performance.now(),
      velocity: 0,
    };
    setScrubbing(true);
  };

  const onThumbMove = (event: React.PointerEvent<HTMLButtonElement>) => {
    const drag = scrubRef.current;
    if (!drag) return;
    const thumb = event.currentTarget.getBoundingClientRect();
    const now = performance.now();
    if (now - drag.lastT > 10) {
      drag.velocity = (event.clientX - drag.lastX) / (now - drag.lastT);
      drag.lastX = event.clientX;
      drag.lastT = now;
    }
    const travel = Math.max(1, thumb.width - 22);
    const delta = (event.clientX - drag.startX) / travel;
    const next = Math.min(2, Math.max(0, drag.startPosition + delta));
    setPosition(next);
  };

  const onThumbUp = () => {
    if (!scrubRef.current) return;
    const velocity = scrubRef.current.velocity;
    scrubRef.current = null;
    setScrubbing(false);
    const landing = nearestShape(positionRef.current, velocity);
    if (landing !== activeShape) {
      if (shape === undefined) setInnerShape(landing);
      onShapeChange?.(landing);
    }
  };

  /* Hover and tap: the nearest mark along the year. */
  const onPointerMove = (event: React.PointerEvent<SVGSVGElement>) => {
    const svg = svgRef.current;
    if (!svg || points.length === 0) return;
    const box = svg.getBoundingClientRect();
    const x = ((event.clientX - box.left) / Math.max(1, box.width)) * width;
    let nearest = 0;
    let best = Infinity;
    for (const point of points) {
      const distance = Math.abs(point.x - x);
      if (distance < best) {
        best = distance;
        nearest = point.index;
      }
    }
    setHover(nearest);
  };

  const onKeyDown = (event: React.KeyboardEvent<SVGSVGElement>) => {
    const keys = ['ArrowLeft', 'ArrowRight', 'Home', 'End', 'Escape'];
    if (!keys.includes(event.key)) return;
    event.preventDefault();
    if (event.key === 'Escape') {
      setReading(null);
      return;
    }
    const current = reading ?? 0;
    const next =
      event.key === 'Home'
        ? 0
        : event.key === 'End'
          ? points.length - 1
          : event.key === 'ArrowLeft'
            ? Math.max(0, current - 1)
            : Math.min(points.length - 1, current + 1);
    setReading(next);
  };

  const axisLabels = visibleLabels(labels.length, extent.right - extent.left);
  const referenceY =
    typeof reference === 'number' && reference > 0 && reference <= max
      ? extent.bottom - (reference / max) * (extent.bottom - extent.top)
      : null;

  // The bead that rides the curve, never cutting across it.
  const hoverBead =
    shownPoint && (position > 0.5 || activeShape !== 'bars')
      ? { x: shownPoint.x, y: curveYAt(curveXs, curveYs, shownPoint.x) }
      : null;

  // Bars at rest are hairlines; toward the area they close into a fill.
  const barFill = 1 - frame.wash;
  // One ink for the marks: the primary action colour, so a chart never reads
  // as an action. The theme's own chart ramp can override it.
  const markColor = color ?? 'hsl(var(--primary))';

  return (
    <motion.section
      className={cn('relative overflow-hidden rounded-xl border border-border bg-card', className)}
      aria-label={ariaLabel ?? title}
      animate={{ opacity: dimmed }}
      transition={{ duration: reduceMotion ? 0 : 0.2, ease: EASE_OUT_QUART }}
    >
      <header className="flex flex-col gap-3 px-4 pt-4 sm:flex-row sm:items-start sm:justify-between">
        {heading ? (
        <div className="min-w-0">
          <p className="text-xs font-medium text-muted-foreground">{title}</p>
          <p className="mt-1 font-headline text-xl font-semibold leading-tight tracking-tight text-foreground tabular-nums sm:text-2xl">
            {shownPoint ? format(shownPoint.value) : format(total)}
          </p>
          <p className="mt-0.5 text-xs text-muted-foreground">
            {shownPoint ? (
              <span className="font-medium text-foreground">{shownTitle}</span>
            ) : (
              caption ?? `${labels.length} periods`
            )}
          </p>
        </div>
        ) : (
          <span className="min-w-0" />
        )}
        <ShapeSwitch
          value={activeShape}
          position={position}
          scrubbing={scrubbing}
          reduceMotion={reduceMotion}
          onChange={choose}
          onThumbDown={onThumbDown}
          onThumbMove={onThumbMove}
          onThumbUp={onThumbUp}
        />
      </header>

      <div ref={wrapRef} className="relative mt-2 px-1 pb-2">
        {ready ? (
        <svg
          ref={svgRef}
          role="img"
          tabIndex={0}
          aria-label={`${ariaLabel ?? title}: ${activeShape}. ${labels.length} points, ${format(total)} in total. Use the arrow keys to read each point.`}
          viewBox={`0 0 ${width} ${height}`}
          width="100%"
          height={height}
          className="block touch-pan-y focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
          onPointerMove={onPointerMove}
          onPointerLeave={() => setHover(null)}
          onKeyDown={onKeyDown}
          onBlur={() => setReading(null)}
          onPointerEnter={measure}
        >
          {/* Grid: three hairlines and the axis. */}
          {[0, 0.5, 1].map((fraction) => {
            const y = extent.top + (extent.bottom - extent.top) * fraction;
            return (
              <g key={fraction}>
                <line
                  x1={extent.left}
                  x2={extent.right}
                  y1={y}
                  y2={y}
                  stroke="hsl(var(--border))"
                  strokeWidth={1}
                  shapeRendering="crispEdges"
                />
                <text
                  x={extent.left - 6}
                  y={y + 3.5}
                  textAnchor="end"
                  className="fill-muted-foreground text-[10px] tabular-nums"
                  style={{ fontSize: 10 }}
                >
                  {formatAxis(max * (1 - fraction))}
                </text>
              </g>
            );
          })}

          {referenceY !== null ? (
            <g>
              <line
                x1={extent.left}
                x2={extent.right}
                y1={referenceY}
                y2={referenceY}
                stroke="hsl(var(--chart-3))"
                strokeWidth={1}
                strokeDasharray="4 4"
                opacity={0.8}
              />
              {referenceLabel ? (
                <text
                  x={extent.right}
                  y={referenceY - 5}
                  textAnchor="end"
                  className="fill-muted-foreground"
                  style={{ fontSize: 10 }}
                >
                  {referenceLabel}
                </text>
              ) : null}
            </g>
          ) : null}

          {/* Bars: faint columns of the same hairlines, then the lit ones. */}
          {frame.marks.map((mark) => {
            if (!mark.showBar) return null;
            const columnHeight = baseline - points[mark.index].y;
            const rows = hairlineRows(columnHeight);
            // The lit rows follow the column's real top this frame, so the bar
            // retracts up into its bead instead of shrinking in place.
            const litRows = hairlineRows(baseline - mark.top);
            const lit = shown === mark.index;
            return (
              <g key={`bar-${mark.index}`} opacity={hover !== null && !lit ? 0.45 : 1}>
                {Array.from({ length: rows }, (_, row) => {
                  const y = baseline - row * HAIRLINE_STEP - GAP / 2;
                  return (
                    <line
                      key={`ghost-${row}`}
                      x1={mark.x - mark.barWidth / 2}
                      x2={mark.x + mark.barWidth / 2}
                      y1={y}
                      y2={y}
                      stroke="hsl(var(--muted-foreground))"
                      strokeOpacity={0.16}
                      strokeWidth={GAP}
                      strokeLinecap="butt"
                    />
                  );
                })}
                {Array.from({ length: litRows }, (_, row) => {
                  const y = baseline - row * HAIRLINE_STEP - GAP / 2;
                  return (
                    <line
                      key={`lit-${row}`}
                      x1={mark.x - mark.barWidth / 2}
                      x2={mark.x + mark.barWidth / 2}
                      y1={y}
                      y2={y}
                      stroke={markColor}
                      strokeOpacity={barFill}
                      strokeWidth={GAP}
                      strokeLinecap="butt"
                    />
                  );
                })}
              </g>
            );
          })}

          {/* The wash: the bars widen until they touch, then fade into the fill,
              from 22% under the curve to 3% at the axis. */}
          <defs>
            <linearGradient id="chart-wash" x1="0" y1={extent.top} x2="0" y2={baseline} gradientUnits="userSpaceOnUse">
              <stop offset="0%" stopColor={markColor} stopOpacity={0.22} />
              <stop offset="100%" stopColor={markColor} stopOpacity={0.03} />
            </linearGradient>
          </defs>
          {frame.fill > 0.01 ? (
            <path d={areaPath(points, baseline)} fill="url(#chart-wash)" fillOpacity={frame.fill} stroke="none" />
          ) : null}

          {/* The second measured series: a dashed thread, always under the marks. */}
          {secondaryPoints ? (
            <path
              d={monotonePath(secondaryPoints)}
              fill="none"
              stroke="hsl(var(--accent))"
              strokeWidth={1.6}
              strokeDasharray="5 4"
              strokeLinecap="round"
              opacity={0.85}
            />
          ) : null}

          {/* The thread, drawn as an exact cut of the curve. */}
          {frame.thread > 0.01 ? (
            <>
              <defs>
                <clipPath id="thread-clip">
                  <rect
                    x={extent.left - 2}
                    y={extent.top - 8}
                    width={(extent.right - extent.left + 4) * frame.thread}
                    height={extent.bottom - extent.top + 16}
                  />
                </clipPath>
              </defs>
              <path
                d={lineFull}
                fill="none"
                stroke={markColor}
                strokeWidth={2}
                strokeLinecap="round"
                strokeLinejoin="round"
                clipPath="url(#thread-clip)"
              />
            </>
          ) : null}

          {/* Beads on their values, shrinking to the thread as it passes. */}
          {frame.marks.map((mark) =>
            mark.showBead ? (
              <circle
                key={`bead-${mark.index}`}
                cx={mark.x}
                cy={mark.y}
                r={mark.bead}
                fill="hsl(var(--card))"
                stroke={markColor}
                strokeWidth={1.5}
              />
            ) : null,
          )}

          {/* Hover: light falls off from the mark you are on, and a bead rides the curve. */}
          {hoverBead ? (
            <g pointerEvents="none">
              <line
                x1={shownPoint!.x}
                x2={shownPoint!.x}
                y1={hoverBead.y}
                y2={baseline}
                stroke="hsl(var(--border))"
                strokeWidth={1}
              />
              <circle
                cx={hoverBead.x}
                cy={hoverBead.y}
                r={4}
                fill="hsl(var(--card))"
                stroke={markColor}
                strokeWidth={2}
              />
            </g>
          ) : null}

          {/* Axis labels, thinned from the latest. */}
          {axisLabels.map((index) => (
            <text
              key={`label-${index}`}
              x={points[index]?.x ?? 0}
              y={height - 8}
              textAnchor="middle"
              className={cn(
                'fill-muted-foreground',
                shown === index && 'fill-foreground font-medium',
              )}
              style={{ fontSize: 10 }}
            >
              {labels[index]}
            </text>
          ))}
        </svg>
        ) : (
          <div aria-hidden="true" style={{ height }} />
        )}

        {/* The newest value, on a spring, only where the surface asks for it. */}
        {tooltip && tooltipAnchor ? (
          <GlidingTooltip
            active
            payload={[
              {
                name: secondary ? `verified · ${secondaryLabel ?? 'second series'}` : 'value',
                value: points[shownIndex!].value,
              },
            ]}
            label={shownTitle}
            formatter={(value) => format(value)}
            coordinate={{
              x: (tooltipAnchor.x / Math.max(1, width)) * box.width,
              y: (tooltipAnchor.y / Math.max(1, height)) * box.height,
            }}
            viewBox={{ x: 0, y: 0, width: box.width, height: box.height }}
          />
        ) : null}

        {/* The reading is announced; the marks are a picture. */}
        <p aria-live="polite" className="sr-only">
          {shownPoint ? `${shownTitle}: ${format(shownPoint.value)}` : ''}
        </p>

        {footer ? <div className="mt-3 border-t border-border/60 pt-3">{footer}</div> : null}

        {/* Every value is also in a hidden table. */}
        <table className="sr-only">
          <caption>{ariaLabel ?? title}</caption>
          <thead>
            <tr>
              <th scope="col">Period</th>
              <th scope="col">Value</th>
            </tr>
          </thead>
          <tbody>
            {labels.map((label, index) => (
              <tr key={`${label}-${index}`}>
                <th scope="row">{titles?.[index] ?? label}</th>
                <td>{format(values[index] ?? 0)}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </motion.section>
  );
}

/* --------------------------------------------------------------------------
   The switch: a radio group with a draggable thumb.
   -------------------------------------------------------------------------- */

function ShapeSwitch({
  value,
  position,
  scrubbing,
  reduceMotion,
  onChange,
  onThumbDown,
  onThumbMove,
  onThumbUp,
}: {
  value: ChartShape;
  position: number;
  scrubbing: boolean;
  reduceMotion: boolean;
  onChange: (shape: ChartShape) => void;
  onThumbDown: (event: React.PointerEvent<HTMLButtonElement>) => void;
  onThumbMove: (event: React.PointerEvent<HTMLButtonElement>) => void;
  onThumbUp: () => void;
}) {
  const groupRef = React.useRef<HTMLDivElement | null>(null);

  // One tab stop for the group; the arrow keys move the shape, Home/End go to
  // the ends, exactly as a radio group is meant to behave.
  React.useEffect(() => {
    const group = groupRef.current;
    if (!group) return;
    const buttons = () => {
      const found = group.querySelectorAll('[role="radio"]');
      return Array.from(found) as HTMLButtonElement[];
    };
    const focus = () => {
      const current = buttons().find((button) => button.getAttribute('aria-checked') === 'true');
      current?.focus();
    };
    const onKeyDown = (event: KeyboardEvent) => {
      const index = SHAPES.indexOf(value);
      let next = index;
      if (event.key === 'ArrowRight' || event.key === 'ArrowDown') next = Math.min(SHAPES.length - 1, index + 1);
      else if (event.key === 'ArrowLeft' || event.key === 'ArrowUp') next = Math.max(0, index - 1);
      else if (event.key === 'Home') next = 0;
      else if (event.key === 'End') next = SHAPES.length - 1;
      else return;
      event.preventDefault();
      if (next !== index) {
        onChange(SHAPES[next]);
        window.requestAnimationFrame(focus);
      }
    };
    group.addEventListener('keydown', onKeyDown);
    return () => group.removeEventListener('keydown', onKeyDown);
  }, [value, onChange]);

  return (
    <div
      ref={groupRef}
      role="radiogroup"
      aria-label="Chart shape"
      tabIndex={0}
      onFocus={(event) => {
        if (event.target === event.currentTarget) {
          const current = event.currentTarget.querySelector<HTMLButtonElement>('[role="radio"][aria-checked="true"]');
          current?.focus();
        }
      }}
      className="relative flex shrink-0 items-center rounded-lg border border-border bg-muted/40 p-0.5 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
    >
      <span
        aria-hidden="true"
        data-thumb="true"
        className="mc-thumb absolute inset-y-0.5 left-0.5 rounded-[6px] bg-card shadow-sm"
        style={{
          width: `calc((100% - 4px) / 3)`,
          transform: `translateX(${(position / 2) * 200}%)`,
          transition: scrubbing || reduceMotion ? 'none' : 'transform 220ms cubic-bezier(0.16,1,0.3,1)',
        }}
      />
      {SHAPES.map((shape) => (
        <button
          key={shape}
          type="button"
          role="radio"
          aria-checked={value === shape}
          onClick={() => onChange(shape)}
          onPointerDown={value === shape ? onThumbDown : undefined}
          onPointerMove={onThumbMove}
          onPointerUp={onThumbUp}
          onPointerCancel={onThumbUp}
          tabIndex={value === shape ? 0 : -1}
          className={cn(
            'relative z-10 min-w-[52px] rounded-[6px] px-2.5 py-1 text-[11px] font-medium capitalize transition-colors',
            'focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring',
            value === shape ? 'text-foreground' : 'text-muted-foreground hover:text-foreground',
          )}
        >
          {shape}
        </button>
      ))}
    </div>
  );
}

export default MorphingChart;
