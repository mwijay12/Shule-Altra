/** Mounts the three artefacts outside the story, to prove they stand alone. */
import React from 'react';
import { MarksArtefact, ReceiptArtefact, RegisterArtefact } from '@/components/landing/day-artefacts';

export function DayArtefactsBundle() {
  return (
    <div>
      <RegisterArtefact />
      <MarksArtefact />
      <ReceiptArtefact />
    </div>
  );
}
