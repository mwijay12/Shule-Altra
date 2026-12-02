/**
 * The physical TIE book register must read the same documents mobile writes.
 *
 * Everything here is pure: the documents come in as plain maps, exactly as
 * Firestore hands them over, and the shelf, the ledger, the clearance fine and
 * the totals come out. No emulator, no browser — the smoke run just proves the
 * reader agrees with `mobile/shule_altra/lib/data/demo_school_store.dart`.
 */
import assert from 'node:assert/strict'
import {
  bookFromDocument,
  loanFromDocument,
  buildShelf,
  filterShelf,
  filterLoans,
  libraryTotals,
  liveLoansFor,
  unpaidBookFinesFor,
} from '@/lib/library/loans'

// A document as mobile writes it: created/updated are Firestore Timestamps,
// which arrive with toDate() rather than as a Date.
const stamp = (iso: string) => ({ toDate: () => new Date(iso) })

const bookDocs: Array<[string, Record<string, unknown>]> = [
  [
    'tie-bio-f4',
    {
      title: 'TIE Biology Form 4',
      subject: 'Biology',
      formLevel: 'Form 4',
      code: 'tie-bio-f4',
      shelf: 'b2',
      totalCopies: 30,
      replacementCostTzs: 20000,
      registeredByUid: 'u-teacher',
      createdAt: stamp('2026-02-01T08:00:00Z'),
      updatedAt: stamp('2026-02-01T08:00:00Z'),
    },
  ],
  [
    'tie-chem-f3',
    {
      title: 'TIE Chemistry Form 3',
      subject: 'Chemistry',
      formLevel: 'Form 3',
      code: 'TIE-CHEM-F3',
      shelf: 'B4',
      totalCopies: 12,
      replacementCostTzs: 18000,
      registeredByUid: 'u-teacher',
      createdAt: stamp('2026-02-02T08:00:00Z'),
      updatedAt: stamp('2026-02-02T08:00:00Z'),
    },
  ],
]

const loanDocs: Array<[string, Record<string, unknown>]> = [
  [
    'tie-bio-f4__TIE-BIO-F4-01',
    {
      bookId: 'tie-bio-f4',
      bookTitle: 'TIE Biology Form 4',
      copyCode: 'TIE-BIO-F4-01',
      learnerId: 'ALT-2026-001',
      learnerName: 'EDWARD CASTRO KILONZO',
      class: 'Form 1',
      dueDateLabel: 'End of Term',
      status: 'Borrowed',
      fineTzs: 0,
      issuedBy: 'TEACHER ONE',
      issuedByUid: 'u-teacher',
      createdAt: stamp('2026-02-10T09:00:00Z'),
      updatedAt: stamp('2026-02-10T09:00:00Z'),
    },
  ],
  [
    'tie-bio-f4__TIE-BIO-F4-02',
    {
      bookId: 'tie-bio-f4',
      bookTitle: 'TIE Biology Form 4',
      copyCode: 'TIE-BIO-F4-02',
      learnerId: 'ALT-2026-002',
      learnerName: 'AMINA HASSAN MWINYI',
      class: 'Form 1',
      dueDateLabel: 'End of Term',
      status: 'Returned',
      fineTzs: 0,
      issuedBy: 'TEACHER ONE',
      issuedByUid: 'u-teacher',
      returnedByUid: 'u-clerk',
      returnedAt: stamp('2026-02-12T10:00:00Z'),
      createdAt: stamp('2026-02-05T09:00:00Z'),
      updatedAt: stamp('2026-02-12T10:00:00Z'),
    },
  ],
  [
    'tie-bio-f4__TIE-BIO-F4-03',
    {
      bookId: 'tie-bio-f4',
      bookTitle: 'TIE Biology Form 4',
      copyCode: 'TIE-BIO-F4-03',
      learnerId: 'ALT-2026-003',
      learnerName: 'JOHN PETER MASANJA',
      class: 'Form 2',
      dueDateLabel: 'End of Term',
      status: 'Lost',
      fineTzs: 20000,
      issuedBy: 'TEACHER ONE',
      issuedByUid: 'u-teacher',
      lostReportedByUid: 'u-clerk',
      createdAt: stamp('2026-02-03T09:00:00Z'),
      updatedAt: stamp('2026-02-20T10:00:00Z'),
    },
  ],
  [
    'tie-chem-f3__TIE-CHEM-F3-01',
    {
      bookId: 'tie-chem-f3',
      bookTitle: 'TIE Chemistry Form 3',
      copyCode: 'TIE-CHEM-F3-01',
      learnerId: 'ALT-2026-001',
      learnerName: 'EDWARD CASTRO KILONZO',
      class: 'Form 1',
      dueDateLabel: 'End of Term',
      status: 'Borrowed',
      fineTzs: 0,
      issuedBy: 'TEACHER ONE',
      issuedByUid: 'u-teacher',
      createdAt: stamp('2026-02-15T09:00:00Z'),
      updatedAt: stamp('2026-02-15T09:00:00Z'),
    },
  ],
]

const books = bookDocs.map(([id, data]) => bookFromDocument(id, data))
const loans = loanDocs.map(([id, data]) => loanFromDocument(id, data))

// 1. Normalisation: mobile stores what the screen typed, the register compares
//    upper-case codes and shelves, so the reader normalises on the way in.
assert.equal(books[0].code, 'TIE-BIO-F4', 'codes are upper-case in the register')
assert.equal(books[0].shelf, 'B2', 'shelves are upper-case in the register')
assert.equal(books[1].totalCopies, 12)

// 2. Unknown or missing statuses stay off the shelf — an unaccounted copy is
//    not stock. This is the case that would silently inflate availability.
const unknown = loanFromDocument('x', { bookId: 'tie-bio-f4', status: 'InTransit' })
assert.equal(unknown.status, 'Borrowed', 'an unknown status is treated as still out')
assert.equal(loanFromDocument('y', {}).status, 'Borrowed', 'a loan with no status is still out')

// 3. The shelf: 30 copies, 1 borrowed, 1 lost, 1 returned → 28 on the shelf.
const shelf = buildShelf(books, loans)
const bio = shelf.find((b) => b.id === 'tie-bio-f4')!
assert.equal(bio.totalCopies, 30)
assert.equal(bio.borrowedCopies, 1, 'one learner is holding a copy')
assert.equal(bio.lostCopies, 1, 'the written-off copy is counted separately')
assert.equal(bio.availableCopies, 28, 'a lost copy never returns to the shelf')
const chem = shelf.find((b) => b.id === 'tie-chem-f3')!
assert.equal(chem.availableCopies, 11)

// 4. A hand-edited register cannot drive the shelf negative.
const overBorrowed = buildShelf(books.slice(1, 2), Array.from({ length: 40 }, (_, i) => ({
  ...loans[0], id: `bulk-${i}`, bookId: 'tie-chem-f3',
})))
assert.equal(overBorrowed[0].availableCopies, 0, 'never a negative shelf count')
assert.equal(overBorrowed[0].borrowedCopies, 12, 'borrowed cannot exceed stock')

// 5. Clearance: a learner only owes for copies written off in their name.
assert.equal(unpaidBookFinesFor(loans, 'ALT-2026-003'), 20000)
assert.equal(unpaidBookFinesFor(loans, 'ALT-2026-001'), 0, 'a borrowed book is not a fine')
assert.equal(liveLoansFor(loans, 'ALT-2026-001').length, 2, 'two live titles')
assert.equal(liveLoansFor(loans, 'ALT-2026-002').length, 0, 'returned returns nothing')

// 6. Filters read like the desk speaks: a shelf search on code or shelf, a
//    ledger search on learner, and newest issue first.
assert.equal(filterShelf(shelf, { search: 'tie-bio' }).length, 1)
assert.equal(filterShelf(shelf, { search: 'b4' })[0].id, 'tie-chem-f3')
assert.equal(filterShelf(shelf, { formLevel: 'Form 4' }).length, 1)
assert.equal(filterShelf(shelf, { formLevel: 'Form 1' }).length, 0)
const outOnly = buildShelf([{ ...books[1], totalCopies: 1 }], [loans[3]])
assert.equal(filterShelf(outOnly, { status: 'All out' }).length, 1, 'a fully borrowed title is findable')
assert.equal(filterShelf(outOnly, { status: 'On shelf' }).length, 0)
assert.equal(filterLoans(loans, { status: 'Lost' }).length, 1)
assert.equal(filterLoans(loans, { search: 'amina' })[0].copyCode, 'TIE-BIO-F4-02')
const sorted = filterLoans(loans)
assert.equal(sorted[0].copyCode, 'TIE-CHEM-F3-01', 'newest issue first')

// 7. Totals are the numbers a head teacher reads off the card.
const totals = libraryTotals(shelf, loans)
assert.deepEqual(totals, {
  titles: 2,
  copies: 42,
  borrowed: 2,
  lost: 1,
  available: 39,
  finesOutstanding: 20000,
})

console.log(
  `LIBRARY REGISTER PASSED (${totals.titles} titles · ${totals.copies} copies · ${totals.available} on shelf · ${totals.lost} written off · TZS ${totals.finesOutstanding.toLocaleString('en-US')} in fines)`
)
