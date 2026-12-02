import crypto from 'node:crypto';
import { NextResponse } from 'next/server';
import { serverSession } from '@/lib/auth/server-session';
import { DEMO_MODE } from '@/lib/demo/config';

const ALLOWED_LEVELS = new Set([
  'Form 1',
  'Form 2',
  'Form 3',
  'Form 4',
  'Form 1–4',
  'FTNA',
  'CSEE',
  'ACSEE',
  'General',
]);

const ALLOWED_CATEGORIES = new Set([
  'past_paper',
  'marking_scheme',
  'notes',
  'syllabus',
  'timetable',
]);

/**
 * Mints signed Cloudinary upload parameters (forever-free tier) for Maktaba PDFs
 * and revision materials. Falls back cleanly to the configured unsigned upload
 * preset if server-side API secrets are not set.
 */
export async function POST(req: Request) {
  if (DEMO_MODE) {
    return NextResponse.json(
      { error: 'Cloud uploads are disabled in demo mode.' },
      { status: 403 }
    );
  }

  const session = await serverSession();
  if (!session || !['ADMIN', 'TEACHER', 'SUPER_ADMIN'].includes(session.role.toUpperCase())) {
    return NextResponse.json(
      { error: 'Only teachers and administrators can upload Maktaba files.' },
      { status: 403 }
    );
  }

  const cloudName = (process.env.NEXT_PUBLIC_CLOUDINARY_CLOUD_NAME ?? '').trim();
  const apiKey = (process.env.CLOUDINARY_API_KEY ?? '').trim();
  const apiSecret = (process.env.CLOUDINARY_API_SECRET ?? '').trim();
  const unsignedPreset = (process.env.NEXT_PUBLIC_CLOUDINARY_UPLOAD_PRESET ?? '').trim();

  if (!cloudName) {
    return NextResponse.json(
      {
        error:
          'Cloudinary is not configured. Set NEXT_PUBLIC_CLOUDINARY_CLOUD_NAME in your environment variables.',
      },
      { status: 503 }
    );
  }

  try {
    const body = await req.json();
    const { sizeBytes, examLevel, category } = body ?? {};

    if (
      typeof sizeBytes === 'number' &&
      (!Number.isFinite(sizeBytes) || sizeBytes <= 0 || sizeBytes > 10 * 1024 * 1024)
    ) {
      return NextResponse.json(
        { error: 'Cloudinary free-tier files must be 10 MB or smaller.' },
        { status: 400 }
      );
    }

    const levelSlug = (ALLOWED_LEVELS.has(examLevel) ? String(examLevel) : 'general')
      .toLowerCase()
      .replace(/[^a-z0-9]+/g, '-')
      .replace(/^-+|-+$/g, '');
    const catSlug = ALLOWED_CATEGORIES.has(category) ? String(category) : 'past_paper';
    const folder = `shule-altra/maktaba/${catSlug}/${levelSlug || 'general'}`;
    const uploadUrl = `https://api.cloudinary.com/v1_1/${encodeURIComponent(cloudName)}/auto/upload`;

    // Preferred path: signed server upload (API secret never leaves the server).
    if (apiKey && apiSecret) {
      const timestamp = Math.floor(Date.now() / 1000);
      const toSign = `folder=${folder}&timestamp=${timestamp}${apiSecret}`;
      const signature = crypto.createHash('sha1').update(toSign).digest('hex');

      return NextResponse.json({
        success: true,
        mode: 'signed',
        cloudName,
        uploadUrl,
        apiKey,
        timestamp,
        signature,
        folder,
      });
    }

    // Fallback: existing unsigned upload preset already used for school media.
    if (unsignedPreset) {
      return NextResponse.json({
        success: true,
        mode: 'unsigned',
        cloudName,
        uploadUrl,
        uploadPreset: unsignedPreset,
        folder,
      });
    }

    return NextResponse.json(
      {
        error:
          'Set CLOUDINARY_API_KEY + CLOUDINARY_API_SECRET (or NEXT_PUBLIC_CLOUDINARY_UPLOAD_PRESET) to enable uploads.',
      },
      { status: 503 }
    );
  } catch {
    return NextResponse.json({ error: 'Invalid upload preparation request.' }, { status: 400 });
  }
}
