"use client"

import * as React from "react"
import { useState, useEffect } from "react"
import { useRouter, useSearchParams } from "next/navigation"
import { Lock, Mail, ChevronRight, Loader2, AlertCircle } from "lucide-react"
import { useAuth as useFirebaseId } from "@/firebase"
import { signInWithEmailAndPassword, onAuthStateChanged } from "firebase/auth"
import { signInWithGoogle, googleSignInError } from "@/hooks/use-auth"
import { BrandMark } from "@/components/brand/logo"
import GradientASCII from "@/components/GradientASCII"
import { DEMO_EMAIL, DEMO_PASSWORD } from "@/lib/demo/account"

/**
 * `/login` reads `?demo=1`, which opts the route into client-side rendering.
 * Next requires that read to sit under a Suspense boundary, otherwise the
 * production build fails prerendering the page (the dev server never says so).
 * The fallback is the same dark card, so a slow hydration shows the form's
 * shape rather than a white flash.
 */
function LoginForm() {
  const auth = useFirebaseId()
  const [email, setEmail] = useState("")
  const [password, setPassword] = useState("")
  const [loading, setLoading] = useState(false)
  const [googleLoading, setGoogleLoading] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const router = useRouter()
  const searchParams = useSearchParams()
  const demoRequested = searchParams.get("demo") === "1"
  const autoDemo = demoRequested && searchParams.get("auto") === "1"

  // Every "Open the demo" link on the landing page lands here with `?demo=1`.
  // Filling both fields from the one config file is the difference between a
  // button that works and a visitor retyping a credential they cannot select
  // on a phone. `?demo=1&auto=1` signs in without a tap, for a kiosk or a
  // projector; it is the same public account either way.
  useEffect(() => {
    if (!demoRequested) return
    setEmail((current) => current || DEMO_EMAIL)
    setPassword((current) => current || DEMO_PASSWORD)
  }, [demoRequested])

  useEffect(() => {
    const unsubscribe = onAuthStateChanged(auth, (user) => {
      if (user) {
        router.replace("/dashboard")
      }
    })
    return () => unsubscribe()
  }, [auth, router])

  // `?demo=1&auto=1` is the kiosk path: the same public account, signed in
  // without a tap. It is a flag on a link, never a stored session.
  const autoRan = React.useRef(false)
  useEffect(() => {
    if (!autoDemo || autoRan.current) return
    autoRan.current = true
    setLoading(true)
    signInWithEmailAndPassword(auth, DEMO_EMAIL, DEMO_PASSWORD)
      .then(() => router.replace("/dashboard"))
      .catch(() => {
        setError("The demo account did not open. Fill the credential in by hand.")
        setLoading(false)
      })
  }, [autoDemo, auth, router])

  const handleLogin = async (e: React.FormEvent) => {
    e.preventDefault()
    setLoading(true)
    setError(null)

    try {
      await signInWithEmailAndPassword(auth, email.trim(), password)
    } catch {
      setError("Vitambulisho siyo sahihi. Hakiki Email na Password.")
      setLoading(false)
    }
  }

  const handleGoogleLogin = async () => {
    setGoogleLoading(true)
    setError(null)
    try {
      await signInWithGoogle()
      router.replace("/dashboard")
    } catch (err) {
      setError(googleSignInError(err))
      setGoogleLoading(false)
    }
  }

  return (
    <div className="relative min-h-screen overflow-hidden bg-[#090C15] text-slate-50 selection:bg-sky-400/30">
      {/* React Bits GradientASCII Luminous Horizon Backdrop */}
      <div className="pointer-events-auto absolute inset-x-0 top-0 h-[62vh] min-h-[420px]">
        <GradientASCII
          colors={["#1e3fd8", "#f6f8ff", "#a5d8ff", "#38bdf8"]}
          shape="horizon"
          characters=" =+xX0S8#@"
          cellSize={18}
          density={0.8}
          grain={0.08}
          glow={0.22}
          clickEffect="wave"
        />
        <div className="pointer-events-none absolute inset-0 bg-gradient-to-b from-transparent via-[#090C15]/45 to-[#090C15]" />
      </div>

      {/* Minimal Top Brand Header */}
      <header className="relative z-10 mx-auto flex max-w-5xl items-center justify-between px-6 py-6">
        <div className="flex items-center gap-3">
          <BrandMark size={34} radius={10} />
          <span className="font-headline text-lg font-bold tracking-tight text-white drop-shadow-sm">
            Shule Altra
          </span>
        </div>
        <span className="rounded-full border border-white/15 bg-white/10 px-3 py-1 text-[11px] font-semibold uppercase tracking-[0.16em] text-slate-100">
          Staff Portal
        </span>
      </header>

      {/* Main Sign-In Stage */}
      <main className="relative z-10 mx-auto flex min-h-[calc(100vh-88px)] max-w-md flex-col justify-end px-6 pb-14 pt-28 sm:justify-center sm:pt-36">
        <div className="space-y-3">
          <h1 className="font-headline text-4xl font-bold leading-[1.06] tracking-[-0.03em] text-white sm:text-[42px]">
            School operations,
            <br />
            typed in clarity.
          </h1>
          <p className="text-[15px] leading-relaxed text-slate-400">
            Sign in with your verified school staff account to manage attendance,
            finance, NECTA analytics, and AI operations.
          </p>
        </div>

        <form onSubmit={handleLogin} className="mt-8 space-y-4">
          <div className="relative">
            <Mail className="pointer-events-none absolute left-4 top-1/2 h-4 w-4 -translate-y-1/2 text-slate-400" />
            <input
              id="email"
              type="email"
              autoComplete="email"
              placeholder={demoRequested ? DEMO_EMAIL : "Official school email"}
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              required
              className="h-13 w-full rounded-2xl border border-white/10 bg-[#121726] pl-11 pr-4 text-sm font-medium text-white placeholder:text-slate-400 transition focus:border-sky-400/70 focus:outline-none focus:ring-2 focus:ring-sky-400/20"
            />
          </div>

          <div className="relative">
            <Lock className="pointer-events-none absolute left-4 top-1/2 h-4 w-4 -translate-y-1/2 text-slate-400" />
            <input
              id="password"
              type="password"
              autoComplete="current-password"
              placeholder={demoRequested ? "Demo password" : "Password"}
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              required
              className="h-13 w-full rounded-2xl border border-white/10 bg-[#121726] pl-11 pr-4 text-sm font-medium text-white placeholder:text-slate-400 transition focus:border-sky-400/70 focus:outline-none focus:ring-2 focus:ring-sky-400/20"
            />
          </div>

          {error && (
            <div
              role="alert"
              className="flex items-center gap-2.5 rounded-xl border border-red-500/35 bg-red-500/10 px-4 py-3 text-xs font-medium text-red-200"
            >
              <AlertCircle className="h-4 w-4 shrink-0 text-red-400" />
              <span>{error}</span>
            </div>
          )}

          {demoRequested && (
            <p className="text-[11px] leading-relaxed text-white/45">
              Demo school filled in from the landing page: {DEMO_EMAIL}. It opens invented data
              only, and nothing you type is stored.
            </p>
          )}

          <div className="space-y-3 pt-2">
            {/* Bright crisp white stadium pill primary button */}
            <button
              type="submit"
              disabled={loading || googleLoading}
              className="flex h-13 w-full items-center justify-center gap-2 rounded-full bg-slate-50 px-6 text-[15px] font-bold text-[#090C15] shadow-lg transition hover:bg-white active:scale-[0.99] disabled:opacity-60"
            >
              {loading ? (
                <Loader2 className="h-5 w-5 animate-spin" />
              ) : (
                <>
                  <span>Sign in</span>
                  <ChevronRight className="h-4 w-4" />
                </>
              )}
            </button>

            {/* Sleek dark charcoal stadium pill secondary button */}
            <button
              type="button"
              onClick={handleGoogleLogin}
              disabled={loading || googleLoading}
              className="flex h-13 w-full items-center justify-center gap-3 rounded-full border border-white/10 bg-[#1A1F2E] px-6 text-[14px] font-semibold text-slate-100 transition hover:bg-[#22283B] active:scale-[0.99] disabled:opacity-60"
            >
              {googleLoading ? (
                <Loader2 className="h-5 w-5 animate-spin" />
              ) : (
                <>
                  <svg className="h-4 w-4" viewBox="0 0 24 24" aria-hidden="true">
                    <path fill="#4285F4" d="M23.5 12.3c0-.9-.1-1.5-.2-2.2H12v4.1h6.6c-.1 1.1-.8 2.8-2.4 3.9l-.1.2 3.5 2.7.2.1c2.3-2.1 3.7-5.2 3.7-8.8z" />
                    <path fill="#34A853" d="M12 24c3.2 0 5.9-1.1 7.8-2.9l-3.7-2.9c-1 .7-2.3 1.2-4.1 1.2-3.1 0-5.8-2.1-6.7-5l-.2.1-3.6 2.8-.1.2C3.4 21.3 7.4 24 12 24z" />
                    <path fill="#FBBC05" d="M5.3 14.4c-.2-.7-.4-1.5-.4-2.4s.1-1.7.4-2.4V9.4L1.5 6.5l-.1.1C.5 8.2 0 10 0 12s.5 3.8 1.4 5.4l3.9-3z" />
                    <path fill="#EA4335" d="M12 4.7c2.2 0 3.7.9 4.5 1.7l3.3-3.2C17.9 1.2 15.2 0 12 0 7.4 0 3.4 2.7 1.4 6.6l3.9 3C6.2 6.8 8.9 4.7 12 4.7z" />
                  </svg>
                  <span>Continue with Google</span>
                </>
              )}
            </button>
          </div>
        </form>
      </main>
    </div>
  )
}

export default function LoginPage() {
  return (
    <React.Suspense
      fallback={
        <div className="grid min-h-screen place-items-center bg-[#090C15] text-sm text-white/50">
          Loading the sign-in form
        </div>
      }
    >
      <LoginForm />
    </React.Suspense>
  )
}
