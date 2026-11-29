import { NextResponse } from 'next/server'
import { serverSession } from '@/lib/auth/server-session'
import { DEMO_MODE } from '@/lib/demo/config'

/**
 * Authenticated server-side proxy for dispatching school events to the EC2 n8n hub
 * when no per-school custom Firestore webhook override is configured.
 */
export async function POST(req: Request) {
  if (DEMO_MODE) {
    return NextResponse.json({ error: 'Automation dispatch is unavailable in demo mode.' }, { status: 403 })
  }

  const session = await serverSession()
  if (!session) {
    return NextResponse.json({ error: 'Sign in to dispatch school events.' }, { status: 401 })
  }

  const n8nWebhookUrl = process.env.N8N_AI_WEBHOOK_URL?.trim()
  if (!n8nWebhookUrl) {
    return NextResponse.json({ error: 'n8n hub is not configured.' }, { status: 503 })
  }

  try {
    const body = await req.json()
    const { eventType, schoolId, data, notifyOwner } = body ?? {}

    if (typeof eventType !== 'string' || eventType.trim().length === 0 || eventType.trim().length > 60) {
      return NextResponse.json({ error: 'Invalid eventType.' }, { status: 400 })
    }

    const cleanEventType = eventType.trim()
    const cleanSchoolId =
      typeof schoolId === 'string' && schoolId.trim() ? schoolId.trim().slice(0, 64) : 'school-001'

    const n8nRes = await fetch(n8nWebhookUrl, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-Shule-Event': cleanEventType,
      },
      body: JSON.stringify({
        mode: 'event',
        schoolId: cleanSchoolId,
        role: session.role,
        actor: session.sub || 'staff',
        eventType: cleanEventType,
        notifyOwner: notifyOwner !== false,
        timestamp: new Date().toISOString(),
        data: data && typeof data === 'object' ? data : {},
      }),
      signal: AbortSignal.timeout(8000),
    })

    if (!n8nRes.ok) {
      return NextResponse.json({ error: 'n8n webhook rejected event.' }, { status: 502 })
    }

    return NextResponse.json({
      success: true,
      provider: 'n8n-ec2',
      eventType: cleanEventType,
    })
  } catch {
    return NextResponse.json({ error: 'Failed to reach n8n automation hub.' }, { status: 502 })
  }
}
