import { NextResponse } from 'next/server';
import { serverSession } from '@/lib/auth/server-session';
import { DEMO_MODE } from '@/lib/demo/config';
import { createS3PresignedUrl, getS3MaktabaConfig } from '@/lib/aws/s3-presign';

const ALLOWED_LEVELS = new Set([
  'Form 1',
  'Form 2',
  'Form 3',
  'Form 4',
  'FTNA',
  'CSEE',
  'ACSEE',
  'General',
]);

const ALLOWED_CATEGORIES = new Set([
  'past_paper',
  'marking_scheme',
  'notes',
  'timetable',
]);

export async function POST(req: Request) {
  if (DEMO_MODE) {
    return NextResponse.json(
      { error: 'S3 uploads are disabled in demo mode.' },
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

  const s3 = getS3MaktabaConfig();
  if (!s3.configured) {
    return NextResponse.json(
      { error: 'AWS S3 Maktaba storage is not configured on this server.' },
      { status: 503 }
    );
  }

  try {
    const body = await req.json();
    const { filename, contentType, sizeBytes, examLevel, category } = body ?? {};

    if (typeof filename !== 'string' || !filename.trim()) {
      return NextResponse.json({ error: 'Filename is required.' }, { status: 400 });
    }
    const cleanContentType =
      typeof contentType === 'string' && contentType.trim()
        ? contentType.trim().toLowerCase()
        : 'application/pdf';
    if (cleanContentType !== 'application/pdf') {
      return NextResponse.json(
        { error: 'Only PDF documents are permitted in Maktaba.' },
        { status: 400 }
      );
    }
    if (typeof sizeBytes !== 'number' || !Number.isFinite(sizeBytes) || sizeBytes <= 0 || sizeBytes > 25 * 1024 * 1024) {
      return NextResponse.json(
        { error: 'File size must be between 1 byte and 25 MB.' },
        { status: 400 }
      );
    }

    const level = ALLOWED_LEVELS.has(examLevel) ? String(examLevel) : 'General';
    const cat = ALLOWED_CATEGORIES.has(category) ? String(category) : 'past_paper';
    const safeSlug = filename
      .trim()
      .toLowerCase()
      .replace(/\.pdf$/i, '')
      .replace(/[^a-z0-9_-]+/g, '-')
      .replace(/^-+|-+$/g, '')
      .slice(0, 64) || 'document';

    const fileKey = `shule-altra/maktaba/${cat}/${level.toLowerCase().replace(/\s+/g, '-')}/${Date.now()}-${safeSlug}.pdf`;
    const uploadUrl = createS3PresignedUrl({
      method: 'PUT',
      bucket: s3.bucket,
      region: s3.region,
      key: fileKey,
      accessKeyId: s3.accessKeyId,
      secretAccessKey: s3.secretAccessKey,
      sessionToken: s3.sessionToken,
      expiresInSeconds: 600,
      contentType: 'application/pdf',
    });

    return NextResponse.json({
      success: true,
      fileKey,
      uploadUrl,
      region: s3.region,
      bucket: s3.bucket,
    });
  } catch {
    return NextResponse.json({ error: 'Invalid upload request.' }, { status: 400 });
  }
}
