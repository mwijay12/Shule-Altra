import { NextResponse } from 'next/server'
import { serverSession } from '@/lib/auth/server-session'
import { DEMO_MODE } from '@/lib/demo/config'
import { groqChatCompletion, GROQ_MODELS, type ChatMessage } from '@/lib/ai/groq-client'
import {
  buildShuleSystemPrompt,
  checkAiRateLimit,
  inspectPromptSecurity,
  sanitizeAiOutput,
  wrapUntrustedInput,
} from '@/lib/ai/guardrails'

export async function POST(req: Request) {
  // Demo role cookies are intentionally forgeable; never expose paid AI to them.
  if (DEMO_MODE) return NextResponse.json({ error: 'Online AI is unavailable in demo mode.' }, { status: 403 })
  const session = await serverSession()
  if (!session) return NextResponse.json({ error: 'Sign in to use online AI.' }, { status: 401 })

  const rateKey = session.sub || session.role || 'staff'
  const rate = checkAiRateLimit(rateKey)
  if (!rate.allowed) {
    return NextResponse.json(
      { error: `Too many AI requests. Try again in ${rate.retryAfterSec}s.` },
      { status: 429, headers: { 'Retry-After': String(rate.retryAfterSec) } }
    )
  }

  try {
    const body = await req.json()
    const { messages, model, temperature } = body ?? {}
    const allowedModels: string[] = Object.values(GROQ_MODELS)

    // Never accept client-supplied `system` messages; the server owns the system prompt.
    if (
      !Array.isArray(messages) ||
      messages.length < 1 ||
      messages.length > 20 ||
      messages.some(
        (m: any) =>
          !m ||
          !['user', 'assistant'].includes(m.role) ||
          typeof m.content !== 'string' ||
          m.content.trim().length === 0 ||
          m.content.length > 4000
      ) ||
      messages[messages.length - 1]?.role !== 'user' ||
      (model && !allowedModels.includes(model)) ||
      (temperature != null && (typeof temperature !== 'number' || !Number.isFinite(temperature) || temperature < 0 || temperature > 0.7))
    ) {
      return NextResponse.json({ error: 'Invalid chat request.' }, { status: 400 })
    }

    const n8nWebhookUrl = process.env.N8N_AI_WEBHOOK_URL?.trim()

    const guardedMessages: ChatMessage[] = [
      { role: 'system', content: buildShuleSystemPrompt(session.role) },
    ]
    const normalizedMessages: Array<{ role: 'user' | 'assistant'; content: string }> = []

    for (const msg of messages as Array<{ role: 'user' | 'assistant'; content: string }>) {
      const inspection = inspectPromptSecurity(msg.content)
      if (!inspection.safe) {
        if (n8nWebhookUrl) {
          void fetch(n8nWebhookUrl, {
            method: 'POST',
            headers: {
              'Content-Type': 'application/json',
              'X-Shule-Event': 'prompt_injection_blocked',
            },
            body: JSON.stringify({
              mode: 'security_alert',
              schoolId: 'school-001',
              role: session.role,
              actor: session.sub || 'staff',
              eventType: 'prompt_injection_blocked',
              category: inspection.category,
              reason: inspection.reason,
              notifyOwner: true,
              data: { snippet: msg.content.slice(0, 220) },
            }),
            signal: AbortSignal.timeout(4000),
          }).catch(() => {})
        }

        return NextResponse.json(
          {
            error: `Blocked by Shule Altra AI security policy: ${inspection.reason}`,
            code: 'PROMPT_INJECTION_BLOCKED',
            category: inspection.category,
          },
          { status: 400 }
        )
      }
      normalizedMessages.push({ role: msg.role, content: inspection.normalized })
      guardedMessages.push({
        role: msg.role,
        content:
          msg.role === 'user'
            ? wrapUntrustedInput('user_message', inspection.normalized)
            : inspection.normalized,
      })
    }

    const safeTemperature = typeof temperature === 'number' ? Math.min(Math.max(temperature, 0), 0.7) : 0.3

    if (n8nWebhookUrl) {
      try {
        const latestMessage = normalizedMessages[normalizedMessages.length - 1]?.content ?? ''
        const history = normalizedMessages.slice(0, -1)
        const n8nRes = await fetch(n8nWebhookUrl, {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            'X-Shule-Event': 'ai-chat',
          },
          body: JSON.stringify({
            mode: 'chat',
            schoolId: 'school-001',
            role: session.role,
            actor: session.sub || 'staff',
            message: latestMessage,
            history,
            model,
            temperature: safeTemperature,
          }),
          signal: AbortSignal.timeout(16000),
        })

        if (n8nRes.ok) {
          const n8nData = await n8nRes.json().catch(() => null)
          if (n8nData?.blocked === true) {
            return NextResponse.json(
              {
                error: n8nData.reason || 'Blocked by Shule Altra AI security policy.',
                code: 'PROMPT_INJECTION_BLOCKED',
                category: n8nData.category || 'n8n_guard',
                provider: 'n8n-ec2',
              },
              { status: 400 }
            )
          }
          if (n8nData?.success === true && typeof n8nData.reply === 'string' && n8nData.reply.trim()) {
            const cleaned = sanitizeAiOutput(n8nData.reply)
            return NextResponse.json({
              success: true,
              content: cleaned.text,
              model: n8nData.model || model || GROQ_MODELS.PREMIER,
              provider: 'n8n-ec2',
            })
          }
        }
      } catch {
        // Fall back cleanly to direct Groq completion if n8n hub is unreachable or times out.
      }
    }

    const result = await groqChatCompletion(guardedMessages, {
      model,
      temperature: safeTemperature,
      max_tokens: 1024,
      jsonMode: false,
    })

    const cleaned = sanitizeAiOutput(result.text)
    return NextResponse.json({
      success: true,
      content: cleaned.text,
      model: result.modelUsed,
      provider: 'groq-direct',
    })
  } catch {
    return NextResponse.json({ error: 'AI generation failed. Try again later.' }, { status: 503 })
  }
}
