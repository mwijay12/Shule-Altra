'use client';

/**
 * The signed-in school's academic level, resolved live from its identity
 * document. Pages use it to drive class lists, subject filters, default
 * classes and labels so a Primary or A-Level school never sees Form 1–4
 * hard-coded anywhere.
 */

import { useMemo } from 'react';
import { doc } from 'firebase/firestore';
import { useDoc, useFirestore, useMemoFirebase } from '@/firebase';
import { useAuth } from '@/hooks/use-auth';
import { resolveLevel, type LevelProfile } from './level';

export function useSchoolLevel(): LevelProfile {
  const db = useFirestore();
  const { schoolId } = useAuth();
  const identityRef = useMemoFirebase(
    () => doc(db, 'schools', schoolId || 'school-001', 'config', 'identity'),
    [db, schoolId]
  );
  const { data: identity } = useDoc(identityRef);
  return useMemo(() => resolveLevel(identity), [identity]);
}
