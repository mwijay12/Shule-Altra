/**
 * The physical TIE book register, read the same way on both platforms.
 *
 * Mobile writes these two collections from the library screen; the web never
 * sees them because the documents are shared school data, not per-device state.
 * Keeping the reading rules here — in one pure module with no Firestore import
 * — means the shelf count shown to a teacher, the fine quoted at the clearance
 * desk and the numbers printed on a report can never disagree.
 *
 * Document contract (written by `mobile/shule_altra/lib/data/demo_school_store.dart`):
 *
 *   physical_books/{bookId}  title, subject, formLevel, code, shelf,
 *                            totalCopies, replacementCostTzs,
 *                            registeredByUid, createdAt, updatedAt
 *   book_loans/{loanId}      bookId, bookTitle, copyCode, learnerId, learnerName,
 *                            class, dueDateLabel, status, fineTzs, issuedBy,
 *                            issuedByUid, createdAt, updatedAt
 *                            + returnedAt, returnedByUid, lostReportedByUid
 *
 * `availableCopies` is deliberately absent: it is derived from the loans still
 * out, so a return recorded on a phone puts the copy back on the shelf on the
 * web without a second write.
 */

export type LoanStatus = 'Borrowed' | 'Returned' | 'Lost'

export type PhysicalBookRow = {
  id: string
  title: string
  subject: string
  formLevel: string
  code: string
  shelf: string
  totalCopies: number
  replacementCostTzs: number
  registeredByUid: string
}

export type BookLoanRow = {
  id: string
  bookId: string
  bookTitle: string
  copyCode: string
  learnerId: string
  learnerName: string
  className: string
  dueDateLabel: string
  status: LoanStatus
  fineTzs: number
  issuedBy: string
  issuedByUid: string
  issuedAt: Date | null
}

/** What a shelf card needs: the stored stock plus the part derived from loans. */
export type BookShelf = PhysicalBookRow & {
  availableCopies: number
  borrowedCopies: number
  lostCopies: number
}

const asText = (value: unknown): string => (typeof value === 'string' ? value.trim() : '')

const asCount = (value: unknown): number => {
  const parsed = typeof value === 'number' ? value : Number(value)
  return Number.isFinite(parsed) ? Math.max(0, Math.trunc(parsed)) : 0
}

const asTimestamp = (value: unknown): Date | null => {
  if (value instanceof Date) return value
  if (typeof value === 'number') return new Date(value)
  if (typeof value === 'string') {
    const parsed = new Date(value)
    return Number.isNaN(parsed.getTime()) ? null : parsed
  }
  // A Firestore Timestamp arrives as an object with toDate(); it is read
  // structurally so this module stays free of a Firebase import.
  if (value && typeof value === 'object' && 'toDate' in value) {
    const toDate = (value as { toDate?: unknown }).toDate
    if (typeof toDate === 'function') {
      const parsed = (toDate as () => Date).call(value)
      return parsed instanceof Date && !Number.isNaN(parsed.getTime()) ? parsed : null
    }
  }
  return null
}

export function bookFromDocument(id: string, data: Record<string, unknown> | undefined): PhysicalBookRow {
  const doc = data ?? {}
  return {
    id,
    title: asText(doc.title),
    subject: asText(doc.subject),
    formLevel: asText(doc.formLevel),
    code: asText(doc.code).toUpperCase(),
    shelf: asText(doc.shelf).toUpperCase(),
    totalCopies: asCount(doc.totalCopies),
    replacementCostTzs: asCount(doc.replacementCostTzs),
    registeredByUid: asText(doc.registeredByUid),
  }
}

export function loanFromDocument(id: string, data: Record<string, unknown> | undefined): BookLoanRow {
  const doc = data ?? {}
  const status = asText(doc.status)
  return {
    id,
    bookId: asText(doc.bookId),
    bookTitle: asText(doc.bookTitle),
    copyCode: asText(doc.copyCode).toUpperCase(),
    learnerId: asText(doc.learnerId),
    learnerName: asText(doc.learnerName),
    className: asText(doc.class),
    dueDateLabel: asText(doc.dueDateLabel),
    // An unknown status is treated as still out: a book nobody can account for
    // must not quietly appear back on the shelf.
    status: status === 'Returned' || status === 'Lost' ? status : 'Borrowed',
    fineTzs: asCount(doc.fineTzs),
    issuedBy: asText(doc.issuedBy),
    issuedByUid: asText(doc.issuedByUid),
    issuedAt: asTimestamp(doc.createdAt ?? doc.issuedAt),
  }
}

/** A copy is off the shelf while a learner holds it, and gone once written off. */
export const isOffShelf = (loan: BookLoanRow): boolean => loan.status !== 'Returned'

export function buildShelf(books: PhysicalBookRow[], loans: BookLoanRow[]): BookShelf[] {
  const out = new Map<string, { borrowed: number; lost: number }>()
  for (const loan of loans) {
    if (!isOffShelf(loan)) continue
    const entry = out.get(loan.bookId) ?? { borrowed: 0, lost: 0 }
    if (loan.status === 'Lost') entry.lost += 1
    else entry.borrowed += 1
    out.set(loan.bookId, entry)
  }
  return books.map((book) => {
    const entry = out.get(book.id) ?? { borrowed: 0, lost: 0 }
    // Clamped both ways: a register edited by hand can hold more loans than
    // copies, and a negative shelf count is worse than an honest zero.
    const offShelf = Math.min(book.totalCopies, entry.borrowed + entry.lost)
    return {
      ...book,
      availableCopies: book.totalCopies - offShelf,
      borrowedCopies: Math.min(entry.borrowed, book.totalCopies),
      lostCopies: entry.lost,
    }
  })
}

export function liveLoansFor(loans: BookLoanRow[], learnerId: string): BookLoanRow[] {
  return loans.filter((loan) => loan.learnerId === learnerId && isOffShelf(loan))
}

/** What the clearance desk holds back: every lost copy's replacement price. */
export function unpaidBookFinesFor(loans: BookLoanRow[], learnerId: string): number {
  return loans
    .filter((loan) => loan.learnerId === learnerId && loan.status === 'Lost')
    .reduce((total, loan) => total + loan.fineTzs, 0)
}

export type LibraryFilter = { search?: string; formLevel?: string; status?: string }

export function filterShelf(shelf: BookShelf[], filter: LibraryFilter = {}): BookShelf[] {
  const search = (filter.search ?? '').trim().toLocaleLowerCase()
  return shelf.filter((book) => {
    if (filter.formLevel && filter.formLevel !== 'All' && book.formLevel !== filter.formLevel) return false
    if (filter.status === 'On shelf' && book.availableCopies <= 0) return false
    if (filter.status === 'All out' && book.availableCopies > 0) return false
    if (!search) return true
    return [book.title, book.subject, book.code, book.shelf, book.formLevel].some((value) =>
      value.toLocaleLowerCase().includes(search)
    )
  })
}

export type LedgerFilter = { search?: string; status?: string }

export function filterLoans(loans: BookLoanRow[], filter: LedgerFilter = {}): BookLoanRow[] {
  const search = (filter.search ?? '').trim().toLocaleLowerCase()
  return loans
    .filter((loan) => {
      if (filter.status && filter.status !== 'All' && loan.status !== filter.status) return false
      if (!search) return true
      return [loan.bookTitle, loan.learnerName, loan.copyCode, loan.className, loan.learnerId].some((value) =>
        value.toLocaleLowerCase().includes(search)
      )
    })
    .sort((a, b) => (b.issuedAt?.getTime() ?? 0) - (a.issuedAt?.getTime() ?? 0))
}

export type LibraryTotals = {
  titles: number
  copies: number
  borrowed: number
  lost: number
  available: number
  finesOutstanding: number
}

export function libraryTotals(shelf: BookShelf[], loans: BookLoanRow[]): LibraryTotals {
  return {
    titles: shelf.length,
    copies: shelf.reduce((sum, book) => sum + book.totalCopies, 0),
    borrowed: shelf.reduce((sum, book) => sum + book.borrowedCopies, 0),
    lost: shelf.reduce((sum, book) => sum + book.lostCopies, 0),
    available: shelf.reduce((sum, book) => sum + book.availableCopies, 0),
    finesOutstanding: loans
      .filter((loan) => loan.status === 'Lost')
      .reduce((sum, loan) => sum + loan.fineTzs, 0),
  }
}
