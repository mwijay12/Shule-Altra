# Shule Altra — System Handbook

> Kwa nini mfumo umejengwa hivi, jinsi unavyofanya kazi, na wapi unapoingilia kati.
> This handbook is the durable, in-repo deep-dive: facts first (line counts, snippets,
> code paths), Kiswahili mtupu kwa maelezo, English kwa terms za kiufundi.

---

## 1. Muhtasari wa repo (LOC map)

| Sehemu | Lines | Kwa nini muhimu |
|---|---:|---|
| Web `src/` (`.ts`/`.tsx`) | **50,238** | Next.js app: dashboard, reports, PDF kit, SMS, i18n |
| `scripts/` (`.ts`/`.tsx`/`.mjs`) | **9,160** | Seed, Firebase tooling, na **66 smoke files** kwenye `scripts/demo-smoke/` |
| Mobile `mobile/shule_altra/lib/` | **35,933** | Flutter app (biggest: `demo_school_store` 5,405 · `modules.dart` 3,540 · `device_services` 2,441 · `school_day` 2,227) |
| Mobile `test/` | **4,599** | Flutter tests — full-app (SW) vs direct-pump (EN), §5 |
| `firestore.rules` | **809** | Security rules — role matrix + demo guards |
| SMS stack (7 files) | **1,689** | §2 — `src/lib/sms/*` + `route.ts` + `sms-room.tsx` + smoke |
| Web PDF (`src/lib/pdf/`) | **2,386** | §3 — kit.ts engine = 723 lines |

Biggest web files: `students/page.tsx` 1,127 · `seed-data.ts` 738 · `kit.ts` 723.

---

## 2. SMS / Beem chain (production path)

**File map (1,689 lines total):**

| File | Lines | Role |
|---|---:|---|
| `src/lib/sms/provider.ts` | 484 | Provider inference, phone normalisation, guards, pacing, send |
| `src/app/api/sms/route.ts` | 264 | HTTP surface: GET status/templates/quota, POST send |
| `src/components/communications/sms-room.tsx` | 459 | Staff UI (compose → audience preview → send) |
| `scripts/demo-smoke/sms.ts` | 229 | **61 assertions** (`npm run demo:sms`) |
| `src/lib/sms/templates.ts` | 103 | 4 approved templates, segmentation |
| `src/lib/sms/audience.ts` | 86 | Recipient derivation (server-side!) |
| `src/lib/sms/types.ts` | 64 | Shared types |

### 2.1 Provider inference — `providerId()` (provider.ts)

Env ndio chanzo pekee cha ukweli (browser haiwezi kubadilisha provider):

```ts
SMS_GATEWAY_URL            → 'android-gateway'   // LAN Android modem bridge (capcom6)
BEEM_API_KEY + BEEM_SECRET_KEY → 'beem'          // production default
otherwise                  → 'dry-run'           // nothing leaves the server
```

- **Beem**: Basic auth, `POST https://apisms.beem.africa/v1/send`, `source_addr`
  (default `'SHULE'` — TCRA-registered Sender ID), `encoding: 0` (GSM-7 → 160-char segments).
- **Android gateway**: optional credentials; LAN-only concept (office phone ndiyo modem).

### 2.2 Phone normalisation — `normalisePhone()`

Server-side kabla ya audience: `+255754123456` style **E.164** ndio output.
Landlines (`+25522…`) na shortcodes → `null` (hazitumiki kwa bulk).
Hii ina maana: browser **haiwezi** kupitisha namba bandia; kila namba inapimwa hapa.

### 2.3 Four guards (kwa nini SMS haendi kimaharaka)

1. **`demoDeliveryBlocked`** = `NEXT_PUBLIC_DEMO_MODE !== 'false' && SMS_ALLOW_DEMO_DELIVERY !== 'true'`
   — live mode refuses invented demo numbers (`+25570000000x`).
2. **`SMS_TEST_MODE` + `SMS_TEST_NUMBERS`** — redirect zote kwenye orodha ndogo iliyoidhinishwa.
3. **Quota**: `SMS_MAX_PER_SEND = 25`, `SMS_DAILY_LIMIT = 100` (siku = EAT midnight, `todayInDar`).
4. **Pacing**: `CONCURRENCY = 3`, `150ms` spacer, `15s` cooldown per sender — modem/Beem usioshe.

### 2.4 HTTP surface — `route.ts` status codes

| Code | Hali |
|---|---|
| 200 | success (per-recipient results returned) |
| 400 | payload isiyokubalika |
| 403 | demo/test guard imezuiya |
| 409 | audience tupu (hakuna mwapokeaji mwenye namba) |
| 413 | `MAX_RECIPIENTS = 50` imepita |
| 429 | quota (per-send au daily) |
| 502 | provider imeshindwa — ujumbe wa `explainGateway()` (401/403 → credentials, 404 → base URL) |

POST **hujenga audience upya kwenye server** (`buildSmsAudience`) — browser haiwezi
kutuma namba moja kwa moja; kila jibu linapewa `randomUUID()` na audit line ya `[sms]`.

### 2.5 Segmentation — `templates.ts`

- `SEGMENT = 160` (GSM-7 single), `SEGMENT_CONCAT = 153` (concatenated part).
- `segmentsOf(body)` → idadi ya billing segments; 4 templates (absence-alert,
  fee-reminder, payment-received, report-card-ready) ni **Kiswahili-first**.
- Values zinatoka `templateDataFor()` — **chanja kilele cha email** (moja kwa moja data).

### 2.6 Audience — `audience.ts`

Guardians only kwa SMS (staff → email — `EMAIL_POLICY` ni shared).
`normalisePhone` hutoa wasio routeable. Smoke: `npm run demo:sms` → **61/61**.

---

## 3. PDF pipeline (web + mobile parity)

### 3.1 Web engine — `src/lib/pdf/kit.ts` (723 lines)

Genuine PDF kwa **pdf-lib** (vector, selectable & searchable text — si image-za):

- A4 = `[595.28, 841.89]` points.
- `COLORS` ni **getters** juu ya `getActiveBrand().primaryHsl/accentHsl` — hii ndiyo
  maana Theme Studio palette inafika kwenye kila document **bila kugusa** 16 builders.
- `finalize()` (kit.ts ~L650) hupiga footer:
  - `'Computer-generated document · valid without a rubber stamp…'`
  - `Doc <base36 stamp> · Page i of n`
  - brand footer line + vendor credit (ondoa kwa `PRINT_VENDOR_CREDIT=false`).

**Builders** (`src/lib/pdf/` = 2,386 lines): `timetable` 479 · `id-card` 319 ·
`fee-statement` 217 · `tabular` 199 · `class-report` 186 · `report-card` 177 ·
`brand-sample` 86 (+ kit 723).

**Fail-fast**: `prepareReportCard()` hurusha error kwa duplicate subject au score
out-of-range — kabla ya export (si UI crash baadaye). `nectaGradeFor(profile, score)`
hurudisha `grade: '—', remark: 'School based'` kwa PSLE/pre_primary ( hakuna NECTA grade).

### 3.2 Mobile — `ShulePdfService` (`lib/services/device_services.dart`, file 2,441 lines)

- Hex colors **zimekopied** kwenye web fee-ledger PDF (visual parity).
- `_ascii()` inaondisha Latin-1 isiyokuwa (base-14 font ingekuwa ☒).
- `_docStamp()` → `SA-YYYYMMDD-XXXX` (unique per document).

### 3.3 Grading caption (level-aware)

`src/lib/reports/builders.ts` — master-sheet `Grading` row:

```ts
gradingLabelFor(resolveLevel(data.learners[0]?.className).id)
// o_level → 'NECTA CSEE' · primary → 'NECTA PSLE' · a_level → 'NECTA ACSEE'
// pre_primary → 'School-based'
```

`resolveLevel()` (academics/level.ts) inakubali: level id, aliases, class names
(`'Form 2'` → o_level, `'Standard 5'` → primary), au identity object.

---

## 4. Level adaptation system (O / Primary / A / Pre-Primary)

- **`src/lib/academics/level.ts`** — `LEVELS` (tiers, exam, subjects, features),
  `resolveLevel()`, `gradingLabelFor()`, `DEFAULT_LEVEL = 'o_level'`.
- **`src/lib/demo/seed-data.ts`** — `LEVEL_DEMO` (counts, fees, defaultFee, birthBase,
  schoolName kwa kila level) + `buildDemoDataset(level)` (students=150 o_level,
  grades=2,932 o_level; a_level=2,768 docs jumla).
- **Switcher** (settings): `handleLevelSwitch` → identity reseeds; hydrate mismatch
  (identity.tiers ≠ level) hureseed data yote.
- **Seed CLI**: `npm run firebase:seed -- --dry-run [--level a_level]`
  — `--level` hutuma `buildDemoDataset(args.level)`; identity document (buildIdentity)
  ina `level` + `tiers` kwa hiyo data na identity hakuishana.
- **Smokes**: `demo:smoke:levels` (19 checks), `demo:smoke:olevel` (settings academic
  tab = Form 1–4 pekee; hakuna `Standard 1–7`/`Form 5–6` kwenye asserted view).

**Research iliyopimwa na `school_level_test.dart` (mobile)**: CSEE/ACSEE CA30/exam70;
PSLE hakuna split; ACSEE Div I 3–9 … 020–21, GS haihesabiwi; CSEE best-7.
Fees: Form1 450k / Form4 600k; primary PSLE 200–250k; A-Level 650k; pre-primary 150k.

---

## 5. Lugha / i18n architecture

### 5.1 Web idiom

```tsx
const t = useT();
t('Wanafunzi 150', '150 learners')   // sw kwanza, en pili
```

**Sheria**: state/filter **values** zibaki EN (`'All'`, `'Form 3'`, exam types),
labels za kuonyesha zitafsiriwe. `resolveLevel()`/`gradingLabelFor()` ndio
chanja cha level kwenye copy.

### 5.2 Mobile idiom

```dart
// lib/screens/*.dart (top-level)
String _sd(BuildContext context, String en, String sw) =>
    ShuleLocaleScope.isSwahiliOf(context) ? sw : en;

// stored-value display (values themselves stay English)
String _sdValue(BuildContext context, String value) { … 'All' => 'Zote' … }
```

- `LocaleController initial = AppLocale.sw` (app.dart) → **SW ndio default**.
- `import '../app/locale_controller.dart';` kila screen inayotumia `_sd`.
- **Stored values hubaki EN**: className (`'Form 4'`), attendance (`'Absent'`),
  statuses (`'Urgent'`, `'Paid'`, `'Boarded'`), intent keywords, day maps, units.
  Display pekee ndio hupangwa kwa `_sd` + inline map (`{...}[value] ?? value`).

### 5.3 Test rules (muhimu kila unapoongeza string)

| Aina ya test | Inasubiri nini |
|---|---|
| Full-app (`app_test.dart` — pump `AppMode.sample`) | **SW** — badilisha expectations kuwa SW |
| Direct-pump (`MaterialApp(home: SomeScreen())`) | **EN** — `ShuleLocaleScope` hakuna → `?? false` |
| Dock labels (`app.dart`) | bare EN hata kwa SW (`'School Day'`, `'Finance'`, `'Boarders'`) |

### 5.4 Screens & alama zao

`six staff workspaces` →6 dock labels bare EN; analytics ndani ya kila role
(`'ACADEMIC ANALYTICS · TEACHER SCOPE'` EN-hakiwa kwa direct-pump, SW kwa full-app:
`'UCHAMBUZI WA KIELIMU · MWFALIMI'`).

---

## 6. Tests & CI

### 6.1 Web (`.github/workflows/demo-ci.yml`)

```
npm ci → typecheck (tsc --noEmit) → demo account check → ~27 demo smokes
```

Muhimu: `demo:smoke:data`, `:olevel`, `:levels`, `:copy`, `:assessment-report`,
`:theme-sync`, `:sms` (61 checks), `:pdf` family, `:pages` (all-pages render).

Local equivalents:

```bash
npm run typecheck
npm run demo:smoke          # ALL PAGES RENDERED CLEANLY
npm run firebase:seed -- --dry-run [--level a_level]
```

### 6.2 Mobile (Mobile pilot workflow — android-preview job only)

`flutter analyze` + `flutter test` (Flutter 3.29.3). Lokali sandbox haina Flutter SDK
— CI ndio running gate; static checks (quote-parity, const-scan, scope-heuristic)
hutumika kabla ya push.

### 6.3 Firebase seed

```bash
npm run firebase:seed -- --dry-run                 # 4,200 docs (o_level)
npm run firebase:seed -- --dry-run --level a_level # 2,768 docs
# --confirm inahitajika kuandika; GOOGLE_APPLICATION_CREDENTIALS au Firebase CLI token
```

---

## 7. GO-LIVE (ramani fupi — ishara ya GO-LIVE-TZ §2)

- **Beem TZS**: ≈13–25/SMS (volume-dependent; kumbuka ≈TZS 18–25 kwa bei ya kawaida).
  NextSMS ≈TZS 16 kwa 1k–5k.
- **TCRA Sender ID**: siku 3–5 za kazi —omba mapema.
- Pilot config inahitaji: office phone (Android gateway) **au** Beem keys + Sender ID,
  kisha `SMS_GATEWAY_URL` au `BEEM_API_KEY`/`BEEM_SECRET_KEY` + `NEXT_PUBLIC_DEMO_MODE=false`.
- Gaps za go-live zimeorodhewa "mdogo mdogo" — endelea kuzifanya hatua kwa hatua.

---

## 8. Sheria za mabadiliko (do & don't)

1. **Add string mpya?** — web: `t('sw','en')`; mobile: `_sd(context, 'en', 'sw')`.
   Kamwe usiweke lugha moja tu.
2. **State value?** — ibaki EN; tafsiri display pekee (`_sdValue` au map).
3. **SW ilikua?** — angalia overflow (Row/`Flexible` — kama status pill ya
   `'Uandishi Ufunguliwe'`); tafsiri ndefu zinaweza kuvunja layout.
4. **const trap** — `_sd()` ni runtime call: ondoa `const` kwenye parent yoyote
   (`const Text(...)`, `const InputDecoration(...)`, `const SectionHead(...)`).
5. **PDF** — brand colors hutoka kwenye getters za `COLORS`; usibadilishe hex kwa mkono.
6. **Seed byte-parity** — o_level dataset lazima ibaki sawa (rand call order, counts).
7. **Smoke** — kila tabia mpya ya UI: ongeza assert kwenye `scripts/demo-smoke/`;
   full-app test lazima isome SW.

---

*Imeandikwa kwa ajili ya timu ya Shule Altra · istilahi zote za Kiingereza ni
technical terms zinazotumika kwenye code.*
