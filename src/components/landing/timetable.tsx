"use client"

/**
 * @fileOverview The index, set as a timetable.
 *
 * The concept is "one school day, on the timetable", so the module list is not
 * a list: it is a period sheet. Times run down the left in mono, the current row
 * is marked with a red pen rule, and on a fine pointer the row pulls the sheet's
 * own preview that follows the cursor, the one place imagery is allowed to
 * interrupt.
 *
 * Every period also names the document it produces and links to the file, so
 * the sheet is a table of what the school gets, not a feature index. The header
 * carries the count that is being worked through (01 / 06) and the red rule
 * under it fills as the sheet scrolls, which is the same reading as the clock
 * at the top of the page.
 */

import * as React from "react"
import Link from "next/link"
import { mediaMatches, useLandingMotion } from "./motion"
import { useLandingContent } from "./content-provider"

type Period = {
  time: string
  end: string
  title: string
  meta: string
  stat: string
  statLabel: string
  href: string
  /** The paper this period produces, and where a reader can open it. */
  document: string
  docHref: string
  image: string
  alt: string
}

const PERIODS: Period[] = [
  {
    time: "07:40",
    end: "08:20",
    title: "Attendance",
    meta: "Daily register · absence streaks · boarding split",
    stat: "90.1%",
    statLabel: "presence, all streams",
    href: "/dashboard/attendance",
    document: "Daily register",
    docHref: "/printables/attendance-register.pdf",
    image: "/landing/teacher-portrait.jpg",
    alt: "A teacher holding the morning's marked papers in the corridor",
  },
  {
    time: "08:20",
    end: "09:40",
    title: "Academics",
    meta: "NECTA matrices · divisions · class position",
    stat: "2,932",
    statLabel: "scores on record",
    href: "/dashboard/academics",
    document: "Class ranking",
    docHref: "/printables/class-ranking.pdf",
    image: "/landing/paper-stack.jpg",
    alt: "Marked papers and chalk on a green desk",
  },
  {
    time: "09:40",
    end: "11:00",
    title: "Finance",
    meta: "ClickPesa · Beem · bank · petty cash",
    stat: "TZS 61.0M",
    statLabel: "reconciled this term",
    href: "/dashboard/finance",
    document: "Fee statement",
    docHref: "/printables/fee-statement.pdf",
    image: "/landing/hands-ledger.jpg",
    alt: "Hands writing a payment into the fee ledger",
  },
  {
    time: "11:20",
    end: "12:40",
    title: "Timetable",
    meta: "5 days · 8 periods · 10 subjects",
    stat: "40",
    statLabel: "periods per class",
    href: "/dashboard/timetable",
    document: "Timetable sheet",
    docHref: "/printables/timetable.pdf",
    image: "/landing/school-facade.jpg",
    alt: "The school's arched veranda in morning light",
  },
  {
    time: "14:00",
    end: "15:20",
    title: "Documents",
    meta: "Vector PDF · DOCX · no screenshots",
    stat: "10",
    statLabel: "report types generated",
    href: "/dashboard/reports",
    document: "Report card",
    docHref: "/printables/report-card.pdf",
    image: "/landing/paper-stack.jpg",
    alt: "Stack of printed reports ready for signature",
  },
  {
    time: "16:05",
    end: "16:30",
    title: "Compliance",
    meta: "PDPA 2022 · role scopes · records",
    stat: "4",
    statLabel: "role scopes enforced",
    href: "/dashboard/settings",
    document: "Security statement",
    docHref: "/legal/security",
    image: "/landing/school-facade.jpg",
    alt: "The school's arched veranda in the afternoon light",
  },
]

/**
 * The paper, in miniature.
 *
 * A preview that is a photograph of a document is a lie: it cannot be read, so
 * it cannot prove anything. This draws the page instead, in hairlines and rules,
 * and the variant decides which document it is — a register with ticked rows, a
 * ranked table, a receipt with a total, a timetable grid, a grade matrix, a
 * policy page. It is `aria-hidden`: the row's link text already names the file.
 */
function SheetPreview({ kind, index }: { kind: number; index: number }) {
  const rows = React.useMemo(() => Array.from({ length: 9 }, (_, i) => i), [])
  return (
    <span className="sd-sheet-mini" data-kind={kind} aria-hidden>
      <span className="sd-sheet-mini-head">
        <i />
        <i />
      </span>
      <span className="sd-sheet-mini-body">
        {rows.map((row) => (
          <span key={row} className="sd-sheet-mini-line" data-row={row}>
            <i />
            <i />
          </span>
        ))}
      </span>
      <span className="sd-sheet-mini-foot" />
      <span className="sd-sheet-mini-no">{String(index + 1).padStart(2, "0")}</span>
    </span>
  )
}

export function Timetable({ periods = PERIODS }: { periods?: Period[] }) {
  const { on } = useLandingMotion()
  const content = useLandingContent()
  const imageFor = (src: string) => {
    const slot = ({
      "/landing/teacher-portrait.jpg": "teacherPortrait",
      "/landing/paper-stack.jpg": "paperStack",
      "/landing/hands-ledger.jpg": "handsLedger",
      "/landing/school-facade.jpg": "schoolFacade",
    } as const)[src as "/landing/teacher-portrait.jpg"]
    return slot ? content.images[slot] : undefined
  }
  const rows = periods.map((period) => {
    const image = imageFor(period.image)
    return image ? { ...period, image: image.src, alt: image.alt } : period
  })
  const [active, setActive] = React.useState<number | null>(null)
  const listRef = React.useRef<HTMLDivElement | null>(null)
  const previewRef = React.useRef<HTMLDivElement | null>(null)
  const sheetRef = React.useRef<HTMLDivElement | null>(null)
  const [progress, setProgress] = React.useState(0)

  /**
   * The sheet works itself out as it is read: the counter at the head names the
   * period under the reading line, and the rule under the header fills with the
   * scroll. One scroll listener, throttled to a frame, no layout reads inside
   * the loop beyond the rows' own heights.
   */
  React.useEffect(() => {
    const sheet = sheetRef.current
    if (!sheet) return
    let frame = 0
    const update = () => {
      frame = 0
      const rect = sheet.getBoundingClientRect()
      const view = window.innerHeight
      // Before the browser has laid the sheet out (first paint, a print pass,
      // the smoke harness), there is nothing to measure: stay on period one.
      if (rect.height === 0) {
        setProgress(0)
        return
      }
      // 0 when the sheet's head reaches the reading line, 1 when its last row
      // passes it. Clamped so the counter never runs past the sixth period.
      const span = Math.max(rect.height - view * 0.4, 1)
      const travelled = view * 0.45 - rect.top
      setProgress(Math.min(1, Math.max(0, travelled / span)))
    }
    const onScroll = () => {
      if (frame) return
      frame = requestAnimationFrame(update)
    }
    update()
    window.addEventListener("scroll", onScroll, { passive: true })
    window.addEventListener("resize", onScroll)
    return () => {
      if (frame) cancelAnimationFrame(frame)
      window.removeEventListener("scroll", onScroll)
      window.removeEventListener("resize", onScroll)
    }
  }, [])

  const step = progress * rows.length
  const reading = Math.min(rows.length - 1, Math.floor(step))

  React.useEffect(() => {
    if (!on) return
    const list = listRef.current
    const preview = previewRef.current
    if (!list || !preview) return
    if (!mediaMatches("(pointer: fine)")) return

    let x = 0
    let y = 0
    let tx = 0
    let ty = 0
    let raf = 0

    const onMove = (event: PointerEvent) => {
      const rect = list.getBoundingClientRect()
      tx = event.clientX - rect.left
      ty = event.clientY - rect.top
    }
    const tick = () => {
      x += (tx - x) * 0.16
      y += (ty - y) * 0.16
      preview.style.transform = `translate3d(${x.toFixed(1)}px, ${y.toFixed(1)}px, 0) translate(-50%, -50%)`
      raf = requestAnimationFrame(tick)
    }
    list.addEventListener("pointermove", onMove)
    raf = requestAnimationFrame(tick)
    return () => {
      list.removeEventListener("pointermove", onMove)
      cancelAnimationFrame(raf)
    }
  }, [on])

  const shown = reading

  return (
    <div className="sd-table" ref={sheetRef}>
      <div className="sd-sheet-head">
        <span className="sd-sheet-count" aria-hidden>
          <b>{String(shown + 1).padStart(2, "0")}</b>
          <i>/ {String(rows.length).padStart(2, "0")}</i>
        </span>
        <span className="sd-sheet-title" aria-hidden>
          {rows[shown].document}
          <i>{rows[shown].title}</i>
        </span>
        <span className="sd-sheet-rule" aria-hidden>
          <i style={{ transform: `scaleX(${progress.toFixed(4)})` }} />
        </span>
      </div>
      <div className="sd-table-head" aria-hidden>
        <span>Time</span>
        <span>Period</span>
        <span>What it keeps</span>
        <span>What it prints</span>
        <span>Today</span>
      </div>

      <div className="sd-table-rows" ref={listRef} onPointerLeave={() => setActive(null)}>
        {rows.map((period, index) => (
          <div
            key={period.time}
            className="sd-row"
            data-active={active === index ? "true" : "false"}
            data-reading={reading === index ? "true" : "false"}
            onPointerEnter={() => setActive(index)}
            onPointerLeave={() => setActive((current) => (current === index ? null : current))}
          >
            <Link
              href={period.href}
              className="sd-row-link"
              onFocus={() => setActive(index)}
              onBlur={() => setActive(null)}
              aria-label={`${period.title}: ${period.meta}. Opens the ${period.title.toLowerCase()} module.`}
            >
              <span className="sd-row-time">
                <b>{period.time}</b>
                <i>{period.end}</i>
              </span>
              <span className="sd-row-title">
                <span className="sd-row-index">0{index + 1}</span>
                {period.title}
              </span>
              <span className="sd-row-meta">{period.meta}</span>
            </Link>

            <span className="sd-row-doc">
              <span className="sd-row-doc-name">{period.document}</span>
              <a
                className="sd-row-doc-open"
                href={period.docHref}
                target="_blank"
                rel="noreferrer"
                aria-label={`Open the ${period.document.toLowerCase()} for ${period.title}`}
              >
                Open <span aria-hidden>↗</span>
              </a>
            </span>

            <span className="sd-row-stat">
              {period.stat}
              <i>{period.statLabel}</i>
            </span>

            <span className="sd-row-stack" aria-hidden>
              <SheetPreview kind={index} index={index} />
              <SheetPreview kind={index} index={index} />
            </span>

            <span className="sd-row-pen" aria-hidden />
          </div>
        ))}
      </div>

      <div className="sd-table-preview" ref={previewRef} aria-hidden data-on={active !== null ? "true" : "false"}>
        {active !== null ? <SheetPreview kind={active} index={active} /> : null}
        <span className="sd-table-preview-tag">
          {active !== null ? `${rows[active].time} · ${rows[active].document}` : ""}
        </span>
      </div>
    </div>
  )
}
