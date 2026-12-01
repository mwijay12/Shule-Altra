"use client"

/**
 * @fileOverview The quote, answered on the page rather than by a salesperson.
 *
 * Five questions, one figure, and a reference a school can quote back. The
 * figure is built from the demo ledger (`@/lib/landing/quote`), so the page
 * cannot print a price the product would not charge, and every line says
 * whether it is a published figure or an example.
 *
 * The quote is also a printable document: `window.print()` and a small print
 * sheet strip the page to the reference, the lines and the total. Nothing is
 * posted anywhere, and the panel says so, because a form that silently emails
 * a stranger is the one thing a head teacher will not forgive.
 */

import * as React from "react"
import { formatQuoteTZS, buildQuote, LEVELS, PLANS, QUOTE_FAQ, type LevelId } from "@/lib/landing/quote"

const CAMPUSES = [1, 2, 3]

function Stepper({
  label,
  hint,
  value,
  min,
  max,
  step = 1,
  onChange,
}: {
  label: string
  hint: string
  value: number
  min: number
  max: number
  step?: number
  onChange: (next: number) => void
}) {
  const id = React.useId()
  const set = (next: number) => onChange(Math.min(max, Math.max(min, next)))
  return (
    <div className="sd-quote-field">
      <label htmlFor={id} className="sd-quote-label">
        {label}
        <span className="sd-quote-hint">{hint}</span>
      </label>
      <div className="sd-quote-stepper">
        <button
          type="button"
          className="sd-quote-step"
          aria-label={`Fewer ${label.toLowerCase()}`}
          onClick={() => set(value - step)}
          disabled={value <= min}
        >
          <span aria-hidden>−</span>
        </button>
        <input
          id={id}
          className="sd-quote-input"
          type="number"
          inputMode="numeric"
          min={min}
          max={max}
          step={step}
          value={value}
          onChange={(event) => set(Number(event.target.value))}
        />
        <button
          type="button"
          className="sd-quote-step"
          aria-label={`More ${label.toLowerCase()}`}
          onClick={() => set(value + step)}
          disabled={value >= max}
        >
          <span aria-hidden>+</span>
        </button>
      </div>
    </div>
  )
}

export function QuoteSurface() {
  const [level, setLevel] = React.useState<LevelId>("olevel")
  const [learners, setLearners] = React.useState(420)
  const [campuses, setCampuses] = React.useState(1)

  const quote = React.useMemo(() => buildQuote({ level, learners, campuses }), [level, learners, campuses])
  const levelRow = LEVELS.find((row) => row.id === level)!
  const unpublished = quote.lines.some((line) => !line.published) || quote.fees.some((line) => !line.published)

  const handlePrint = () => {
    if (typeof window !== "undefined") window.print()
  }

  return (
    <section className="sd-quote" id="quote" aria-labelledby="quote-title" data-period="15:20 · The office">
      <header className="sd-quote-head">
        <span className="sd-label">15:20 · the office</span>
        <h2 className="sd-h2" id="quote-title">
          Five questions, and a year in <em className="sd-serif">writing</em>.
        </h2>
        <p className="sd-quote-lede">
          The figure is built from the fee ledger the demo school prints its receipts from, not from
          a rate card. Change the roll and the campuses, and the reference changes with them.
        </p>
      </header>

      <div className="sd-quote-grid">
        <form
          className="sd-quote-form"
          onSubmit={(event) => {
            event.preventDefault()
            handlePrint()
          }}
        >
          <fieldset className="sd-quote-set">
            <legend className="sd-quote-legend">
              <span className="sd-quote-index">1</span> Which levels?
            </legend>
            <div className="sd-quote-levels" role="radiogroup" aria-label="School levels">
              {LEVELS.map((row) => (
                <label
                  key={row.id}
                  className="sd-quote-level"
                  data-active={row.id === level ? "true" : "false"}
                  data-quotable={row.quotable ? "true" : "false"}
                >
                  <input
                    type="radio"
                    name="quote-level"
                    value={row.id}
                    checked={row.id === level}
                    onChange={() => setLevel(row.id)}
                  />
                  <span className="sd-quote-level-name">{row.label}</span>
                  <span className="sd-quote-level-classes">{row.classes}</span>
                  {!row.quotable && <span className="sd-quote-level-flag">Not yet</span>}
                </label>
              ))}
            </div>
          </fieldset>

          <fieldset className="sd-quote-set">
            <legend className="sd-quote-legend">
              <span className="sd-quote-index">2</span> How many learners?
            </legend>
            <Stepper
              label={level === "college" ? "Students" : "Learners"}
              hint="On the roll, all classes"
              value={learners}
              min={20}
              max={3000}
              step={10}
              onChange={setLearners}
            />
            <p className="sd-quote-aside">
              {quote.plan.name} is the plan for {quote.plan.role.toLowerCase()}: {LEVELS.find((row) => row.id === level)!.classes}.
            </p>
          </fieldset>

          <fieldset className="sd-quote-set">
            <legend className="sd-quote-legend">
              <span className="sd-quote-index">3</span> How many campuses?
            </legend>
            <div className="sd-quote-chips" role="radiogroup" aria-label="Campuses">
              {CAMPUSES.map((count) => (
                <label key={count} className="sd-quote-chip" data-active={count === campuses ? "true" : "false"}>
                  <input
                    type="radio"
                    name="quote-campus"
                    value={count}
                    checked={count === campuses}
                    onChange={() => setCampuses(count)}
                  />
                  <span>{count === 1 ? "One campus" : `${count} campuses`}</span>
                </label>
              ))}
            </div>
          </fieldset>

          <button type="submit" className="sd-cta sd-quote-submit">
            <span className="sd-cta-fill" aria-hidden />
            <span className="sd-cta-label">
              Print the quote <span aria-hidden>↗</span>
            </span>
          </button>
          <p className="sd-quote-aside">
            Nothing is sent anywhere. This page builds the quote in your browser; printing it, or
            saving it as a PDF, is the whole hand-over.
          </p>
        </form>

        <div className="sd-quote-sheet" id="sd-quote-sheet">
          <div className="sd-quote-sheet-head">
            <span className="sd-quote-sheet-title">Quotation</span>
            <span className="sd-quote-sheet-ref" aria-live="polite">
              {quote.number}
            </span>
          </div>

          <dl className="sd-quote-sheet-meta">
            <div>
              <dt>School</dt>
              <dd>Your school · {levelRow.label}, {learners.toLocaleString("en-US")} learners</dd>
            </div>
            <div>
              <dt>Plan</dt>
              <dd>
                {quote.plan.name} · {quote.plan.role}
              </dd>
            </div>
            <div>
              <dt>Term</dt>
              <dd>January to December · three terms</dd>
            </div>
          </dl>

          <table className="sd-quote-lines">
            <caption className="sr-only">
              What the school pays Shule Altra for one year, with the school's own fees shown beside it
            </caption>
            <thead>
              <tr>
                <th scope="col">Line</th>
                <th scope="col">Per year</th>
              </tr>
            </thead>
            <tbody>
              {quote.lines.map((line) => (
                <tr key={line.key}>
                  <th scope="row">
                    {line.label}
                    <span className="sd-quote-line-detail">{line.detail}</span>
                    {!line.published && <span className="sd-quote-line-flag">Example rate</span>}
                  </th>
                  <td className="sd-quote-num">{formatQuoteTZS(line.amount)}</td>
                </tr>
              ))}
            </tbody>
            <tfoot>
              <tr>
                <th scope="row">Shule Altra, one year</th>
                <td className="sd-quote-num sd-quote-total">{formatQuoteTZS(quote.total)}</td>
              </tr>
            </tfoot>
          </table>

          <div className="sd-quote-context">
            <span className="sd-quote-context-title">The school's own ledger, at this roll</span>
            <dl>
              {quote.fees.map((line) => (
                <div key={line.label}>
                  <dt>
                    {line.label}
                    <span>{line.detail}</span>
                    {!line.published && <em>Example rate</em>}
                  </dt>
                  <dd className="sd-quote-num">{formatQuoteTZS(line.amount)}</dd>
                </div>
              ))}
            </dl>
            <p>
              Shown for context. School fees are collected by the school, not by us, so they are never
              added to the line above.
            </p>
          </div>

          <div className="sd-quote-sheet-foot">
            <span>Per term · {formatQuoteTZS(quote.perTerm)}</span>
            <span>{quote.input.learners.toLocaleString("en-US")} learners</span>
            <span>{quote.input.campuses === 1 ? "One campus" : `${quote.input.campuses} campuses`}</span>
          </div>

          {!quote.enrollable && (
            <p className="sd-quote-warn">
              {levelRow.label} classes are not in the school class list yet. This quote shows what the year
              would cost; a school on this level cannot be enrolled today, and the scope table above says so.
            </p>
          )}

          <p className="sd-quote-sheet-note">
            {unpublished
              ? "Example rates are marked on their lines. School fees are the school's own figures; the platform fee is an example until the studio sets its rate."
              : "Every figure here comes from the school's fee ledger."}
          </p>
        </div>
      </div>

      <div className="sd-quote-faq">
        <h3 className="sd-quote-faq-title">The five questions that come next</h3>
        <dl>
          {QUOTE_FAQ.map((item) => (
            <div key={item.q}>
              <dt>{item.q}</dt>
              <dd>{item.a}</dd>
            </div>
          ))}
        </dl>
      </div>

      <p className="sd-quote-plans">
        {PLANS.map((plan) => (
          <span key={plan.id} className="sd-quote-plan" data-active={plan.id === quote.plan.id ? "true" : "false"}>
            <b>{plan.name}</b>
            <span>{plan.includes.join(" · ")}</span>
          </span>
        ))}
      </p>
      <p className="sd-quote-aside sd-quote-plans-note">
        Same product on every plan. Nothing is held back for a bigger plan: a young school gets the
        same register, ledger and documents as a three-campus one, and pays for the learners it has.
      </p>
    </section>
  )
}
