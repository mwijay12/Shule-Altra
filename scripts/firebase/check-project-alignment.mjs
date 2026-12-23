#!/usr/bin/env node
/**
 * Preflight for `npm run firebase:rules` and `npm run firebase:seed`.
 *
 * Three places name a Firebase project and they have drifted apart before:
 *
 *   1. `.firebaserc`           — where `firebase deploy` sends the rules
 *   2. `NEXT_PUBLIC_FIREBASE_CONFIG` — which project a live build reads
 *   3. the FALLBACK in `src/firebase/config.ts` — which project a clone
 *      without an env file reads (the demo project)
 *
 * Deploying rules to (1) while the app reads (2) is how "rules zime-deploywa"
 * becomes false for the school that matters. This script refuses the definite
 * mismatch and shouts about the fallback mismatch, so the person running the
 * command decides instead of discovering it on a live device.
 */
import { readFileSync, existsSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const fail = (msg) => {
  console.error(`\n[project-alignment] ${msg}\n`);
  process.exit(1);
};
const warn = (msg) => console.warn(`[project-alignment] ${msg}`);

// 1. Where the CLI deploys.
let deployProject;
try {
  const rc = JSON.parse(readFileSync(path.join(root, '.firebaserc'), 'utf8'));
  deployProject = rc?.projects?.default;
} catch (error) {
  fail(`.firebaserc could not be read: ${error.message}`);
}
if (!deployProject || typeof deployProject !== 'string') {
  fail('.firebaserc has no projects.default — refusing to guess where rules go.');
}

// 2. Which project a configured build reads.
let envProject = null;
for (const name of ['.env.local', '.env.production.local', '.env']) {
  const file = path.join(root, name);
  if (!existsSync(file)) continue;
  const text = readFileSync(file, 'utf8');
  const line = text.split('\n').find((l) => l.startsWith('NEXT_PUBLIC_FIREBASE_CONFIG='));
  if (!line) continue;
  const match = line.match(/"projectId"\s*:\s*"([^"]+)"/);
  if (match) {
    envProject = match[1];
    break;
  }
  fail(`${name} sets NEXT_PUBLIC_FIREBASE_CONFIG but no "projectId" could be parsed from it.`);
}

// 3. Which project an env-less clone reads.
const configTs = readFileSync(path.join(root, 'src/firebase/config.ts'), 'utf8');
const fallbackMatch = configTs.match(/FALLBACK[^=]*=\s*\{[^}]*projectId:\s*'([^']+)'/s);
const fallbackProject = fallbackMatch?.[1];
if (!fallbackProject) {
  fail('src/firebase/config.ts no longer exposes a FALLBACK projectId — update this script.');
}

if (envProject && envProject !== deployProject) {
  fail(
    `DEFINITE MISMATCH: .firebaserc deploys to "${deployProject}" but this build reads "${envProject}". ` +
      `Rules would land on the wrong project. Point one at the other before running firebase deploy.`
  );
}

if (!envProject && fallbackProject !== deployProject) {
  warn(
    `NOTE: no NEXT_PUBLIC_FIREBASE_CONFIG found, so the app would read the demo fallback ` +
      `"${fallbackProject}" while firebase deploy targets "${deployProject}". ` +
      `Fine if intentional (seed/rules work on ${deployProject}); wrong if you expected the ` +
      `running app to be protected by these rules.`
  );
}

console.log(
  `[project-alignment] deploy=${deployProject} app=${envProject ?? `${fallbackProject} (fallback)`} ✓`
);
