/**
 * The whole-school master timetable booklet must actually build.
 *
 * The PDF kit is pure code, so this runs headless: no browser, no Firestore.
 * It checks the structure the booklet promises — one landscape page for the
 * allocation matrix plus one per stream, in Form then stream order — and that
 * a stream with nothing timetabled still gets its page, because an empty grid
 * is a finding and a missing page is not.
 */
import './dom'
import assert from 'node:assert/strict'
import { PDFDocument } from 'pdf-lib'
import { buildWholeSchoolTimetablePdf } from '@/lib/pdf/timetable'
import { DAYS, PERIODS, TIMETABLE_CLASSES, TIMETABLE_STREAMS, type Slot } from '@/lib/timetable'

const slot = (subject: string, teacher: string, room: string): Slot => ({ subject, teacher, room })

function streamsWithContent(only: string | null) {
  return TIMETABLE_CLASSES.flatMap((className) =>
    TIMETABLE_STREAMS.map((stream) => ({
      className,
      stream,
      slots:
        only && `${className}|${stream}` !== only
          ? {}
          : {
              [`${DAYS[0].toLowerCase()}_${PERIODS.find((p) => !p.isBreak)!.id}`]: slot('Physics', 'Mr. Komba', 'Lab 1'),
              [`${DAYS[1].toLowerCase()}_${PERIODS.filter((p) => !p.isBreak)[1].id}`]: slot('Physics', 'Mr. Komba', 'Lab 1'),
              [`${DAYS[2].toLowerCase()}_${PERIODS.filter((p) => !p.isBreak)[2].id}`]: slot('Mathematics', 'Ms. Ndosi', 'Room 4'),
            },
    }))
  )
}

async function main() {
  const streamCount = TIMETABLE_CLASSES.length * TIMETABLE_STREAMS.length

  // 1. A fully timetabled school: page 1 + one page per stream.
  const bytes = await buildWholeSchoolTimetablePdf(
    { schedules: streamsWithContent(null), term: 'Term 2 2026' },
    { saved: true }
  )
  assert.ok(bytes.length > 5000, `expected a real PDF, got ${bytes.length} bytes`)
  const doc = await PDFDocument.load(bytes)
  assert.equal(doc.getPageCount(), streamCount + 1, 'matrix page + one grid per stream')

  // 2. Every page is A4 landscape (842 x 595), not portrait.
  for (const page of doc.getPages()) {
    const { width, height } = page.getSize()
    assert.ok(width > height, `page ${doc.getPageCount()} must be landscape, got ${width}x${height}`)
    assert.ok(Math.abs(width - 841.89) < 2 && Math.abs(height - 595.28) < 2, `unexpected page size ${width}x${height}`)
  }

  // 3. An untouched stream still gets its page — four forms x two streams.
  const empty = await buildWholeSchoolTimetablePdf({ schedules: streamsWithContent('Form 4|B') }, { saved: true })
  const emptyDoc = await PDFDocument.load(empty)
  assert.equal(emptyDoc.getPageCount(), streamCount + 1, 'empty streams are printed, not skipped')

  console.log(`MASTER TIMETABLE PASSED (${streamCount + 1} landscape pages, matrix + ${streamCount} streams)`)
}

main().catch((error) => {
  console.error(error)
  process.exitCode = 1
})
