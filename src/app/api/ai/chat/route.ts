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

    const guardedMessages: ChatMessage[] = [
      { role: 'system', content: buildShuleSystemPrompt(session.role) },
    ]

    for (const msg of messages as Array<{ role: 'user' | 'assistant'; content: string }>) {
      const inspection = inspectPromptSecurity(msg.content)
      if (!inspection.safe) {
        return NextResponse.json(
          {
            error: `Blocked by Shule Altra AI security policy: ${inspection.reason}`,
            code: 'PROMPT_INJECTION_BLOCKED',
            category: inspection.category,
          },
          { status: 400 }
        )
      }
      guardedMessages.push({
        role: msg.role,
        content:
          msg.role === 'user'
            ? wrapUntrustedInput('user_message', inspection.normalized)
            : inspection.normalized,
      })
    }

    const safeTemperature = typeof temperature === 'number' ? Math.min(Math.max(temperature, 0), 0.7) : 0.3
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
    })
  } catch {
    return NextResponse.json({ error: 'AI generation failed. Try again later.' }, { status: 503 })
  }
}
