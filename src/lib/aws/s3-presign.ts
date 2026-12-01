import crypto from 'node:crypto';

export interface PresignParams {
  method: 'GET' | 'PUT';
  bucket: string;
  region: string;
  key: string;
  accessKeyId: string;
  secretAccessKey: string;
  sessionToken?: string;
  expiresInSeconds?: number;
  contentType?: string;
}

function hmacSha256(key: Buffer | string, data: string): Buffer {
  return crypto.createHmac('sha256', key).update(data, 'utf8').digest();
}

function sha256Hex(data: string): string {
  return crypto.createHash('sha256').update(data, 'utf8').digest('hex');
}

function encodeRfc3986(value: string): string {
  return encodeURIComponent(value).replace(
    /[!'()*]/g,
    (ch) => `%${ch.charCodeAt(0).toString(16).toUpperCase()}`
  );
}

/**
 * Zero-dependency AWS Signature V4 S3 presigned URL generator for eu-north-1.
 * Keeps AWS credentials strictly server-side so Web & Mobile clients upload or
 * stream Maktaba PDFs directly to/from S3 without ever holding IAM keys.
 */
export function createS3PresignedUrl(params: PresignParams): string {
  const {
    method,
    bucket,
    region,
    key,
    accessKeyId,
    secretAccessKey,
    sessionToken,
    expiresInSeconds = 900,
    contentType,
  } = params;

  const cleanKey = key.replace(/^\/+/, '');
  const host = `${bucket}.s3.${region}.amazonaws.com`;
  const canonicalUri = `/${cleanKey.split('/').map(encodeRfc3986).join('/')}`;

  const now = new Date();
  const amzDate = now.toISOString().replace(/[:-]|\.\d{3}/g, '');
  const dateStamp = amzDate.slice(0, 8);
  const credentialScope = `${dateStamp}/${region}/s3/aws4_request`;

  const signedHeaders = contentType && method === 'PUT' ? 'content-type;host' : 'host';
  const canonicalHeaders =
    contentType && method === 'PUT'
      ? `content-type:${contentType.trim()}\nhost:${host}\n`
      : `host:${host}\n`;

  const queryEntries: Array<[string, string]> = [
    ['X-Amz-Algorithm', 'AWS4-HMAC-SHA256'],
    ['X-Amz-Credential', `${accessKeyId}/${credentialScope}`],
    ['X-Amz-Date', amzDate],
    ['X-Amz-Expires', String(Math.max(60, Math.min(expiresInSeconds, 3600)))],
    ['X-Amz-SignedHeaders', signedHeaders],
  ];
  if (sessionToken) {
    queryEntries.push(['X-Amz-Security-Token', sessionToken]);
  }
  queryEntries.sort((a, b) => a[0].localeCompare(b[0]));

  const canonicalQuery = queryEntries
    .map(([k, v]) => `${encodeRfc3986(k)}=${encodeRfc3986(v)}`)
    .join('&');

  const canonicalRequest = [
    method,
    canonicalUri,
    canonicalQuery,
    canonicalHeaders,
    signedHeaders,
    'UNSIGNED-PAYLOAD',
  ].join('\n');

  const stringToSign = [
    'AWS4-HMAC-SHA256',
    amzDate,
    credentialScope,
    sha256Hex(canonicalRequest),
  ].join('\n');

  const kDate = hmacSha256(`AWS4${secretAccessKey}`, dateStamp);
  const kRegion = hmacSha256(kDate, region);
  const kService = hmacSha256(kRegion, 's3');
  const kSigning = hmacSha256(kService, 'aws4_request');
  const signature = crypto
    .createHmac('sha256', kSigning)
    .update(stringToSign, 'utf8')
    .digest('hex');

  return `https://${host}${canonicalUri}?${canonicalQuery}&X-Amz-Signature=${signature}`;
}

export function getS3MaktabaConfig() {
  const region = process.env.AWS_REGION?.trim() || 'eu-north-1';
  const bucket =
    process.env.AWS_S3_MAKTABA_BUCKET?.trim() ||
    'mwijay-altraware-backups-443682448928';
  const accessKeyId = process.env.AWS_ACCESS_KEY_ID?.trim() || '';
  const secretAccessKey = process.env.AWS_SECRET_ACCESS_KEY?.trim() || '';
  const sessionToken = process.env.AWS_SESSION_TOKEN?.trim() || undefined;

  return {
    region,
    bucket,
    accessKeyId,
    secretAccessKey,
    sessionToken,
    configured: Boolean(bucket && accessKeyId && secretAccessKey),
  };
}
