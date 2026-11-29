# Shule Direct Pro — Design Direction

1. **Product**: Institutional school finance, attendance, and academic records ledger for Tanzanian school administrators and bursars.
2. **Character**: Calm, dense, trustworthy — built like a modern financial ledger, never a startup landing page.
3. **One bold move**: Strict hairline geometry (1px borders, 12px cards, 8px controls, tabular right-aligned TZS figures) with zero decorative chrome.
4. **Palette**: Brand blue (`--primary`) strictly reserved for primary actions and active states; one cool slate neutral scale; semantic green/amber/red only inside `StatusBadge`.
5. **Containment**: Maximum 2 levels — never a card inside a card; separate rows with spacing, `divide-y` hairlines, and subtle surface shifts.
6. **Zero slop**: No glows, no gradient buttons/text, no grid-pattern backdrops, no faint watermark KPI icons, no decorative rings without a labeled ratio.
7. **Typography**: One sans scale (`20–24px` page titles, `14px` body, `12px` captions, max 2 weights), `tabular-nums` on every number, zero mid-sentence truncation.
8. **Data honesty**: One money formatter (`TZS 6,340,000`, compact only on chart axes) and explicit empty states instead of fake `"0"`, `"0.0%"`, or `"—"`.
9. **Mobile-first**: Holds at `360px`, `390px`, `768px`, and `1280px` with zero horizontal overflow, 2-column compact mobile KPI grids, and `44px` touch targets.
10. **Copy & a11y**: One consistent language per surface (EN/SW toggle), zero em-dashes, WCAG AA contrast, visible `:focus-visible` rings, and `prefers-reduced-motion`.
