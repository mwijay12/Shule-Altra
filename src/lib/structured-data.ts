import { COMPANY, PRODUCT } from '@/lib/company'
import { SITE_URL } from '@/lib/site'

/**
 * @fileOverview What a search engine is told the product is.
 *
 * Three things, and nothing more than the page itself says: the software is a
 * `SoftwareApplication` sold by the studio in Dar es Salaam, the studio is an
 * `Organization` with a real phone number and a real address line, and the
 * public page answers a short set of `FAQPage` questions that a head teacher
 * actually asks (price, currency, contract, data ownership).
 *
 * Deliberately absent: `offers` and `aggregateRating`. There is no published
 * rate card (the quote is built from a school's own roll) and there are no
 * customer reviews to average. Marking either up would be a fabricated claim in
 * a format machines repeat, which is exactly the thing the copy guard exists to
 * prevent.
 */

export function structuredData() {
  const organization = {
    '@type': 'Organization',
    '@id': `${SITE_URL}/#organization`,
    name: COMPANY.name,
    legalName: COMPANY.legalName,
    url: COMPANY.website,
    email: COMPANY.email,
    telephone: COMPANY.phone,
    address: {
      '@type': 'PostalAddress',
      addressCountry: 'TZ',
      addressLocality: COMPANY.city,
    },
    areaServed: 'TZ',
    knowsLanguage: COMPANY.workingLanguages,
  }

  const application = {
    '@type': 'SoftwareApplication',
    '@id': `${SITE_URL}/#application`,
    name: PRODUCT.name,
    applicationCategory: 'BusinessApplication',
    applicationSubCategory: 'School management system',
    operatingSystem: 'Web, Android',
    description: PRODUCT.summary,
    url: SITE_URL,
    inLanguage: ['en', 'sw'],
    publisher: { '@id': `${SITE_URL}/#organization` },
    featureList: [
      'Morning register and absence alerts',
      'NECTA-aligned marks, divisions and class position',
      'Fee ledger with mobile money, bank and cash reconciliation',
      'Printable report cards, statements and timetables',
      'Role-scoped access to learner records',
    ],
  }

  const faq = {
    '@type': 'FAQPage',
    '@id': `${SITE_URL}/#faq`,
    mainEntity: [
      {
        '@type': 'Question',
        name: 'What does Shule Altra cost?',
        acceptedAnswer: {
          '@type': 'Answer',
          text: 'The price follows the roll: the landing page builds a quotation from the number of learners and campuses a school runs, and prints a reference the studio answers in writing. There is no rate card, because a school is not one size.',
        },
      },
      {
        '@type': 'Question',
        name: 'Which classes does it cover?',
        acceptedAnswer: {
          '@type': 'Answer',
          text: 'O-Level Forms 1 to 4 are fully graded, with FTNA and CSEE results, grade points, best-seven divisions and class position. PSLE and ACSEE grade bands are computed, but primary and A-Level classes cannot be enrolled yet.',
        },
      },
      {
        '@type': 'Question',
        name: 'In what currency is it billed, and is there a contract?',
        acceptedAnswer: {
          '@type': 'Answer',
          text: 'TZS only, billed by term against a control number, with no card held. There is no long-term contract: a school can leave at the end of any term and export its register, ledger and documents.',
        },
      },
      {
        '@type': 'Question',
        name: 'Can I try it before speaking to anyone?',
        acceptedAnswer: {
          '@type': 'Answer',
          text: 'Yes. The demo school opens with a public credential and invented data, so the register, the ledger and every document can be read before a conversation starts.',
        },
      },
    ],
  }

  return {
    '@context': 'https://schema.org',
    '@graph': [organization, application, faq],
  }
}
