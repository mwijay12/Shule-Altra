"use client"

/**
 * @fileOverview The evidence under each beat of the day.
 *
 * The story used to prove itself with pills: "900 entries this term",
 * "140 movements reconciled". Those are claims about the product, and a reader
 * has no way to check them. What a school actually holds up is a document, so
 * each beat now carries the artefact it produces: the register sheet, the marks
 * matrix, the receipt. Same sample data, printed plainly, on the same hairlines
 * as the rest of the page.
 *
 * These are illustrations of a workflow with fictional pupils, not live data.
 * The caption inside each one says so, and `sd-artefact-note` is read by the
 * landing smoke so the wording cannot quietly drift.
 */

import * as React from "react"

/** One fictional class, reused by the register and the marks matrix. */
const PUPILS = [
  { initials: "AJ", name: "Amina Juma", mark: "present" },
  { initials: "BM", name: "Baraka Mollel", mark: "present" },
  { initials: "DM", name: "Daudi Mushi", mark: "absent" },
  { initials: "EM", name: "Elia Massawe", mark: "present" },
  { initials: "FA", name: "Fatuma Ally", mark: "late" },
] as const

const MARK_LABEL: Record<string, string> = {
  present: "Present",
  absent: "Absent",
  late: "Late",
}

/** The line every artefact carries, so an illustration never reads as a record. */
export const ARTEFACT_NOTE = "Sample data · fictional pupils"

function Panel({
  title,
  meta,
  children,
  footer,
}: {
  title: string
  meta: string
  children: React.ReactNode
  footer?: React.ReactNode
}) {
  return (
    <div className="sd-artefact">
      <div className="sd-artefact-head">
        <span className="sd-artefact-title">{title}</span>
        <span className="sd-artefact-meta">{meta}</span>
      </div>
      {children}
      <div className="sd-artefact-foot">
        {footer ? <span>{footer}</span> : <span />}
        <span className="sd-artefact-note">{ARTEFACT_NOTE}</span>
      </div>
    </div>
  )
}

/** 07:40 · the register, marked on the teacher's phone before first lesson. */
export function RegisterArtefact() {
  return (
    <Panel title="Form 2B · Register" meta="Mon 17 Nov · 07:41">
      <table className="sd-artefact-table">
        <caption className="sr-only">Morning register for Form 2B, sample data</caption>
        <thead>
          <tr>
            <th scope="col">Pupil</th>
            <th scope="col">Mark</th>
          </tr>
        </thead>
        <tbody>
          {PUPILS.map((pupil) => (
            <tr key={pupil.name}>
              <th scope="row">
                <span className="sd-artefact-initials" aria-hidden>
                  {pupil.initials}
                </span>
                {pupil.name}
              </th>
              <td>
                <span className="sd-artefact-mark" data-mark={pupil.mark}>
                  {MARK_LABEL[pupil.mark]}
                </span>
              </td>
            </tr>
          ))}
        </tbody>
      </table>
      <p className="sd-artefact-line">
        <span className="sd-artefact-key">Absent</span>
        <span className="sd-artefact-value">1 of 5 · SMS queued to the guardian</span>
      </p>
    </Panel>
  )
}

/** 11:20 · one score, read four ways: grade, points, position, division. */
export function MarksArtefact() {
  const rows = [
    { subject: "Civics", score: 78, grade: "A", points: 1 },
    { subject: "Kiswahili", score: 81, grade: "A", points: 1 },
    { subject: "Biology", score: 77, grade: "A", points: 1 },
    { subject: "Geography", score: 74, grade: "B", points: 2 },
    { subject: "English", score: 72, grade: "B", points: 2 },
    { subject: "Basic Mathematics", score: 66, grade: "B", points: 2 },
    { subject: "Chemistry", score: 70, grade: "B", points: 2 },
  ]
  const points = rows.reduce((sum, row) => sum + row.points, 0)
  return (
    <Panel title="Neema Lyimo · Form 4A" meta="Term II · best seven subjects">
      <table className="sd-artefact-table sd-artefact-marks">
        <caption className="sr-only">Examination marks and grade points, sample data</caption>
        <thead>
          <tr>
            <th scope="col">Subject</th>
            <th scope="col">Score</th>
            <th scope="col">Grade</th>
            <th scope="col">Points</th>
          </tr>
        </thead>
        <tbody>
          {rows.map((row) => (
            <tr key={row.subject}>
              <th scope="row">{row.subject}</th>
              <td className="sd-artefact-num">{row.score}</td>
              <td>{row.grade}</td>
              <td className="sd-artefact-num">{row.points}</td>
            </tr>
          ))}
        </tbody>
        <tfoot>
          <tr>
            <th scope="row">Division I</th>
            <td colSpan={2}>Points</td>
            <td className="sd-artefact-num">{points}</td>
          </tr>
        </tfoot>
      </table>
      <p className="sd-artefact-line">
        <span className="sd-artefact-key">Position</span>
        <span className="sd-artefact-value">4 of 40 · class average 71.8</span>
      </p>
    </Panel>
  )
}

/** 16:05 · the receipt the parent is handed, and the balance it closes. */
export function ReceiptArtefact() {
  return (
    <Panel title="Official receipt" meta="RCT-02841 · 16:05">
      <dl className="sd-artefact-rows">
        <div>
          <dt>Pupil</dt>
          <dd>Amina Juma · Form 2B</dd>
        </div>
        <div>
          <dt>Term I fees</dt>
          <dd className="sd-artefact-num">TZS 450,000</dd>
        </div>
        <div>
          <dt>Paid by</dt>
          <dd>Mobile money</dd>
        </div>
        <div className="sd-artefact-total">
          <dt>Balance</dt>
          <dd className="sd-artefact-num">TZS 0</dd>
        </div>
      </dl>
      <p className="sd-artefact-line">
        <span className="sd-artefact-key">Today</span>
        <span className="sd-artefact-value">TZS 1,400,000 captured · 140 movements reconciled</span>
      </p>
    </Panel>
  )
}
