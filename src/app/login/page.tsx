"use client"

import * as React from "react"
import { useState, useEffect } from "react"
import { useRouter, useSearchParams } from "next/navigation"
import {
  AlertCircle,
  ArrowUpRight,
  Check,
  ChevronRight,
  Eye,
  EyeOff,
  Loader2,
  Lock,
  Mail,
  ShieldCheck,
} from "lucide-react"
import { useAuth as useFirebaseId } from "@/firebase"
import { signInWithEmailAndPassword, onAuthStateChanged } from "firebase/auth"
import { signInWithGoogle, googleSignInError } from "@/hooks/use-auth"
import { BrandMark } from "@/components/brand/logo"
import GradientASCII from "@/components/GradientASCII"
import { DEMO_EMAIL, DEMO_PASSWORD } from "@/lib/demo/account"
import { DashboardLocaleProvider, useT } from "@/lib/i18n/locale-context"

/**
 * `/login` reads `?demo=1`, which opts the route into client-side rendering.
 * Next requires that read to sit under a Suspense boundary, otherwise the
 * production build fails prerendering the page (the dev server never says so).
 * The fallback is the same dark surface, so a slow hydration never flashes a
 * white screen over the sign-in journey.
 */
function LoginForm() {
  const auth = useFirebaseId()
  const t = useT()
  const [email, setEmail] = useState("")
  const [password, setPassword] = useState("")
  const [showPassword, setShowPassword] = useState(false)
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
        setError(t("Akaunti ya majaribio haikufunguka. Jaza vitambulisho mkono.", "The demo account did not open. Fill the credential in by hand."))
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
      setError(t("Vitambulisho siyo sahihi. Hakiki barua pepe nenosiri.", "Those credentials are not correct. Check your email and password."))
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
    <div className="relative min-h-[100dvh] overflow-x-hidden bg-[#080b14] text-slate-50 selection:bg-sky-400/30">
      {/* Luminous ASCII horizon: decorative only, never in front of the form. */}
      <div aria-hidden="true" className="pointer-events-none absolute inset-0 overflow-hidden">
        <div className="absolute inset-0 bg-[radial-gradient(circle_at_75%_18%,rgba(79,70,229,0.18),transparent_32%),linear-gradient(180deg,#0b1020_0%,#080b14_72%)]" />
        <div className="absolute inset-x-0 top-0 h-[66vh] min-h-[430px] opacity-90">
          <GradientASCII
            colors={["#243fcb", "#f6f8ff", "#a5d8ff", "#38bdf8"]}
            shape="horizon"
            characters=" =+xX0S8#@"
            cellSize={18}
            density={0.76}
            grain={0.08}
            glow={0.2}
            clickEffect="none"
          />
          <div className="absolute inset-0 bg-gradient-to-b from-transparent via-[#080b14]/45 to-[#080b14]" />
        </div>
        <div className="absolute -right-40 top-[34%] h-[420px] w-[620px] rounded-full bg-indigo-500/10 blur-[120px]" />
        <div className="absolute -left-48 bottom-[-18%] h-[440px] w-[680px] rounded-full bg-sky-500/[0.07] blur-[130px]" />
        <div className="absolute inset-0 opacity-[0.035] [background-image:linear-gradient(rgba(255,255,255,0.7)_1px,transparent_1px),linear-gradient(90deg,rgba(255,255,255,0.7)_1px,transparent_1px)] [background-size:72px_72px]" />
      </div>

      <header className="relative z-10 mx-auto flex max-w-7xl items-center justify-between px-6 py-5 sm:px-8 lg:px-10">
        <div className="flex items-center gap-3">
          <BrandMark size={42} radius={14} />
          <div className="leading-none">
            <p className="font-headline text-[18px] font-bold tracking-[-0.02em] text-white">Shule Altra</p>
            <p className="mt-1.5 text-[10px] font-semibold uppercase tracking-[0.18em] text-white/45">{t("Jukwaa la uendeshaji wa shule", "School operations platform")}</p>
          </div>
        </div>
        <div className="flex items-center gap-2 rounded-full border border-white/10 bg-white/[0.06] px-3 py-2 text-[10px] font-semibold uppercase tracking-[0.14em] text-white/65 sm:px-3.5">
          <ShieldCheck className="h-3.5 w-3.5 text-sky-300" aria-hidden="true" />
          <span>{t("Ufikiaji salama wa wafanyakazi", "Secure staff access")}</span>
        </div>
      </header>

      <main className="relative z-10 mx-auto grid min-h-[calc(100dvh-82px)] max-w-7xl items-center gap-10 px-6 pb-12 pt-7 sm:px-8 lg:grid-cols-[minmax(0,1fr)_minmax(400px,448px)] lg:gap-20 lg:px-10 lg:pb-16 lg:pt-5">
        <section className="hidden max-w-[620px] lg:block">
          <div className="mb-5 inline-flex items-center gap-2 rounded-full border border-sky-300/20 bg-sky-300/[0.07] px-3 py-1.5 text-[10px] font-semibold uppercase tracking-[0.2em] text-sky-200">
            <span className="h-1.5 w-1.5 rounded-full bg-sky-300 shadow-[0_0_14px_rgba(125,211,252,0.9)]" />
            {t("Tanzania · uendeshaji wa shule", "Tanzania · school operations")}
          </div>
          <h1 className="max-w-[600px] font-headline text-[clamp(3rem,5.5vw,5.4rem)] font-bold leading-[0.98] tracking-[-0.065em] text-white">
            {t("Mahali pamoja pa wazi kwa ", "One clear place for ")}<span className="bg-gradient-to-r from-sky-200 via-white to-indigo-200 bg-clip-text text-transparent">{t("kila siku ya shule.", "every school day.")}</span>
          </h1>
          <p className="mt-6 max-w-[500px] text-[16px] leading-7 text-slate-300/75">
            {t("Ingia ili kudumisha mahudhurio, ada, matokeo na nyaraka za shule yako zikitoka kwenye eneo kazi tulivu moja.", "Sign in to keep attendance, fees, results and the documents your school signs moving from one calm workspace.")}
          </p>

          <div className="mt-9 grid max-w-[560px] gap-3 sm:grid-cols-3">
            {[
              [t("Mahudhurio", "Attendance"), t("Funga sajili bila kufuatilia karatasi.", "Close the register without chasing paper.")],
              [t("Fedha", "Finance"), t("Linganisha kila malipo kwa uhakika.", "Reconcile every payment with confidence.")],
              [t("Tayari kwa NECTA", "NECTA ready"), t("Geuza alama kuwa ripoti wazi na ufahamu.", "Turn marks into clear reports and insight.")],
            ].map(([title, copy]) => (
              <div key={title} className="rounded-2xl border border-white/10 bg-white/[0.045] p-4">
                <div className="mb-4 grid h-7 w-7 place-items-center rounded-lg bg-white/10 text-sky-200">
                  <Check className="h-3.5 w-3.5" aria-hidden="true" />
                </div>
                <p className="text-[12px] font-semibold text-white">{title}</p>
                <p className="mt-1.5 text-[11px] leading-5 text-white/45">{copy}</p>
              </div>
            ))}
          </div>

          <div className="mt-9 flex items-center gap-3 text-[11px] text-white/40">
            <span className="flex -space-x-2" aria-hidden="true">
              <span className="grid h-7 w-7 place-items-center rounded-full border-2 border-[#0b1020] bg-sky-300/80 text-[10px] font-bold text-[#101827]">AD</span>
              <span className="grid h-7 w-7 place-items-center rounded-full border-2 border-[#0b1020] bg-violet-300/80 text-[10px] font-bold text-[#171127]">AC</span>
              <span className="grid h-7 w-7 place-items-center rounded-full border-2 border-[#0b1020] bg-emerald-300/80 text-[10px] font-bold text-[#10231e]">FM</span>
            </span>
            <span>{t("Imejengwa kwa wasimamizi, timu za taaluma na ofisi za fedha.", "Built for administrators, academic teams and finance offices.")}</span>
          </div>
        </section>

        <section className="w-full max-w-md justify-self-center lg:justify-self-end">
          <div className="rounded-[30px] border border-white/[0.13] bg-[#111827]/[0.92] p-5 shadow-[0_24px_90px_rgba(0,0,0,0.38)] sm:p-7">
            <div className="flex items-start justify-between gap-4">
              <div>
                <div className="mb-5 grid h-11 w-11 place-items-center rounded-2xl bg-white/[0.08] ring-1 ring-white/10">
                  <BrandMark size={32} radius={10} />
                </div>
                <p className="text-[10px] font-semibold uppercase tracking-[0.2em] text-sky-300/80">{t("Dirisha la wafanyakazi", "Staff portal")}</p>
                <h2 className="mt-2 font-headline text-[30px] font-bold tracking-[-0.04em] text-white">{t("Karibu tena.", "Welcome back.")}</h2>
                <p className="mt-2 text-[13px] leading-5 text-slate-400">{t("Tumia akaunti yako iliyothibitishwa ya shule kuendelea.", "Use your verified school account to continue.")}</p>
              </div>
              <ArrowUpRight className="mt-1 h-5 w-5 text-white/20" aria-hidden="true" />
            </div>

            <form onSubmit={handleLogin} className="mt-7 space-y-4">
              <div>
                <label htmlFor="email" className="text-[11px] font-semibold text-slate-300">{t("Barua pepe rasmi ya shule", "Official school email")}</label>
                <div className="relative mt-2">
                  <Mail className="pointer-events-none absolute left-3.5 top-1/2 h-4 w-4 -translate-y-1/2 text-slate-500" aria-hidden="true" />
                  <input
                    id="email"
                    type="email"
                    autoComplete="email"
                    placeholder={demoRequested ? DEMO_EMAIL : "name@school.ac.tz"}
                    value={email}
                    onChange={(e) => setEmail(e.target.value)}
                    required
                    className="h-12 w-full rounded-xl border border-white/10 bg-[#0a101b]/80 pl-10 pr-3 text-[13px] font-medium text-white outline-none transition placeholder:text-slate-500 focus:border-sky-300/60 focus:ring-4 focus:ring-sky-300/10"
                  />
                </div>
              </div>

              <div>
                <label htmlFor="password" className="text-[11px] font-semibold text-slate-300">{t("Nenosiri", "Password")}</label>
                <div className="relative mt-2">
                  <Lock className="pointer-events-none absolute left-3.5 top-1/2 h-4 w-4 -translate-y-1/2 text-slate-500" aria-hidden="true" />
                  <input
                    id="password"
                    type={showPassword ? "text" : "password"}
                    autoComplete="current-password"
                    placeholder={demoRequested ? t("Nenosiri la majaribio", "Demo password") : t("Weka nenosiri lako", "Enter your password")}
                    value={password}
                    onChange={(e) => setPassword(e.target.value)}
                    required
                    className="h-12 w-full rounded-xl border border-white/10 bg-[#0a101b]/80 pl-10 pr-11 text-[13px] font-medium text-white outline-none transition placeholder:text-slate-500 focus:border-sky-300/60 focus:ring-4 focus:ring-sky-300/10"
                  />
                  <button
                    type="button"
                    onClick={() => setShowPassword((visible) => !visible)}
                    aria-label={showPassword ? t("Ficha nenosiri", "Hide password") : t("Onyesha nenosiri", "Show password")}
                    className="absolute right-2.5 top-1/2 grid h-8 w-8 -translate-y-1/2 place-items-center rounded-lg text-slate-500 transition hover:bg-white/10 hover:text-slate-200 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-sky-300/60"
                  >
                    {showPassword ? <EyeOff className="h-4 w-4" /> : <Eye className="h-4 w-4" />}
                  </button>
                </div>
              </div>

              {error && (
                <div role="alert" className="flex items-start gap-2.5 rounded-xl border border-red-400/25 bg-red-400/[0.08] px-3.5 py-3 text-xs font-medium leading-5 text-red-100">
                  <AlertCircle className="mt-0.5 h-4 w-4 shrink-0 text-red-300" aria-hidden="true" />
                  <span>{error}</span>
                </div>
              )}

              {demoRequested && (
                <div className="flex items-start gap-2.5 rounded-xl border border-sky-300/15 bg-sky-300/[0.06] px-3.5 py-3 text-[11px] leading-5 text-sky-100/70">
                  <Check className="mt-0.5 h-3.5 w-3.5 shrink-0 text-sky-300" aria-hidden="true" />
                  <span>{t("Ufikiaji wa majaribio umepakia. Unaingia kwenye eneo kazi la Shule Altra lililotengenezwa.", "Demo access loaded. You are entering an invented Shule Altra workspace.")}</span>
                </div>
              )}

              <button
                type="submit"
                disabled={loading || googleLoading}
                className="flex h-12 w-full items-center justify-center gap-2 rounded-xl bg-white px-5 text-[13px] font-bold text-[#0b1020] shadow-[0_10px_30px_rgba(255,255,255,0.12)] transition hover:bg-sky-50 active:scale-[0.99] disabled:cursor-not-allowed disabled:opacity-60"
              >
                {loading ? <Loader2 className="h-4 w-4 animate-spin" /> : <><span>{t("Ingia kwenye eneo kazi", "Sign in to workspace")}</span><ChevronRight className="h-4 w-4" /></>}
              </button>

              <div className="flex items-center gap-3 py-1 text-[10px] font-semibold uppercase tracking-[0.18em] text-white/25">
                <span className="h-px flex-1 bg-white/10" />
                <span>{t("Au endelea na", "Or continue with")}</span>
                <span className="h-px flex-1 bg-white/10" />
              </div>

              <button
                type="button"
                onClick={handleGoogleLogin}
                disabled={loading || googleLoading}
                className="flex h-12 w-full items-center justify-center gap-3 rounded-xl border border-white/10 bg-white/[0.045] px-5 text-[13px] font-semibold text-slate-200 transition hover:border-white/20 hover:bg-white/[0.09] active:scale-[0.99] disabled:cursor-not-allowed disabled:opacity-60"
              >
                {googleLoading ? (
                  <Loader2 className="h-4 w-4 animate-spin" />
                ) : (
                  <>
                    <svg className="h-4 w-4" viewBox="0 0 24 24" aria-hidden="true">
                      <path fill="#4285F4" d="M23.5 12.3c0-.9-.1-1.5-.2-2.2H12v4.1h6.6c-.1 1.1-.8 2.8-2.4 3.9l-.1.2 3.5 2.7.2.1c2.3-2.1 3.7-5.2 3.7-8.8z" />
                      <path fill="#34A853" d="M12 24c3.2 0 5.9-1.1 7.8-2.9l-3.7-2.9c-1 .7-2.3 1.2-4.1 1.2-3.1 0-5.8-2.1-6.7-5l-.2.1-3.6 2.8-.1.2C3.4 21.3 7.4 24 12 24z" />
                      <path fill="#FBBC05" d="M5.3 14.4c-.2-.7-.4-1.5-.4-2.4s.1-1.7.4-2.4V9.4L1.5 6.5l-.1.1C.5 8.2 0 10 0 12s.5 3.8 1.4 5.4l3.9-3z" />
                      <path fill="#EA4335" d="M12 4.7c2.2 0 3.7.9 4.5 1.7l3.3-3.2C17.9 1.2 15.2 0 12 0 7.4 0 3.4 2.7 1.4 6.6l3.9 3C6.2 6.8 8.9 4.7 12 4.7z" />
                    </svg>
                    <span>{t("Endelea na Google", "Continue with Google")}</span>
                  </>
                )}
              </button>
            </form>

            <div className="mt-6 flex items-center justify-center gap-2 border-t border-white/[0.08] pt-5 text-center text-[10px] leading-4 text-white/35">
              <ShieldCheck className="h-3.5 w-3.5 shrink-0 text-emerald-300/70" aria-hidden="true" />
              <span>{t("Ufikiaji kwa wadhifa · rekodi za shule yako zinabaki kulindwa", "Role-scoped access · your school records stay protected")}</span>
            </div>
          </div>
        </section>
      </main>
    </div>
  )
}

export default function LoginPage() {
  return (
    <DashboardLocaleProvider>
      <React.Suspense
        fallback={
          <div className="grid min-h-screen place-items-center bg-[#080b14] text-sm text-white/50">
            Loading the sign-in form
          </div>
        }
      >
        <LoginForm />
      </React.Suspense>
    </DashboardLocaleProvider>
  )
}
