/// Dedicated Staff Sign-In screen featuring the luminous Cobalt-to-Ice
/// `ShuleGradientAscii` horizon over deep midnight obsidian — zero demo buttons.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/locale_controller.dart';
import '../app/session.dart';
import '../app/theme_controller.dart';
import '../data/demo_credentials.dart';
import '../data/demo_school_store.dart';
import '../design/gradient_ascii.dart';
import '../design/motion.dart';
import '../design/tokens.dart';
import '../design/widgets.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({
    super.key,
    required this.session,
    required this.workspace,
    required this.onAuthenticated,
    this.onCompleteLiveSignIn,
    this.onEnterDemoRole,
    this.onBack,
    this.themeController,
  });

  final AppSession session;
  final SchoolWorkspace workspace;
  final VoidCallback onAuthenticated;
  final Future<String?> Function({bool allowGoogleSandbox})? onCompleteLiveSignIn;
  final Future<void> Function(DemoRoleAccount role)? onEnterDemoRole;
  final VoidCallback? onBack;
  final ThemeController? themeController;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  bool _obscure = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submitCredentials() async {
    final email = _email.text.trim();
    final password = _password.text;
    if (email.isEmpty || password.isEmpty) {
      setState(
        () => _error = ShuleLocaleScope.isSwahiliOf(context)
            ? 'Weka barua pepe rasmi ya shule na nenosiri lako.'
            : 'Enter your official school email and password.',
      );
      return;
    }

    HapticFeedback.lightImpact();
    setState(() {
      _busy = true;
      _error = null;
    });

    // Silent support for official Shule Altra demo credentials when typed
    // directly into the clean login form (zero demo UI shown on screen).
    final matchedDemo = SchoolProfile.matchDemoLogin(email, password);
    if (matchedDemo != null &&
        (widget.session.acceptsDemoCredential ||
            widget.onEnterDemoRole != null)) {
      if (widget.onEnterDemoRole != null) {
        await widget.onEnterDemoRole!(matchedDemo);
        if (!mounted) return;
        setState(() => _busy = false);
        return;
      }
      widget.workspace.setActiveStaff(matchedDemo);
      await widget.session.signInWithDemo(
        DemoCredentials.demoEmail,
        DemoCredentials.demoPassword,
      );
      if (!mounted) return;
      setState(() => _busy = false);
      widget.onAuthenticated();
      return;
    }

    if (widget.session.acceptsDemoCredential) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = ShuleLocaleScope.isSwahiliOf(context)
            ? 'Barua pepe au nenosiri sahihi. Angalia taarifa zako kisha jaribu tena.'
            : 'Invalid school email or password. Check your credentials and try again.';
      });
      return;
    }

    // Live Firebase Email/Password authentication.
    await widget.session.signInWithEmailPassword(email, password);
    if (!mounted) return;
    if (!widget.session.signedIn) {
      setState(() {
        _busy = false;
        _error = widget.session.failure ??
            (ShuleLocaleScope.isSwahiliOf(context)
                ? 'Imeshindikana kuingia kwa taarifa hizi.'
                : 'Could not sign in with those credentials.');
      });
      return;
    }

    final liveError = await widget.onCompleteLiveSignIn?.call(allowGoogleSandbox: false);
    if (!mounted) return;
    setState(() => _busy = false);
    if (liveError != null) {
      setState(() => _error = liveError);
      return;
    }
    widget.onAuthenticated();
  }

  Future<void> _signInWithGoogle() async {
    HapticFeedback.lightImpact();
    if (widget.session.acceptsDemoCredential) {
      setState(
        () => _error = ShuleLocaleScope.isSwahiliOf(context)
            ? 'Kuingia kwa Google kunahitaji usanidi halisi wa Firebase wa shule.'
            : 'Google sign-in requires a live Firebase school configuration.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    await widget.session.signIn();
    if (!mounted) return;
    if (!widget.session.signedIn) {
      setState(() {
        _busy = false;
        _error = widget.session.failure;
      });
      return;
    }

    final liveError = await widget.onCompleteLiveSignIn?.call(allowGoogleSandbox: true);
    if (!mounted) return;
    setState(() => _busy = false);
    if (liveError != null) {
      setState(() => _error = liveError);
      return;
    }
    widget.onAuthenticated();
  }

  @override
  Widget build(BuildContext context) {
    const obsidian = Color(0xFF090C15);
    const fieldFill = Color(0xFF131826);
    const fieldBorder = Color(0xFF252D42);
    const secondaryBtn = Color(0xFF1B2030);
    const inkWhite = Color(0xFFF8FAFC);
    const inkMuted = Color(0xFF94A3B8);

    final screenH = MediaQuery.sizeOf(context).height;
    final heroHeight = (screenH * 0.42).clamp(250.0, 390.0);
    final sw = ShuleLocaleScope.isSwahiliOf(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: obsidian,
      ),
      child: Scaffold(
        backgroundColor: obsidian,
        body: Stack(
          children: [
            // Full-bleed top luminous GradientASCII horizon
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: heroHeight + 70,
              child: const ShuleGradientAscii(
                colors: [
                  Color(0xFF1E3FD8),
                  Color(0xFF38BDF8),
                  Color(0xFFA5D8FF),
                  Color(0xFFF6F8FF),
                ],
                characters: ' =+xX0S8#@',
                cellSize: 18,
                density: 0.84,
                grain: 0.085,
              ),
            ),
            // Foreground scrollable sign-in layout
            SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                      Space.xl,
                      Space.sm,
                      Space.xl,
                      Space.xl,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Minimal top bar overlaid over the bright horizon (like reference)
                        Row(
                          children: [
                            const Hero(
                              tag: 'shule-brand-shield',
                              child: ShuleLogoMark(size: 32, radius: 9),
                            ),
                            const SizedBox(width: Space.sm),
                            const Expanded(
                              child: Text(
                                'Shule Altra',
                                style: TextStyle(
                                  fontFamily: 'Outfit',
                                  color: inkWhite,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.3,
                                  shadows: [
                                    Shadow(
                                      color: Color(0x66090C15),
                                      blurRadius: 10,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (widget.onBack != null)
                              IconButton(
                                tooltip: sw ? 'Rudi' : 'Back',
                                onPressed: widget.onBack,
                                icon: const Icon(
                                  Icons.close_rounded,
                                  color: inkWhite,
                                ),
                              ),
                          ],
                        ),
                        SizedBox(height: (heroHeight - 135).clamp(100.0, 230.0)),

                        // Bold editorial typography below the horizon fade
                        Rise(
                          offsetY: 14,
                          child: Text(
                            sw
                                ? 'Shughuli za shule,\nzikieleweka kirahisi.'
                                : 'School operations,\ntyped in clarity.',
                            style: const TextStyle(
                              fontFamily: 'Outfit',
                              color: inkWhite,
                              fontSize: 33,
                              fontWeight: FontWeight.w700,
                              height: 1.08,
                              letterSpacing: -0.8,
                            ),
                          ),
                        ),
                        const SizedBox(height: Space.md),
                        Rise(
                          delay: Duration(milliseconds: 55),
                          offsetY: 12,
                          child: Text(
                            sw
                                ? 'Ingia kwenye akaunti rasmi ya wafanyakazi ili kufikia mahudhurio, fedha, uchambuzi wa NECTA, na zana za AI.'
                                : 'Sign in with your verified staff account to access attendance, finance, NECTA analytics, and AI tools.',
                            style: const TextStyle(
                              fontFamily: 'PlusJakartaSans',
                              color: inkMuted,
                              fontSize: 14.5,
                              height: 1.48,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ),
                        const SizedBox(height: Space.xl),

                        // Sleek dark-glass credential fields (no demo hints or prefills)
                        Rise(
                          delay: const Duration(milliseconds: 95),
                          offsetY: 12,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              TextField(
                                controller: _email,
                                keyboardType: TextInputType.emailAddress,
                                autofillHints: const [AutofillHints.email],
                                style: const TextStyle(
                                  fontFamily: 'PlusJakartaSans',
                                  color: inkWhite,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w500,
                                ),
                                decoration: InputDecoration(
                                  hintText: sw
                                      ? 'Barua pepe rasmi ya shule'
                                      : 'Official school email',
                                  hintStyle: const TextStyle(color: inkMuted),
                                  prefixIcon: const Icon(
                                    Icons.mail_outline_rounded,
                                    color: inkMuted,
                                    size: 20,
                                  ),
                                  filled: true,
                                  fillColor: fieldFill,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: Space.lg,
                                    vertical: 16,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: const BorderSide(color: fieldBorder),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: const BorderSide(color: fieldBorder),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: const BorderSide(
                                      color: Color(0xFF38BDF8),
                                      width: 1.4,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: Space.md),
                              TextField(
                                controller: _password,
                                obscureText: _obscure,
                                autofillHints: const [AutofillHints.password],
                                onSubmitted: (_) => _submitCredentials(),
                                style: const TextStyle(
                                  fontFamily: 'PlusJakartaSans',
                                  color: inkWhite,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w500,
                                ),
                                decoration: InputDecoration(
                                  hintText: sw ? 'Nenosiri' : 'Password',
                                  hintStyle: const TextStyle(color: inkMuted),
                                  prefixIcon: const Icon(
                                    Icons.lock_outline_rounded,
                                    color: inkMuted,
                                    size: 20,
                                  ),
                                  suffixIcon: IconButton(
                                    tooltip: _obscure
                                        ? (sw ? 'Onyesha nenosiri' : 'Show password')
                                        : (sw ? 'Ficha nenosiri' : 'Hide password'),
                                    onPressed: () =>
                                        setState(() => _obscure = !_obscure),
                                    icon: Icon(
                                      _obscure
                                          ? Icons.visibility_outlined
                                          : Icons.visibility_off_outlined,
                                      color: inkMuted,
                                      size: 20,
                                    ),
                                  ),
                                  filled: true,
                                  fillColor: fieldFill,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: Space.lg,
                                    vertical: 16,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: const BorderSide(color: fieldBorder),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: const BorderSide(color: fieldBorder),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: const BorderSide(
                                      color: Color(0xFF38BDF8),
                                      width: 1.4,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        if (_error != null) ...[
                          const SizedBox(height: Space.md),
                          Container(
                            padding: const EdgeInsets.all(Space.md),
                            decoration: BoxDecoration(
                              color: const Color(0x26EF4444),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: const Color(0x66F87171),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.error_outline_rounded,
                                  color: Color(0xFFF87171),
                                  size: 18,
                                ),
                                const SizedBox(width: Space.sm),
                                Expanded(
                                  child: Text(
                                    _error!,
                                    style: const TextStyle(
                                      fontFamily: 'PlusJakartaSans',
                                      color: Color(0xFFFECACA),
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],

                        const SizedBox(height: Space.lg),

                        // Crisp white stadium primary pill CTA (matching reference "Start building >")
                        Rise(
                          delay: const Duration(milliseconds: 130),
                          offsetY: 10,
                          child: SizedBox(
                            height: 54,
                            child: ElevatedButton(
                              onPressed: _busy ? null : _submitCredentials,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: inkWhite,
                                foregroundColor: obsidian,
                                disabledBackgroundColor:
                                    inkWhite.withValues(alpha: 0.65),
                                elevation: 0,
                                shape: const StadiumBorder(),
                              ),
                              child: _busy
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                        color: obsidian,
                                      ),
                                    )
                                  : Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          sw ? 'Ingia' : 'Sign in',
                                          style: const TextStyle(
                                            fontFamily: 'PlusJakartaSans',
                                            fontSize: 15.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        const Icon(
                                          Icons.chevron_right_rounded,
                                          size: 20,
                                        ),
                                      ],
                                    ),
                            ),
                          ),
                        ),
                        const SizedBox(height: Space.md),

                        // Sleek dark charcoal pill CTA (matching reference "Browse components")
                        Rise(
                          delay: const Duration(milliseconds: 165),
                          offsetY: 10,
                          child: SizedBox(
                            height: 52,
                            child: ElevatedButton.icon(
                              onPressed: _busy ? null : _signInWithGoogle,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: secondaryBtn,
                                foregroundColor: inkWhite,
                                elevation: 0,
                                shape: StadiumBorder(
                                  side: BorderSide(
                                    color: Colors.white.withValues(alpha: 0.08),
                                  ),
                                ),
                              ),
                              icon: const Icon(
                                Icons.g_mobiledata_rounded,
                                size: 24,
                              ),
                              label: Text(
                                sw ? 'Endelea kwa Google' : 'Continue with Google',
                                style: const TextStyle(
                                  fontFamily: 'PlusJakartaSans',
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
