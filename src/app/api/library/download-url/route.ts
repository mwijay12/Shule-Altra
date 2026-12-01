import { NextResponse } from 'next/server';
import { serverSession } from '@/lib/auth/server-session';
import { DEMO_MODE } from '@/lib/demo/config';
import { createS3PresignedUrl, getS3MaktabaConfig } from '@/lib/aws/s3-presign';

export async function GET(req: Request) {
  if (DEMO_MODE) {
    return NextResponse.json(
      { error: 'S3 downloads are disabled in demo mode.' },
      { status: 403 }
    );
  }

  const session = await serverSession();
  if (!session) {
    return NextResponse.json({ error: 'Sign in to access Maktaba files.' }, { status: 401 });
  }

  const s3 = getS3MaktabaConfig();
  if (!s3.configured) {
    return NextResponse.json(
      { error: 'AWS S3 Maktaba storage is not configured on this server.' },
      { status: 503 }
    );
  }

  const url = new URL(req.url);
  const key = (url.searchParams.get('key') || '').trim();
  if (
    !key ||
    !key.startsWith('shule-altra/maktaba/') ||
    key.includes('..') ||
    key.length > 400
  ) {
    return NextResponse.json({ error: 'Invalid Maktaba file key.' }, { status: 400 });
  }

  const downloadUrl = createS3PresignedUrl({
    method: 'GET',
    bucket: s3.bucket,
    region: s3.region,
    key,
    accessKeyId: s3.accessKeyId,
    secretAccessKey: s3.secretAccessKey,
    sessionToken: s3.sessionToken,
    expiresInSeconds: 900,
  });

  return NextResponse.json({
    success: true,
    downloadUrl,
    expiresInSeconds: 900,
  });
}
