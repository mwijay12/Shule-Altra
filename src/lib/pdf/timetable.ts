/**
 * @fileOverview Printable master timetable, landscape A4, fully vector.
 * Replaces the old `window.print()` path: the grid is drawn with real PDF
 * primitives, so the output is crisp at any DPI and the text stays selectable.
 */

import {
  A4_LANDSCAPE,
  COLORS,
  createDocument,
  downloadPdf,
  finalize,
  letterhead,
  rect,
  text,
  fit,
  table,
  type BuildContext,
} from '@/lib/pdf/kit';
import type { Timetable } from '@/lib/timetable';
import { DAYS, PERIODS, TIMETABLE_CLASSES, TIMETABLE_STREAMS, type Slot } from '@/lib/timetable';

export async function buildTimetablePdf(timetable: Timetable, options: { saved?: boolean } = {}): Promise<Uint8Array> {
  const ctx = await createDocument(
    {
      title: `${options.saved ? "Saved" : "Example"} timetable — ${timetable.className} ${timetable.stream}`,
      subject: 'Master class timetable',
      reference: `TT-${timetable.className.replace(/\s+/g, '')}-${timetable.stream}-${new Date()
        .toISOString()
        .slice(0, 10)
        .replace(/-/g, '')}`,
      issuedBy: 'Academic office',
    },
    { size: A4_LANDSCAPE, margin: 40 }
  );

  const { page, margin, width, font, bold } = ctx;
  letterhead(ctx, options.saved ? 'Saved class timetable' : 'EXAMPLE timetable - not an official schedule', `${timetable.className} · Stream ${timetable.stream} · ${timetable.term}`);

  const gridTop = ctx.cursorY + 10;
  const gridLeft = margin;
  const gridWidth = width - margin * 2;
  const timeWidth = 104;
  const dayWidth = (gridWidth - timeWidth) / timetable.days.length;
  const headerHeight = 24;
  const rowHeight = 36;
  const breakRowHeight = 15;

  let y = gridTop;

  // Header band
  rect(ctx, gridLeft, y - headerHeight, gridWidth, headerHeight, { color: COLORS.navy });
  text(ctx, 'TIME SLOT', gridLeft + 8, y - headerHeight + 8, {
    size: 7.2,
    font: bold,
    color: COLORS.white,
    maxWidth: timeWidth - 14,
  });
  timetable.days.forEach((day, index) => {
    const x = gridLeft + timeWidth + index * dayWidth;
    text(ctx, day.toUpperCase(), x + 6, y - headerHeight + 8, {
      size: 7.6,
      font: bold,
      color: COLORS.white,
      maxWidth: dayWidth - 12,
      align: 'center',
    });
  });
  y -= headerHeight;

  timetable.periods.forEach((period, periodIndex) => {
    const height = period.isBreak ? breakRowHeight : rowHeight;

    // Time gutter
    rect(ctx, gridLeft, y - height, timeWidth, height, { color: COLORS.soft, border: COLORS.line, borderWidth: 0.5 });
    text(ctx, period.label.toUpperCase(), gridLeft + 8, y - (period.isBreak ? 12 : 16), {
      size: 7,
      font: bold,
      color: period.isBreak ? COLORS.muted : COLORS.navy,
      maxWidth: timeWidth - 16,
    });
    if (!period.isBreak) {
      text(ctx, period.time, gridLeft + 8, y - 27, {
        size: 6.2,
        font,
        color: COLORS.muted,
        maxWidth: timeWidth - 16,
      });
    }

    if (period.isBreak) {
      rect(ctx, gridLeft + timeWidth, y - height, gridWidth - timeWidth, height, {
        color: COLORS.primary,
        opacity: 0.07,
        border: COLORS.line,
        borderWidth: 0.5,
      });
      text(ctx, `${period.label} · ${period.time}`, gridLeft + timeWidth + 8, y - 12, {
        size: 6.6,
        font: bold,
        color: COLORS.muted,
        maxWidth: gridWidth - timeWidth - 16,
      });
      y -= height;
      return;
    }

    timetable.days.forEach((day, dayIndex) => {
      const x = gridLeft + timeWidth + dayIndex * dayWidth;
      const slot = timetable.grid[periodIndex]?.[dayIndex];

      rect(ctx, x, y - height, dayWidth, height, {
        color: dayIndex % 2 === 0 ? COLORS.white : COLORS.soft,
        opacity: 0.55,
        border: COLORS.line,
        borderWidth: 0.5,
      });

      if (!slot) {
        text(ctx, '—', x + dayWidth / 2 - 2, y - height / 2 - 2, {
          size: 8,
          font,
          color: COLORS.muted,
        });
        return;
      }

      text(ctx, fit(bold, slot.subject.toUpperCase(), 7, dayWidth - 12), x + 6, y - 14, {
        size: 8,
        font: bold,
        color: COLORS.navy,
        maxWidth: dayWidth - 12,
      });
      text(ctx, fit(font, slot.teacher, 5.8, dayWidth - 12), x + 6, y - 23, {
        size: 6.2,
        font,
        color: COLORS.muted,
        maxWidth: dayWidth - 12,
      });
      text(ctx, fit(font, slot.room, 5.4, dayWidth - 12), x + 6, y - 30, {
        size: 5.6,
        font,
        color: COLORS.primary,
        maxWidth: dayWidth - 12,
      });
    });

    y -= height;
  });

  // Outer frame
  page.drawRectangle({
    x: gridLeft,
    y,
    width: gridWidth,
    height: gridTop - y,
    borderColor: COLORS.line,
    borderWidth: 0.9,
  });

  ctx.cursorY = y - 22;

  // Subject load legend (5 across, wraps to a second row when needed)
  text(ctx, 'SUBJECT ALLOCATION', margin, ctx.cursorY, { size: 7, font: bold, color: COLORS.navy });
  ctx.cursorY -= 11;
  const legendColumns = 5;
  const legendWidth = gridWidth / legendColumns;
  timetable.subjectLoad.forEach((entry, index) => {
    const column = index % legendColumns;
    const row = Math.floor(index / legendColumns);
    const x = margin + column * legendWidth;
    const legendY = ctx.cursorY - row * 10;
    page.drawCircle({ x: x + 2.5, y: legendY + 2.2, size: 1.6, color: COLORS.primary });
    text(ctx, `${entry.subject}`, x + 9, legendY, {
      size: 6.4,
      font,
      color: COLORS.ink,
      maxWidth: legendWidth - 52,
    });
    text(ctx, `${entry.periods} periods`, x + legendWidth - 46, legendY, {
      size: 6.2,
      font: bold,
      color: COLORS.muted,
      maxWidth: 44,
      align: 'right',
    });
  });

  const legendRows = Math.ceil(timetable.subjectLoad.length / legendColumns);
  ctx.cursorY -= legendRows * 10 + 12;



  return finalize(ctx, options.saved ? 'Saved schedule - verify assignments and period times with the school' : 'Generated example only - not saved or checked for cross-class clashes');
}

export async function downloadTimetablePdf(timetable: Timetable, options: { saved?: boolean } = {}) {
  const bytes = await buildTimetablePdf(timetable, options);
  const name = `timetable-${timetable.className.replace(/\s+/g, '-').toLowerCase()}-${timetable.stream}.pdf`;
  downloadPdf(bytes, name);
  return bytes;
}

/**
 * How the whole school is actually staffed: which teacher takes which subject,
 * how many periods a week, and in how many streams.
 *
 * Read from the same `timetable/{Form}-{Stream}` documents the editor writes, so
 * the matrix cannot disagree with the grids printed after it.
 */
export interface MasterBookletInput {
  /** className -> stream -> slots, the shape `readSchedule` returns. */
  schedules: Array<{ className: string; stream: string; slots: Record<string, Slot> }>;
  term?: string;
}

interface TeacherLoad {
  teacher: string;
  subject: string;
  periods: number;
  streams: Set<string>;
}

function collectTeacherLoads(input: MasterBookletInput): TeacherLoad[] {
  const loads = new Map<string, TeacherLoad>();
  for (const schedule of input.schedules) {
    for (const slot of Object.values(schedule.slots)) {
      if (!slot?.teacher || !slot?.subject) continue;
      const key = `${slot.teacher.toLocaleLowerCase()}|${slot.subject.toLocaleLowerCase()}`;
      const entry = loads.get(key) ?? {
        teacher: slot.teacher,
        subject: slot.subject,
        periods: 0,
        streams: new Set<string>(),
      };
      entry.periods += 1;
      entry.streams.add(`${schedule.className} ${schedule.stream}`);
      loads.set(key, entry);
    }
  }
  // Heaviest load first, then alphabetical: the page reads as a staffing plan.
  return [...loads.values()].sort((a, b) =>
    b.periods - a.periods || a.teacher.localeCompare(b.teacher) || a.subject.localeCompare(b.subject)
  );
}

/** A fresh landscape page in the same document; `finalize` stamps every page. */
function newPage(ctx: BuildContext) {
  ctx.page = ctx.doc.addPage(A4_LANDSCAPE);
  ctx.pageNumber += 1;
  ctx.cursorY = ctx.height - ctx.margin;
}

/**
 * Whole-school master timetable booklet — A4 landscape, the same shape mobile
 * prints (v0.8.0, `buildWholeSchoolTimetablePdf`):
 *
 *   page 1  the school's staffing at a glance: stream count, active teachers,
 *           the week, then the SUBJECT TEACHER ALLOCATION MATRIX — every
 *           teacher/subject pair with its weekly periods and the streams it
 *           covers, which is what a head of school checks before approving.
 *   page 2+ one full-width grid per class and stream, in Form then stream order.
 *
 * Streams that were never edited are printed empty rather than omitted: an
 * empty grid is a finding ("Form 3 B has no timetable"), an absent page is not.
 */
export async function buildWholeSchoolTimetablePdf(
  input: MasterBookletInput,
  options: { saved?: boolean } = {}
): Promise<Uint8Array> {
  const classes = TIMETABLE_CLASSES;
  const streams = TIMETABLE_STREAMS;
  const term = input.term ?? 'Current schedule';
  const loads = collectTeacherLoads(input);
  const teachers = new Set(loads.map((entry) => entry.teacher.toLocaleLowerCase()));

  const ctx = await createDocument(
    {
      title: `Whole-school master timetable - ${classes[0]} to ${classes[classes.length - 1]}`,
      subject: 'Subject teacher allocation matrix and one grid per stream',
      reference: `TT-MASTER-${classes.length}x${streams.length}-${new Date().toISOString().slice(0, 10).replace(/-/g, '')}`,
      issuedBy: 'Academic office',
    },
    { size: A4_LANDSCAPE, margin: 40 }
  );

  const { margin, width, font, bold, page } = ctx;
  const gridWidth = width - margin * 2;

  // ── Page 1: overview + allocation matrix ──────────────────────────────────
  letterhead(
    ctx,
    options.saved ? 'Whole-school master timetable' : 'EXAMPLE master timetable - not an official schedule',
    `${classes[0]} - ${classes[classes.length - 1]} · Streams ${streams.join(', ')} · ${term}`
  );

  // Three headline figures, drawn as boxes so they read as a summary band.
  const figures = [
    { label: 'CLASSES & STREAMS', value: `${classes.length * streams.length} streams`, note: `${classes.join(', ')} (${streams.join('/')})` },
    { label: 'ACTIVE SUBJECT TEACHERS', value: `${teachers.size}`, note: `${loads.length} teacher/subject pairs` },
    { label: 'SCHOOL WEEK', value: `${DAYS.length} days`, note: `${PERIODS.filter((p) => !p.isBreak).length} teaching periods a day` },
  ];
  const figureWidth = (gridWidth - 16) / figures.length;
  const figureTop = ctx.cursorY;
  figures.forEach((figure, index) => {
    const x = margin + index * (figureWidth + 8);
    rect(ctx, x, figureTop - 44, figureWidth, 44, { color: COLORS.soft, border: COLORS.line, borderWidth: 0.5 });
    text(ctx, figure.label, x + 8, figureTop - 14, { size: 6.2, font: bold, color: COLORS.muted, maxWidth: figureWidth - 16 });
    text(ctx, figure.value, x + 8, figureTop - 28, { size: 14, font: bold, color: COLORS.navy, maxWidth: figureWidth - 16 });
    text(ctx, figure.note, x + 8, figureTop - 38, { size: 6, font, color: COLORS.muted, maxWidth: figureWidth - 16 });
  });
  ctx.cursorY = figureTop - 58;

  text(ctx, 'SUBJECT TEACHER ALLOCATION MATRIX (ALL STREAMS)', margin, ctx.cursorY, {
    size: 8,
    font: bold,
    color: COLORS.navy,
  });
  ctx.cursorY -= 14;

  table(
    ctx,
    [
      { key: 'teacher', header: 'Teacher', width: 2.2 },
      { key: 'subject', header: 'Subject', width: 1.4 },
      { key: 'periods', header: 'Periods / week', width: 1, align: 'right' },
      { key: 'streams', header: 'Streams covered', width: 3.4 },
    ],
    loads.map((entry) => ({
      teacher: entry.teacher,
      subject: entry.subject,
      periods: String(entry.periods),
      streams: [...entry.streams].sort().join(', ') || '-',
    })),
    { compact: true, zebra: true }
  );

  if (!loads.length) {
    text(ctx, 'No teacher has been allocated a period yet. The matrix fills in as each stream is timetabled.', margin, ctx.cursorY, {
      size: 7.4,
      font,
      color: COLORS.muted,
      maxWidth: gridWidth,
    });
    ctx.cursorY -= 16;
  }

  // ── Pages 2..N: one grid per class and stream ─────────────────────────────
  const byKey = new Map(input.schedules.map((entry) => [`${entry.className}|${entry.stream}`, entry.slots]));

  for (const className of classes) {
    for (const stream of streams) {
      newPage(ctx);
      letterhead(ctx, `${className} ${stream}`, `${term} · whole-school master booklet`);

      const slots = byKey.get(`${className}|${stream}`) ?? {};
      const gridTop = ctx.cursorY + 10;
      const gridLeft = margin;
      const timeWidth = 104;
      const dayWidth = (gridWidth - timeWidth) / DAYS.length;
      const headerHeight = 20;
      const rowHeight = Math.min(38, (gridTop - 120 - headerHeight) / PERIODS.length);
      const breakRowHeight = Math.min(14, rowHeight / 2);

      let y = gridTop;
      rect(ctx, gridLeft, y - headerHeight, gridWidth, headerHeight, { color: COLORS.navy });
      text(ctx, 'TIME SLOT', gridLeft + 8, y - headerHeight + 7, { size: 6.8, font: bold, color: COLORS.white, maxWidth: timeWidth - 14 });
      DAYS.forEach((day, index) => {
        text(ctx, day.toUpperCase(), gridLeft + timeWidth + index * dayWidth + 6, y - headerHeight + 7, {
          size: 7,
          font: bold,
          color: COLORS.white,
          maxWidth: dayWidth - 12,
          align: 'center',
        });
      });
      y -= headerHeight;

      PERIODS.forEach((period) => {
        const height = period.isBreak ? breakRowHeight : rowHeight;

        rect(ctx, gridLeft, y - height, timeWidth, height, { color: COLORS.soft, border: COLORS.line, borderWidth: 0.5 });
        text(ctx, period.label.toUpperCase(), gridLeft + 8, y - (period.isBreak ? 10 : 13), {
          size: 6.6,
          font: bold,
          color: period.isBreak ? COLORS.muted : COLORS.navy,
          maxWidth: timeWidth - 16,
        });
        if (!period.isBreak) {
          text(ctx, period.time, gridLeft + 8, y - 23, { size: 5.9, font, color: COLORS.muted, maxWidth: timeWidth - 16 });
        }

        if (period.isBreak) {
          rect(ctx, gridLeft + timeWidth, y - height, gridWidth - timeWidth, height, {
            color: COLORS.primary,
            opacity: 0.07,
            border: COLORS.line,
            borderWidth: 0.5,
          });
          text(ctx, `${period.label} · ${period.time}`, gridLeft + timeWidth + 8, y - 10, {
            size: 6.2,
            font: bold,
            color: COLORS.muted,
            maxWidth: gridWidth - timeWidth - 16,
          });
          y -= height;
          return;
        }

        DAYS.forEach((day, dayIndex) => {
          const x = gridLeft + timeWidth + dayIndex * dayWidth;
          const slot = slots[`${day.toLocaleLowerCase()}_${period.id}`];
          rect(ctx, x, y - height, dayWidth, height, {
            color: dayIndex % 2 === 0 ? COLORS.white : COLORS.soft,
            opacity: 0.55,
            border: COLORS.line,
            borderWidth: 0.5,
          });
          if (!slot) {
            text(ctx, '-', x + dayWidth / 2 - 2, y - height / 2 - 2, { size: 7, font, color: COLORS.muted });
            return;
          }
          text(ctx, fit(bold, slot.subject.toUpperCase(), 6.6, dayWidth - 12), x + 6, y - 12, {
            size: 7.4,
            font: bold,
            color: COLORS.navy,
            maxWidth: dayWidth - 12,
          });
          text(ctx, fit(font, slot.teacher, 5.6, dayWidth - 12), x + 6, y - 21, {
            size: 6,
            font,
            color: COLORS.muted,
            maxWidth: dayWidth - 12,
          });
          text(ctx, fit(font, slot.room, 5.2, dayWidth - 12), x + 6, y - 28, {
            size: 5.4,
            font,
            color: COLORS.primary,
            maxWidth: dayWidth - 12,
          });
        });

        y -= height;
      });

      ctx.page.drawRectangle({
        x: gridLeft,
        y,
        width: gridWidth,
        height: gridTop - y,
        borderColor: COLORS.line,
        borderWidth: 0.9,
      });
      ctx.cursorY = y - 18;

      // The line a head of school signs; the same three roles mobile prints.
      text(ctx, 'Class Teacher / Academic Master: ____________________     Head Master signature & stamp: ____________________', margin, ctx.cursorY, {
        size: 6.4,
        font,
        color: COLORS.muted,
        maxWidth: gridWidth,
      });
    }
  }

  void page;
  return finalize(
    ctx,
    options.saved
      ? 'Saved schedule - the allocation matrix is derived from the grids that follow'
      : 'Generated example only - not saved or checked for cross-class clashes'
  );
}

export async function downloadWholeSchoolTimetablePdf(input: MasterBookletInput, options: { saved?: boolean } = {}) {
  const bytes = await buildWholeSchoolTimetablePdf(input, options);
  downloadPdf(bytes, 'timetable-whole-school-master.pdf');
  return bytes;
}
