import { readFileSync } from 'node:fs'
import assert from 'node:assert/strict'
import { initializeTestEnvironment, assertFails, assertSucceeds } from '@firebase/rules-unit-testing'
import { doc, collection, query, orderBy, startAt, endAt, startAfter, limit, getDocs, setDoc, updateDoc, deleteDoc, getDoc, serverTimestamp } from 'firebase/firestore'

// Run ONLY against the Firestore emulator. Never point this at a real project.
async function main() {
  if (!process.env.FIRESTORE_EMULATOR_HOST) throw new Error('Start the Firestore emulator first.')
  // Every expected denial is logged by the SDK as a full RPC error, and that
  // flood pushes the real assertion failure out of CI's 6,000-character log
  // tail. Filter only those lines; assertion errors keep printing. A step
  // marker before each section says how far the run got if it dies again.
  const keep = (args: unknown[]) =>
    !args.some((a) => typeof a === 'string' && a.includes('PERMISSION_DENIED'))
  for (const level of ['error', 'warn'] as const) {
    const original = console[level].bind(console)
    console[level] = (...args: unknown[]) => { if (keep(args)) original(...args) }
  }
  const step = (name: string) => console.log(`— step: ${name}`)
  // Names each assertion so a CI failure points at the exact line.
  const expect = async (name: string, p: Promise<unknown>) => {
    try { await p } catch (error) { console.error(`— failed assert: ${name}`); throw error }
  }
  const env = await initializeTestEnvironment({ projectId: 'demo-shule-rules', firestore: { rules: readFileSync('firestore.rules', 'utf8') } })
  const root = 'schools/school-001'
  try {
    await env.withSecurityRulesDisabled(async context => {
      const db = context.firestore()
      await Promise.all([
        setDoc(doc(db, `${root}/staff/admin`), { role: 'ADMIN', active: true }),
        setDoc(doc(db, `${root}/staff/teacher`), { role: 'TEACHER', active: true }),
        setDoc(doc(db, `${root}/staff/hostel`), { role: 'HOSTEL', active: true }),
        setDoc(doc(db, `${root}/staff/transport`), { role: 'TRANSPORT', active: true }),
        setDoc(doc(db, `${root}/staff/canteen`), { role: 'CANTEEN', active: true }),
        setDoc(doc(db, `${root}/staff/inactive`), { role: 'TEACHER', active: false }),
        setDoc(doc(db, `${root}/staff/other`), { role: 'TEACHER', active: true }),
        setDoc(doc(db, `${root}/timetable/schedule-form-1-a`), { schemaVersion: 1, className: 'Form 1', stream: 'A', slots: { monday_p1: { subject: 'Mathematics', teacher: 'Teacher', room: '' } } }),
        setDoc(doc(db, `${root}/students/s1`), { class: 'Form 1', name: 'Test learner', balance: 100000 }),
        setDoc(doc(db, `${root}/students/s2`), { class: 'Form 2', name: 'Test learner 2', balance: 50000 }),
        setDoc(doc(db, `${root}/hostels/kilimanjaro`), { name: 'Kilimanjaro Wing', capacity: 96 }),
        setDoc(doc(db, `${root}/routes/route-01`), { name: 'Mbezi Beach - Kawe', capacity: 49 }),
        setDoc(doc(db, `${root}/canteen_sales/sale-001`), { studentId: 's1', item: 'Balanced lunch', amount: 2500 }),
        setDoc(doc(db, `${root}/transactions/tx-1`), { studentId: 's1', amount: 50000, status: 'Verified' }),
        setDoc(doc(db, `${root}/staff/teacher/teachingAssignments/Form 1|Mathematics`), { className: 'Form 1', subject: 'Mathematics' }),
        setDoc(doc(db, `${root}/staff/inactive/teachingAssignments/Form 1|Mathematics`), { className: 'Form 1', subject: 'Mathematics' }),
      ])
    })
    const admin = env.authenticatedContext('admin').firestore()
    const teacher = env.authenticatedContext('teacher').firestore()
    const hostel = env.authenticatedContext('hostel').firestore()
    const transport = env.authenticatedContext('transport').firestore()
    const canteen = env.authenticatedContext('canteen').firestore()
    const inactive = env.authenticatedContext('inactive').firestore()
    const other = env.authenticatedContext('other').firestore()
    const anonymous = env.unauthenticatedContext().firestore()
    const assignment = `${root}/staff/teacher/teachingAssignments/Form 1|Mathematics`
    const record = { studentId: 's1', class: 'Form 1', subject: 'Mathematics', score: 70, term: 'Term 1', examType: 'Annual', academicYear: '2026', recordedByUid: 'teacher' }
    const gradeId = 'entry|s1|Term 1|Annual|Mathematics|2026'
    const gradePath = `${root}/grades/${gradeId}`
    // Mobile search uses the real Firestore range and document cursor. Verify
    // page boundaries and case sensitivity under the same authenticated rules.
    const studentList = collection(teacher, `${root}/students`)
    const firstPage = await assertSucceeds(getDocs(query(studentList, orderBy('name'), startAt('Test'), endAt('Test\uf8ff'), limit(1))))
    assert.equal(firstPage.size, 1)
    const secondPage = await assertSucceeds(getDocs(query(studentList, orderBy('name'), startAfter(firstPage.docs[0]), endAt('Test\uf8ff'), limit(1))))
    assert.equal(secondPage.size, 1)
    assert.notEqual(firstPage.docs[0].id, secondPage.docs[0].id)
    const lowerCase = await assertSucceeds(getDocs(query(studentList, orderBy('name'), startAt('test'), endAt('test\uf8ff'), limit(1))))
    assert.equal(lowerCase.size, 0)
    await assertFails(getDocs(query(collection(anonymous, `${root}/students`), orderBy('name'), startAt('Test'), endAt('Test\uf8ff'), limit(1))))
    // Mobile timetable read is online-only and relies on these existing rules.
    await assertSucceeds(getDoc(doc(teacher, `${root}/timetable/schedule-form-1-a`)))
    await assertFails(getDoc(doc(anonymous, `${root}/timetable/schedule-form-1-a`)))
    await assertSucceeds(getDoc(doc(teacher, assignment)))
    await assertFails(getDoc(doc(other, assignment)))
    await assertFails(setDoc(doc(teacher, `${root}/staff/teacher/teachingAssignments/Form 1|English`), { className: 'Form 1', subject: 'English' }))
    await assertSucceeds(setDoc(doc(admin, `${root}/staff/teacher/teachingAssignments/Form 1|English`), { className: 'Form 1', subject: 'English' }))
    await assertFails(setDoc(doc(other, gradePath), { ...record, recordedByUid: 'other' }))
    await assertFails(setDoc(doc(inactive, gradePath), { ...record, recordedByUid: 'inactive' }))
    await assertFails(setDoc(doc(anonymous, gradePath), record))
    await assertFails(setDoc(doc(teacher, `${root}/grades/random-id`), record))
    await assertFails(setDoc(doc(teacher, gradePath), { ...record, score: 101 }))
    await assertFails(setDoc(doc(teacher, gradePath), { ...record, recordedByUid: 'other' }))
    await assertFails(setDoc(doc(teacher, `${root}/grades/entry|s2|Term 1|Annual|Mathematics|2026`), { ...record, studentId: 's2', class: 'Form 1' }))
    await assertFails(updateDoc(doc(teacher, `${root}/students/s2`), { class: 'Form 1' }))
    await assertFails(updateDoc(doc(teacher, `${root}/staff/teacher`), { duties: ['Driver'] }))
    await assertSucceeds(updateDoc(doc(admin, `${root}/staff/teacher`), { duties: ['Sports teacher'] }))
    await assertSucceeds(setDoc(doc(teacher, gradePath), record))
    await assertFails(updateDoc(doc(teacher, gradePath), { score: 80 }))
    await assertFails(deleteDoc(doc(teacher, gradePath)))
    await assertSucceeds(updateDoc(doc(admin, gradePath), { score: 80 }))
    await assertSucceeds(deleteDoc(doc(admin, gradePath)))
    const correction = `${root}/gradeCorrections/correction1`
    const audit = { action: 'remove_duplicate', actorUid: 'admin', keptId: 'a', removedId: 'b', reason: 'Reviewed original marks' }
    await assertFails(setDoc(doc(teacher, correction), { ...audit, actorUid: 'teacher' }))
    await assertSucceeds(setDoc(doc(admin, correction), audit))
    await assertFails(updateDoc(doc(admin, correction), { reason: 'changed' }))
    await assertFails(deleteDoc(doc(admin, correction)))
    await assertFails(getDoc(doc(teacher, correction)))
    const expensePath = `${root}/expense_entries/expense1`
    const expense = { date: '2026-11-12', category: 'Supplies', description: 'Paper purchase', amount: 5000, payee: '', reference: '', recordedByUid: 'admin', recordedByEmail: '', createdAt: serverTimestamp() }
    await assertFails(setDoc(doc(teacher, expensePath), { ...expense, recordedByUid: 'teacher' }))
    await assertFails(setDoc(doc(admin, expensePath), { ...expense, amount: -1 }))
    await assertFails(setDoc(doc(admin, expensePath), { ...expense, recordedByUid: 'other' }))
    await assertSucceeds(setDoc(doc(admin, expensePath), expense))
    await assertFails(updateDoc(doc(admin, expensePath), { amount: 1 }))
    await assertFails(deleteDoc(doc(admin, expensePath)))
    await assertFails(getDoc(doc(teacher, expensePath)))
    const voidPath = `${root}/expense_voids/expense1`
    const voidRecord = { reason: 'Duplicate entry', actorUid: 'admin', createdAt: serverTimestamp() }
    await assertFails(setDoc(doc(teacher, voidPath), { ...voidRecord, actorUid: 'teacher' }))
    await assertFails(setDoc(doc(admin, `${root}/expense_voids/missing`), voidRecord))
    await assertSucceeds(setDoc(doc(admin, voidPath), voidRecord))
    await assertFails(updateDoc(doc(admin, voidPath), { reason: 'Changed' }))
    await assertFails(deleteDoc(doc(admin, voidPath)))
    await assertFails(getDoc(doc(teacher, voidPath)))
    const roleHistoryPath = `${root}/staffRoleChanges/change1`
    const roleHistory = { staffId: 'teacher', from: 'TEACHER', to: 'BURSAR', reason: 'Changed duties', actorUid: 'admin', createdAt: serverTimestamp() }
    await assertFails(setDoc(doc(teacher, roleHistoryPath), { ...roleHistory, actorUid: 'teacher' }))
    await assertSucceeds(setDoc(doc(admin, roleHistoryPath), roleHistory))
    await assertFails(updateDoc(doc(admin, roleHistoryPath), { reason: 'Changed' }))
    await assertFails(deleteDoc(doc(admin, roleHistoryPath)))
    await assertFails(getDoc(doc(teacher, roleHistoryPath)))

    // Mobile operational roles (HOSTEL, TRANSPORT, CANTEEN) & role transition log
    const opRoleChangePath = `${root}/staffRoleChanges/change-op`
    const opRoleChange = { staffId: 'hostel', from: 'HOSTEL', to: 'TRANSPORT', reason: 'Reassigned to transport desk', actorUid: 'admin', createdAt: serverTimestamp() }
    await assertSucceeds(setDoc(doc(admin, opRoleChangePath), opRoleChange))
    await assertFails(updateDoc(doc(admin, opRoleChangePath), { reason: 'Edited' }))
    await assertFails(deleteDoc(doc(admin, opRoleChangePath)))

    await assertSucceeds(getDoc(doc(hostel, `${root}/students/s1`)))
    await assertSucceeds(setDoc(doc(hostel, `${root}/hostels/kilimanjaro`), { name: 'Kilimanjaro Wing', capacity: 100 }))
    await assertFails(getDoc(doc(hostel, `${root}/transactions/tx-1`)))
    await assertFails(getDoc(doc(hostel, gradePath)))
    await assertFails(setDoc(doc(hostel, `${root}/routes/route-01`), { name: 'Hijacked' }))
    await assertFails(setDoc(doc(hostel, `${root}/canteen_sales/sale-002`), { item: 'Snack', amount: 500 }))
    await assertFails(updateDoc(doc(hostel, `${root}/students/s1`), { balance: 0 }))

    await assertSucceeds(getDoc(doc(transport, `${root}/students/s1`)))
    await assertSucceeds(setDoc(doc(transport, `${root}/routes/route-01`), { name: 'Mbezi Beach - Kawe', capacity: 52 }))
    await assertFails(getDoc(doc(transport, `${root}/transactions/tx-1`)))
    await assertFails(getDoc(doc(transport, gradePath)))
    await assertFails(setDoc(doc(transport, `${root}/hostels/kilimanjaro`), { name: 'Hijacked' }))
    await assertFails(setDoc(doc(transport, `${root}/canteen_sales/sale-002`), { item: 'Snack', amount: 500 }))

    await assertSucceeds(getDoc(doc(canteen, `${root}/students/s1`)))
    // The canteen sale must carry the exact shape both the web desk and the
    // mobile POS post: required keys present, nothing extra, server time.
    const saleShape = { studentId: 's1', studentName: 'Test learner', item: 'Balanced lunch', amount: 2500, createdAt: serverTimestamp() }
    await assertFails(setDoc(doc(canteen, `${root}/canteen_sales/sale-bad`), { studentId: 's1', item: 'Balanced lunch', amount: 2500, createdAt: serverTimestamp() }))
    await assertFails(setDoc(doc(canteen, `${root}/canteen_sales/sale-bad`), { ...saleShape, recordedBy: 'Canteen', smuggled: true }))
    await assertSucceeds(setDoc(doc(canteen, `${root}/canteen_sales/sale-002`), saleShape))
    await assertFails(getDoc(doc(canteen, `${root}/transactions/tx-1`)))
    await assertFails(getDoc(doc(canteen, gradePath)))
    await assertFails(setDoc(doc(canteen, `${root}/hostels/kilimanjaro`), { name: 'Hijacked' }))
    await assertFails(setDoc(doc(canteen, `${root}/routes/route-01`), { name: 'Hijacked' }))

    // Staff FCM device token subcollection
    const devicePath = `${root}/staff/teacher/devices/tok-1`
    const devicePayload = { token: 'fcm_sample_token_12345', platform: 'android', updatedAt: serverTimestamp() }
    await assertSucceeds(setDoc(doc(teacher, devicePath), devicePayload))
    await assertSucceeds(getDoc(doc(teacher, devicePath)))
    await assertFails(setDoc(doc(other, devicePath), devicePayload))
    await assertFails(getDoc(doc(other, devicePath)))
    await assertFails(deleteDoc(doc(other, devicePath)))
    await assertSucceeds(deleteDoc(doc(teacher, devicePath)))

    // Live school announcements & broadcast notifications
    const announcementPath = `${root}/announcements/ann-1`
    const announcement = {
      title: 'Term 2 Assembly',
      body: 'Morning parade begins at 07:30 in the main hall.',
      audience: 'All Guardians & Staff',
      createdBy: 'Teacher One',
      createdByUid: 'teacher',
      createdAt: serverTimestamp(),
    }
    await assertFails(setDoc(doc(teacher, `${root}/announcements/bad-uid`), { ...announcement, createdByUid: 'admin' }))
    await assertFails(setDoc(doc(teacher, `${root}/announcements/extra`), { ...announcement, extra: true }))
    await assertFails(setDoc(doc(anonymous, `${root}/announcements/outsider`), { ...announcement, createdByUid: 'anon' }))
    await assertSucceeds(setDoc(doc(teacher, announcementPath), announcement))
    await assertSucceeds(getDoc(doc(hostel, announcementPath)))
    await assertSucceeds(getDoc(doc(canteen, announcementPath)))
    await assertFails(getDoc(doc(anonymous, announcementPath)))
    await assertFails(deleteDoc(doc(teacher, announcementPath)))
    await assertSucceeds(deleteDoc(doc(admin, announcementPath)))

    step('config sidebar and suppliers')
    const sidebarPath = `${root}/config/sidebar`
    await assertFails(setDoc(doc(teacher, sidebarPath), { hidden: ['finance'], revision: 1 }))
    await assertSucceeds(setDoc(doc(admin, sidebarPath), { hidden: ['finance'], revision: 1 }))
    await assertSucceeds(getDoc(doc(teacher, sidebarPath)))
    await assertFails(getDoc(doc(anonymous, sidebarPath)))
    const supplierPath = `${root}/suppliers/supplier1`
    const supplier = { name: 'Test supplier', contactName: '', phone: '0712345678', email: '', category: 'Supplies', notes: '', revision: 1, createdAt: serverTimestamp(), updatedAt: serverTimestamp(), updatedByUid: 'admin' }
    await assertFails(setDoc(doc(teacher, supplierPath), { ...supplier, updatedByUid: 'teacher' }))
    await assertFails(setDoc(doc(admin, supplierPath), { ...supplier, phone: 'invalid' }))
    await assertSucceeds(setDoc(doc(admin, supplierPath), supplier))
    await assertFails(getDoc(doc(teacher, supplierPath)))
    await assertFails(updateDoc(doc(admin, supplierPath), { name: 'Changed', updatedAt: serverTimestamp(), revision: 1 }))
    await assertSucceeds(updateDoc(doc(admin, supplierPath), { name: 'Changed', updatedAt: serverTimestamp(), revision: 2 }))
    await assertFails(deleteDoc(doc(admin, supplierPath)))
    step('physical TIE books and loans')
    // ── physical TIE books & loans ────────────────────────────────────────
    // The register has to be shared to be useful: a loan held by one learner
    // must be visible to every staff member and impossible for a learner or an
    // outsider to touch, and the identity of a loan must not be rewritable.
    const bookPath = `${root}/physical_books/tie-bio-f4`
    const book = {
      title: 'TIE Biology Form 4', subject: 'Biology', formLevel: 'Form 4',
      code: 'TIE-BIO-F4', shelf: 'Shelf B2', totalCopies: 30,
      replacementCostTzs: 20000, registeredByUid: 'teacher',
      createdAt: serverTimestamp(), updatedAt: serverTimestamp(),
    }
    await assertFails(setDoc(doc(admin, bookPath), { ...book, registeredByUid: 'teacher' }))
    await assertSucceeds(setDoc(doc(teacher, bookPath), book))
    await assertSucceeds(getDoc(doc(admin, bookPath)))
    await assertSucceeds(getDoc(doc(hostel, bookPath)))
    await assertFails(getDoc(doc(anonymous, bookPath)))
    // Only an administrator may change the replacement cost, because it decides
    // the fine a guardian is charged.
    await assertFails(updateDoc(doc(teacher, bookPath), { totalCopies: 25, updatedAt: serverTimestamp() }))
    await assertSucceeds(updateDoc(doc(admin, bookPath), { totalCopies: 25, updatedAt: serverTimestamp() }))

    const loanPath = `${root}/book_loans/tie-bio-f4__TIE-BIO-F4-01`
    const loan = {
      bookId: 'tie-bio-f4', bookTitle: 'TIE Biology Form 4',
      copyCode: 'TIE-BIO-F4-01', learnerId: 's1', learnerName: 'Test learner',
      class: 'Form 1', dueDateLabel: 'End of Term', status: 'Borrowed',
      fineTzs: 0, issuedBy: 'Teacher', issuedByUid: 'teacher',
      createdAt: serverTimestamp(), updatedAt: serverTimestamp(),
    }
    await assertFails(setDoc(doc(admin, loanPath), { ...loan, status: 'Borrowed' })) // issuedByUid must be the caller
    await assertSucceeds(setDoc(doc(teacher, loanPath), loan))
    await assertSucceeds(getDoc(doc(admin, loanPath)))
    await assertFails(getDoc(doc(anonymous, loanPath)))
    // The return desk may stamp a status and who took the book back…
    await assertSucceeds(updateDoc(doc(teacher, loanPath), {
      status: 'Returned', fineTzs: 0, returnedByUid: 'teacher',
      returnedAt: serverTimestamp(), updatedAt: serverTimestamp(),
    }))
    // …but may not quietly move the book to another learner.
    await assertFails(updateDoc(doc(teacher, loanPath), {
      learnerId: 's2', status: 'Borrowed', returnedByUid: 'teacher', updatedAt: serverTimestamp(),
    }))
    // Nor may anyone smuggle extra fields onto the loan record.
    await assertFails(setDoc(doc(admin, `${root}/book_loans/x`), { ...loan, issuedByUid: 'admin', paid: true }))
    // "One copy, one live loan" is the deterministic id, so reusing that id is
    // an update, and an update may not move the book to a different learner.
    await assertSucceeds(setDoc(doc(admin, `${root}/book_loans/x`), { ...loan, issuedByUid: 'admin' }))
    await assertFails(setDoc(doc(admin, `${root}/book_loans/x`), { ...loan, issuedByUid: 'admin', learnerId: 's2', learnerName: 'Other' }))
    await assertSucceeds(deleteDoc(doc(admin, loanPath)))

    step('append-only money registers')
    // ── append-only money registers ──────────────────────────────────────
    // The ledger is created once. A teacher never writes it, a non-positive or
    // unknown-status receipt is refused, and nobody — not even an admin — may
    // rewrite the amount of a payment that already exists, or delete one.
    const txPath = `${root}/transactions/tx-rule-1`
    const tx = { studentId: 's1', amount: 25000, status: 'Verified', createdAt: serverTimestamp() }
    await assertFails(setDoc(doc(teacher, txPath), tx))
    await assertFails(setDoc(doc(anonymous, txPath), tx))
    await assertFails(setDoc(doc(admin, txPath), { ...tx, amount: -500 }))
    await assertFails(setDoc(doc(admin, txPath), { ...tx, status: 'Paid' }))
    await assertSucceeds(setDoc(doc(admin, txPath), tx))
    // Review status may move, dispute/reconcile flags must agree with it, and
    // the amount stays untouched throughout.
    await assertSucceeds(updateDoc(doc(admin, txPath), { status: 'Disputed', disputed: true, reconciled: false, reconciledAt: null }))
    await assertFails(updateDoc(doc(admin, txPath), { status: 'Disputed', disputed: false, reconciled: false, reconciledAt: null }))
    await assertFails(updateDoc(doc(admin, txPath), { amount: 1 }))
    await assertFails(updateDoc(doc(admin, txPath), { status: 'Verified', disputed: false, reconciled: true, reconciledAt: serverTimestamp(), amount: 999999 }))
    await assertFails(deleteDoc(doc(admin, txPath)))
    await assertFails(getDoc(doc(teacher, txPath)))
    await assertSucceeds(getDoc(doc(admin, txPath)))

    // Petty cash: finance creates the exact documented shape, approves by
    // moving only the decision fields, and can neither change the amount nor
    // delete the entry.
    const pettyPath = `${root}/petty_cash/petty-rule-1`
    const petty = {
      department: 'Laboratory', category: 'Supplies', description: 'Bunsen burners for Form 2',
      amount: 40000, recordedBy: 'admin', status: 'Pending',
      date: '2026-12-20T08:00:00.000Z', createdAt: serverTimestamp(), schoolId: 'school-001',
    }
    await assertFails(setDoc(doc(teacher, pettyPath), petty))
    await assertFails(setDoc(doc(admin, pettyPath), { ...petty, amount: -1 }))
    await assertFails(setDoc(doc(admin, pettyPath), { ...petty, extra: true }))
    await assertSucceeds(setDoc(doc(admin, pettyPath), petty))
    await assertFails(updateDoc(doc(admin, pettyPath), { amount: 1 }))
    await assertFails(updateDoc(doc(admin, pettyPath), { amount: 50000, status: 'Approved', approvedBy: 'admin@shule.pro', updatedAt: serverTimestamp() }))
    await assertSucceeds(updateDoc(doc(admin, pettyPath), { status: 'Approved', approvedBy: 'admin@shule.pro', updatedAt: serverTimestamp() }))
    await assertFails(deleteDoc(doc(admin, pettyPath)))
    await assertFails(getDoc(doc(teacher, pettyPath)))

    // The catch-all must not hand an administrator the audit trail either:
    // history is not editable by design, for any role.
    const auditPath = `${root}/audit/entry-rule-1`
    const auditEntry = {
      actor: { uid: 'admin' }, seq: 1, hash: 'a'.repeat(64), prevHash: 'b'.repeat(64),
      action: 'create', collection: 'students', documentId: 's1',
      createdAt: serverTimestamp(),
    }
    await assertSucceeds(setDoc(doc(admin, auditPath), auditEntry))
    await assertFails(updateDoc(doc(admin, auditPath), { action: 'update' }))
    await assertFails(deleteDoc(doc(admin, auditPath)))

    step('learner field split')
    // A teacher may correct a guardian's phone number or mark attendance, but
    // may never touch money, conduct points or status from the learner record.
    await expect('teacher updates guardianPhone+updatedAt', assertSucceeds(updateDoc(doc(teacher, `${root}/students/s1`), { guardianPhone: '0712345678', updatedAt: serverTimestamp() })))
    await expect('teacher marks attendance', assertSucceeds(updateDoc(doc(teacher, `${root}/students/s1`), { attendanceStatus: 'Absent', lastAttendanceUpdate: '08:15' })))
    await expect('teacher cannot touch balance', assertFails(updateDoc(doc(teacher, `${root}/students/s1`), { balance: 0 })))
    await expect('teacher cannot touch totalPaid', assertFails(updateDoc(doc(teacher, `${root}/students/s1`), { totalPaid: 999999 })))
    await expect('teacher cannot touch conductPoints', assertFails(updateDoc(doc(teacher, `${root}/students/s1`), { conductPoints: 0 })))
    await expect('teacher cannot change status', assertFails(updateDoc(doc(teacher, `${root}/students/s1`), { status: 'Archived' })))
    // Photographs stay inside the teacher's whitelist — the student sheet has
    // an attach-photo control — but a wholesale document overwrite does not.
    await expect('teacher sets photoUrl', assertSucceeds(updateDoc(doc(teacher, `${root}/students/s1`), { photoUrl: 'https://cdn.example/s1.jpg' })))
    // An enrolment without its identity fields is refused for everyone.
    await expect('create without class refused', assertFails(setDoc(doc(teacher, `${root}/students/new-1`), { name: 'No Class Learner', status: 'Active' })))
    await expect('create with mismatched id refused', assertFails(setDoc(doc(teacher, `${root}/students/new-2`), { id: 'wrong-id', name: 'Mismatched Id', class: 'Form 1', status: 'Active' })))
    await expect('create with unknown status refused', assertFails(setDoc(doc(teacher, `${root}/students/new-3`), { id: 'new-3', name: 'Odd Status', class: 'Form 1', status: 'Graduated' })))
    await expect('proper enrolment accepted', assertSucceeds(setDoc(doc(teacher, `${root}/students/new-4`), { id: 'new-4', name: 'Proper Learner', class: 'Form 1', status: 'Active' })))

    console.log('PHYSICAL BOOKS AND LOANS RULES PASSED')
    console.log('APPEND-ONLY MONEY AND LEARNER FIELD SPLIT RULES PASSED')
    console.log('FIRESTORE TEACHING AND FINANCE RULES TESTS PASSED')
  } finally { await env.cleanup() }
}
main().catch(error => { console.error(error); process.exitCode = 1 })
