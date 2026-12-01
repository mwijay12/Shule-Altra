/**
 * @fileOverview What this school actually covers, class by class.
 *
 * The homepage says "O-Level · Form 1–4" in three places and nothing else, so a
 * head teacher running a combined school cannot tell whether we are for them.
 * This table answers that without a sales call: every class, every subject
 * band, and the national examination each one leads to, with the grades it is
 * computed from.
 *
 * It reads the grading engines themselves rather than restating them, so the
 * table cannot drift from the arithmetic that prints a report card. Where an
 * engine does not exist yet (A-Level), the row says so in amber instead of
 * borrowing another level's scale.
 */

import * as React from "react"
import {
  calculateAcseeGrade,
  calculateCseeGrade,
  calculateFtnaResult,
  calculatePsleGrade,
  type GradeResult,
} from "@/lib/necta-logic"

type Coverage = "graded" | "engine" | "not-yet"

type Row = {
  level: string
  classes: string
  exam: string
  /** One band per grade, read out of the engine. */
  bands?: Array<{ grade: string; range: string }>
  coverage: Coverage
  note: string
}

/** Turns a grading function into bands by probing it at every boundary. */
function bandsFrom(score: (value: number) => GradeResult): Array<{ grade: string; range: string }> {
  const bands: Array<{ grade: string; range: string }> = []
  let from = 0
  let current = score(0).grade
  for (let value = 1; value <= 100; value += 1) {
    const grade = score(value).grade
    if (grade === current) continue
    bands.push({ grade: current, range: `${from}-${value - 1}` })
    from = value
    current = grade
  }
  bands.push({ grade: current, range: `${from}-100` })
  return bands
}

const CSEE = bandsFrom(calculateCseeGrade)
const PSLE = bandsFrom(calculatePsleGrade)
const ACSEE = bandsFrom(calculateAcseeGrade)

/** FTNA is pass or remedial, read from the engine's own threshold. */
const FTNA_NOTE = (() => {
  const failed = [{ subject: "A", score: 29, grade: "D", points: 4 }]
  const passed = [{ subject: "A", score: 30, grade: "D", points: 4 }]
  const below = calculateFtnaResult(failed).passed
  const at = calculateFtnaResult(passed).passed
  return `Proceed from 30 in every subject, remedial when more than two fall short (${below ? "fails at 29" : "29 short"}, ${at ? "30 passes" : "30 short"})`
})()

export const COVERAGE_ROWS: Row[] = [
  {
    level: "O-Level",
    classes: "Form 1–4",
    exam: "FTNA · Form 2, CSEE · Form 4",
    bands: CSEE,
    coverage: "graded",
    note: `Grades, points and best-seven divisions computed. ${FTNA_NOTE}.`,
  },
  {
    level: "Primary",
    classes: "Standard 5–7",
    exam: "PSLE · Standard 7",
    bands: PSLE,
    coverage: "engine",
    note: "PSLE bands are computed, but the class list is O-Level only, so a primary class cannot be enrolled today.",
  },
  {
    level: "A-Level",
    classes: "Form 5–6",
    exam: "ACSEE · Form 6",
    bands: ACSEE,
    coverage: "engine",
    note: "ACSEE bands computed here. A-Level classes are not yet in the class list, so no school can enrol into them today.",
  },
  {
    level: "Nursery & pre-primary",
    classes: "Baby class, pre-primary",
    exam: "None",
    coverage: "not-yet",
    note: "Not implemented. The landing page does not claim it, and neither does this row.",
  },
]

const COVERAGE_LABEL: Record<Coverage, string> = {
  graded: "Graded",
  engine: "Scale only",
  "not-yet": "Not yet",
}

function CoverageMark({ coverage }: { coverage: Coverage }) {
  return (
    <span className="sd-coverage-flag" data-coverage={coverage}>
      {COVERAGE_LABEL[coverage]}
    </span>
  )
}

export function CoverageMatrix() {
  return (
    <section className="sd-coverage" id="coverage" aria-labelledby="coverage-title">
      <header className="sd-coverage-head">
        <span className="sd-label">Scope</span>
        <h2 className="sd-h2" id="coverage-title">
          Every class we take, and the exam it leads to.
        </h2>
        <p className="sd-coverage-lede">
          The bands come from the grading engine that prints the report card, not from a brochure, so
          a class is only marked graded when a report card can actually be issued for it.
        </p>
      </header>

      <div className="sd-coverage-scroll" tabIndex={0} role="region" aria-labelledby="coverage-title">
        <table className="sd-coverage-table">
          <caption className="sr-only">
            Classes covered, the national examination each leads to, and how far that level is built
          </caption>
          <thead>
            <tr>
              <th scope="col">Level</th>
              <th scope="col">Classes</th>
              <th scope="col">National exam</th>
              <th scope="col">Grade bands</th>
              <th scope="col">Status</th>
            </tr>
          </thead>
          <tbody>
            {COVERAGE_ROWS.map((row) => (
              <tr key={row.level} data-coverage={row.coverage}>
                <th scope="row">{row.level}</th>
                <td className="sd-coverage-classes">{row.classes}</td>
                <td>{row.exam}</td>
                <td>
                  {row.bands ? (
                    <span className="sd-coverage-bands">
                      {row.bands.map((band) => (
                        <span key={band.grade} className="sd-coverage-band">
                          <b>{band.grade}</b>
                          {band.range}
                        </span>
                      ))}
                    </span>
                  ) : (
                    <span className="sd-coverage-none">No scale</span>
                  )}
                </td>
                <td>
                  <CoverageMark coverage={row.coverage} />
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>

      <ul className="sd-coverage-notes">
        {COVERAGE_ROWS.map((row) => (
          <li key={row.level} data-coverage={row.coverage}>
            <span className="sd-coverage-note-level">{row.level}</span>
            <span>{row.note}</span>
          </li>
        ))}
      </ul>
    </section>
  )
}
