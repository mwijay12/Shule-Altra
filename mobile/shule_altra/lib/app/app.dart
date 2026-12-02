/// Shule Altra mobile root: Light theme default (with Light / Dark / Auto toggle),
/// official app icon onboarding, dedicated Staff Sign-In, and Role-Based Dynamic
/// Blue Glass Bottom Navigation adapting to Admin, Hostel Warden, Bursar,
/// Teacher, Transport Coordinator, and Canteen Manager.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/demo_credentials.dart';
import '../data/demo_school_store.dart';
import '../data/firebase_gateway.dart';
import '../data/firestore_school_repository.dart';
import '../data/sample_gateway.dart';
import '../data/school_config.dart';
import '../data/school_gateway.dart';
import '../design/dock.dart';
import '../design/glass.dart';
import '../design/motion.dart';
import '../design/theme.dart';
import '../design/tokens.dart';
import '../design/widgets.dart';
import '../screens/ai_assistant.dart';
import '../screens/campus.dart';
import '../screens/campus_care.dart';
import '../screens/home.dart';
import '../screens/modules.dart';
import '../screens/more.dart';
import '../screens/onboarding.dart';
import '../screens/register.dart';
import '../screens/reports.dart';
import '../screens/school_day.dart';
import '../screens/sign_in.dart';
import '../screens/splash.dart';
import '../services/device_services.dart';
import 'locale_controller.dart';
import 'session.dart';
import 'theme_controller.dart';

enum AppMode { splash, onboarding, signIn, sample, live, liveUnavailable }

class ShuleApp extends StatefulWidget {
  const ShuleApp({super.key})
      : initialMode = AppMode.splash,
        themeMode = null,
        textScale = null,
        _injected = null;

  const ShuleApp.withGateway({
    super.key,
    required SchoolGateway gateway,
    this.initialMode = AppMode.onboarding,
    this.themeMode,
    this.textScale,
  }) : _injected = gateway;

  final SchoolGateway? _injected;
  final AppMode initialMode;

  /// Null defaults to crisp Light theme (`ThemeMode.light`) with persisted
  /// user overrides (Light / Dark / Auto) inside More & Settings.
  final ThemeMode? themeMode;

  /// Tests pin the system font scale here. Null follows the phone.
  final double? textScale;

  @override
  State<ShuleApp> createState() => _ShuleAppState();
}

class _ShuleAppState extends State<ShuleApp> {
  late final ThemeController _themeController = ThemeController(
    initial: widget.themeMode ?? ThemeMode.light,
    persist: widget.themeMode == null,
  );
  late final LocaleController _localeController = LocaleController(
    initial: AppLocale.en,
    persist: widget.themeMode == null,
  );
  late final ThemeData _light = buildTheme(Brightness.light);
  late final ThemeData _dark = buildTheme(Brightness.dark);
  late final SchoolWorkspace _workspace = SchoolWorkspace();

  late AppMode _mode = widget.initialMode;
  AppSession? _session;
  FirebaseSchoolGateway? _liveGateway;
  FirestoreSchoolRepository? _liveRepo;
  Future<void>? _liveBootFuture;
  String? _liveBootError;
  int _tab = 0;
  final List<int> _tabHistory = <int>[];
  DateTime? _lastBackAt;
  SchoolDayTab _schoolDayTab = SchoolDayTab.attendance;

  bool get _hasLiveConfig => SchoolFirebaseConfig.fromEnvironment.projectMatches;

  @override
  void initState() {
    super.initState();
    if (widget.themeMode == null) {
      unawaited(_themeController.load());
      unawaited(_localeController.load());
    }
    unawaited(ShuleNotificationService.initialize());
    _workspace.onLiveNotification = (title, body) =>
        unawaited(ShuleNotificationService.sendAlert(title: title, body: body));
    if (widget._injected == null && _hasLiveConfig) {
      _liveBootFuture = _bootLiveGateway();
    } else {
      _ensureSession();
    }
  }

  Future<void> _bootLiveGateway() async {
    try {
      final cached = _liveGateway;
      final gateway = cached ?? (await LiveSchool.boot()).gateway;
      _liveGateway = gateway;
      if (!mounted) return;
      _replaceSessionGateway(gateway);
      _liveBootError = null;
      // If a Firebase session is already persisted on this phone, attach live sync.
      final session = _ensureSession();
      final uid = gateway.auth.currentUser?.uid;
      if (uid != null && session.signedIn) {
        final err = await _completeLiveSignIn();
        if (err == null && mounted) {
          setState(() {
            _mode = AppMode.live;
            _tab = 0;
          });
        }
      }
    } on GatewayFailure catch (error) {
      if (!mounted) return;
      _liveBootError = error.message;
      _ensureSession();
    } catch (_) {
      if (!mounted) return;
      _liveBootError = 'Could not connect to the school Firebase project.';
      _ensureSession();
    }
  }

  void _replaceSessionGateway(SchoolGateway gateway) {
    _session?.dispose();
    final session = AppSession(gateway);
    unawaited(session.start());
    _session = session;
  }

  AppSession _ensureSession() {
    final existing = _session;
    if (existing != null) return existing;
    final gateway = widget._injected ?? SampleGateway();
    final session = AppSession(gateway);
    unawaited(session.start());
    _session = session;
    return session;
  }

  @override
  void dispose() {
    unawaited(ShulePushService.unregister(repository: _liveRepo));
    _liveRepo = null;
    _session?.dispose();
    _workspace.dispose();
    _themeController.dispose();
    super.dispose();
  }

  Future<void> _openSignIn() async {
    if (_liveBootFuture != null) {
      await _liveBootFuture;
    } else if (widget._injected == null &&
        _hasLiveConfig &&
        _session?.acceptsDemoCredential == true) {
      await _bootLiveGateway();
    } else {
      _ensureSession();
    }
    if (!mounted) return;
    setState(() => _mode = AppMode.signIn);
  }

  Future<void> _enterQuickDemo({DemoRoleAccount? role}) async {
    await ShulePushService.unregister(repository: _liveRepo);
    _liveRepo = null;
    await _workspace.detachLiveRepository(reseedDemo: true);
    if (widget._injected == null && _session?.acceptsDemoCredential == false) {
      _replaceSessionGateway(SampleGateway());
    }
    final session = _ensureSession();
    _workspace.setActiveStaff(role ?? SchoolProfile.demoRoles.first);
    if (session.acceptsDemoCredential) {
      await session.signInWithDemo(
        DemoCredentials.demoEmail,
        DemoCredentials.demoPassword,
      );
    }
    if (!mounted) return;
    setState(() {
      _mode = AppMode.sample;
      _tab = 0;
    });
  }

  Future<String?> _completeLiveSignIn({bool allowGoogleSandbox = false}) async {
    final session = _ensureSession();
    final gw = session.gateway;
    if (gw is! FirebaseSchoolGateway) {
      return _liveBootError;
    }
    final uid = session.uid ?? gw.auth.currentUser?.uid;
    if (uid == null || uid.isEmpty) {
      return 'Authentication completed without a user ID. Try signing in again.';
    }
    final visitorName = gw.auth.currentUser?.displayName ?? '';
    final visitorEmail = gw.currentEmail ?? gw.auth.currentUser?.email ?? '';

    final repo = gw.createRepository();
    _liveRepo = repo;
    final resolved = await _workspace.attachLiveRepository(
      repo,
      uid: uid,
      email: gw.currentEmail,
      emailVerified: gw.currentEmailVerified,
    );
    if (resolved == null) {
      _liveRepo = null;
      await session.signOut();
      if (allowGoogleSandbox) {
        // Non-staff visitor signed in with Google: launch zero-DB-pollution
        // Interactive Sandbox Mode locally on their device + ping Altraware lead hub!
        await _workspace.enterGoogleSandbox(
          name: visitorName.isNotEmpty ? visitorName : 'School Evaluator',
          email: visitorEmail,
        );
        return null;
      }
      final reason = _workspace.lastSyncError ??
          'Your account (${gw.currentEmail ?? uid}) is not registered as active staff.';
      return reason;
    }
    unawaited(
      ShulePushService.register(
        repository: repo,
        uid: uid,
        schoolId: gw.scope.schoolId,
        role: resolved.role,
      ),
    );
    return null;
  }

  void _onAuthenticated() {
    _tabHistory.clear();
    _lastBackAt = null;
    setState(() {
      _mode = _workspace.isLive ? AppMode.live : AppMode.sample;
      _tab = 0;
    });
  }

  Future<void> _signOut() async {
    final repo = _liveRepo;
    _liveRepo = null;
    try {
      await ShulePushService.unregister(repository: repo).timeout(
        const Duration(seconds: 2),
        onTimeout: () {},
      );
    } catch (_) {}
    try {
      await _workspace.detachLiveRepository(
        reseedDemo: widget._injected != null || !_hasLiveConfig,
      );
    } catch (_) {}
    try {
      await _session?.signOut();
    } catch (_) {}
    try {
      await _liveGateway?.signOut();
    } catch (_) {}
    if (widget._injected == null && _hasLiveConfig) {
      final cached = _liveGateway;
      if (cached != null) {
        _replaceSessionGateway(cached);
      } else {
        await _bootLiveGateway();
      }
    }
    if (!mounted) return;
    setState(() {
      _mode = AppMode.signIn;
      _tab = 0;
    });
  }

  void _selectTab(int next) {
    if (next == _tab) return;
    _tabHistory.add(_tab);
    if (_tabHistory.length > 12) {
      _tabHistory.removeAt(0);
    }
    setState(() => _tab = next);
  }

  void _openSchoolDay(SchoolDayTab tab) {
    if (_tab != 3) {
      _tabHistory.add(_tab);
      if (_tabHistory.length > 12) {
        _tabHistory.removeAt(0);
      }
    }
    setState(() {
      _schoolDayTab = tab;
      _tab = 3;
    });
  }

  void _handleRootBack(BuildContext context) {
    if (_mode == AppMode.signIn || _mode == AppMode.liveUnavailable) {
      HapticFeedback.selectionClick();
      setState(() => _mode = AppMode.onboarding);
      return;
    }

    if (_mode == AppMode.sample || _mode == AppMode.live) {
      if (_tabHistory.isNotEmpty) {
        HapticFeedback.selectionClick();
        final previous = _tabHistory.removeLast();
        setState(() => _tab = previous);
        return;
      }
      if (_tab != 0) {
        HapticFeedback.selectionClick();
        setState(() => _tab = 0);
        return;
      }
      if (_workspace.isPreviewingRole) {
        HapticFeedback.selectionClick();
        _workspace.resetRolePreview();
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(
            content: Text('Returned to Administrator view'),
            duration: Duration(milliseconds: 1400),
          ),
        );
        return;
      }
    }

    final now = DateTime.now();
    if (_lastBackAt != null &&
        now.difference(_lastBackAt!) < const Duration(seconds: 2)) {
      SystemNavigator.pop();
      return;
    }
    _lastBackAt = now;
    HapticFeedback.lightImpact();
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(
      const SnackBar(
        content: Text('Press back again to exit Shule Altra'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  void _openQuickActionsSheet(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    final role = _workspace.activeStaff.role;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: tokens.canvas,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(Corners.hero)),
          border: Border.all(color: tokens.glassBorder),
        ),
        padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.xl),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4.5,
                    decoration: BoxDecoration(
                      color: tokens.border,
                      borderRadius: BorderRadius.circular(Corners.pill),
                    ),
                  ),
                ),
                const SizedBox(height: Space.md),
                Text('Quick school actions', style: Theme.of(ctx).textTheme.headlineSmall),
                Text(
                  'Tailored for ${_workspace.activeStaff.label} (${_workspace.activeStaff.department})',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: Space.md),
                _QuickActionTile(
                  icon: Icons.auto_awesome_rounded,
                  title: 'Shule Altra AI Assistant',
                  subtitle: 'Hardened NECTA & school ops AI · n8n EC2',
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.of(context).push(
                      ShulePageRoute<void>(
                        builder: (_) => AiAssistantScreen(
                          workspace: _workspace,
                          onOpenSchoolDay: (tab) {
                            Navigator.of(context).pop();
                            _openSchoolDay(tab);
                          },
                          onOpenFood: () => Navigator.of(context).push(
                            ShulePageRoute<void>(
                              builder: (_) => CanteenScreen(workspace: _workspace),
                            ),
                          ),
                          onOpenAnalytics: () => Navigator.of(context).push(
                            ShulePageRoute<void>(
                              builder: (_) => AnalyticsScreen(workspace: _workspace),
                            ),
                          ),
                          onOpenFacilities: () => Navigator.of(context).push(
                            ShulePageRoute<void>(
                              builder: (_) => InventoryScreen(workspace: _workspace),
                            ),
                          ),
                          onOpenCampusCare: () => Navigator.of(context).push(
                            ShulePageRoute<void>(
                              builder: (_) => CampusCareScreen(workspace: _workspace),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: Space.xs),
                if (_workspace.access.canManageStaff) ...[
                  _QuickActionTile(
                    icon: Icons.admin_panel_settings_rounded,
                    title: 'Manage Staff & Roles',
                    subtitle:
                        '${_workspace.activeStaffCount} active of ${_workspace.staffRoster.length} staff · add, reassign or suspend',
                    onTap: () {
                      Navigator.pop(ctx);
                      Navigator.of(context).push(
                        ShulePageRoute<void>(
                          builder: (_) => CampusScreen(workspace: _workspace),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: Space.xs),
                ],
                if (_workspace.access.canViewAcademics) ...[
                  _QuickActionTile(
                    icon: Icons.menu_book_rounded,
                    title: 'Maktaba ya Shule',
                    subtitle:
                        '${_workspace.libraryItems.length} past papers, marking schemes & offline notes',
                    onTap: () {
                      Navigator.pop(ctx);
                      _openSchoolDay(SchoolDayTab.library);
                    },
                  ),
                  const SizedBox(height: Space.xs),
                ],
                if (role == 'HOSTEL') ...[
                  _QuickActionTile(
                    icon: Icons.bed_rounded,
                    title: 'Boarding Wings & Capacity',
                    subtitle: '5 wings · ${_workspace.boarderCount} boarders housed',
                    onTap: () {
                      Navigator.pop(ctx);
                      setState(() => _tab = 0);
                    },
                  ),
                  const SizedBox(height: Space.xs),
                  _QuickActionTile(
                    icon: Icons.groups_rounded,
                    title: 'Boarders Directory',
                    subtitle: 'Inspect wing assignments, conduct & emergency contacts',
                    onTap: () {
                      Navigator.pop(ctx);
                      setState(() => _tab = 1);
                    },
                  ),
                  const SizedBox(height: Space.xs),
                ] else if (role == 'TRANSPORT') ...[
                  _QuickActionTile(
                    icon: Icons.directions_bus_rounded,
                    title: 'Bus Routes & Manifest',
                    subtitle: '5 corridors · ${_workspace.dayScholarCount} day riders',
                    onTap: () {
                      Navigator.pop(ctx);
                      setState(() => _tab = 0);
                    },
                  ),
                  const SizedBox(height: Space.xs),
                ] else ...[
                  _QuickActionTile(
                    icon: Icons.groups_rounded,
                    title: _workspace.access.canEnrolLearners
                        ? 'Learners & Enrolment'
                        : 'Learner Directory',
                    subtitle: _workspace.access.canEnrolLearners
                        ? 'Search directory, add photos & enrol students'
                        : 'Search authorised learners for your desk',
                    onTap: () {
                      Navigator.pop(ctx);
                      setState(() => _tab = 1);
                    },
                  ),
                  const SizedBox(height: Space.xs),
                ],
                if (_workspace.access.canViewAnalytics) ...[
                  _QuickActionTile(
                    icon: Icons.analytics_outlined,
                    title: 'Animated Analytics',
                    subtitle: 'Collection rings, 7D–TERM trend chart & breakdown',
                    onTap: () {
                      Navigator.pop(ctx);
                      Navigator.of(context).push(
                        ShulePageRoute<void>(
                          builder: (_) => AnalyticsScreen(workspace: _workspace),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: Space.xs),
                ],
                _QuickActionTile(
                  icon: Icons.print_rounded,
                  title: 'Reports & PDF Printing',
                  subtitle: 'Website-exact vector PDFs scoped to ${_workspace.activeStaff.label}',
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.of(context).push(
                      ShulePageRoute<void>(
                        builder: (_) => ReportsScreen(workspace: _workspace),
                      ),
                    );
                  },
                ),
                const SizedBox(height: Space.xs),
                _QuickActionTile(
                  icon: Icons.brightness_6_rounded,
                  title: 'Theme: ${_themeLabel(_themeController.mode)}',
                  subtitle: 'Tap to switch Light · Dark · Auto (Phone)',
                  onTap: () {
                    final next = switch (_themeController.mode) {
                      ThemeMode.light => ThemeMode.dark,
                      ThemeMode.dark => ThemeMode.system,
                      ThemeMode.system => ThemeMode.light,
                    };
                    _themeController.setMode(next);
                    Navigator.pop(ctx);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _themeLabel(ThemeMode mode) => switch (mode) {
        ThemeMode.light => 'Light',
        ThemeMode.dark => 'Dark',
        ThemeMode.system => 'Auto (Phone)',
      };

  @override
  Widget build(BuildContext context) {
    return ShuleLocaleScope(
      controller: _localeController,
      child: ListenableBuilder(
        listenable: _themeController,
        builder: (context, _) {
          return MaterialApp(
          title: 'Shule Altra',
          debugShowCheckedModeBanner: false,
          theme: _light,
          darkTheme: _dark,
          themeMode: _themeController.mode,
          builder: (context, child) {
            final media = MediaQuery.of(context);
            final brightness = Theme.of(context).brightness;
            final overlay = brightness == Brightness.dark
                ? SystemUiOverlayStyle.light.copyWith(
                    statusBarColor: Colors.transparent,
                    systemNavigationBarColor: Colors.transparent,
                  )
                : SystemUiOverlayStyle.dark.copyWith(
                    statusBarColor: Colors.transparent,
                    systemNavigationBarColor: Colors.transparent,
                  );
            final body = AnnotatedRegion<SystemUiOverlayStyle>(
              value: overlay,
              child: child ?? const SizedBox.shrink(),
            );
            if (widget.textScale == null) return body;
            return MediaQuery(
              data: media.copyWith(textScaler: TextScaler.linear(widget.textScale!)),
              child: body,
            );
          },
          home: _buildCurrentRoute(),
        );
        },
      ),
    );
  }

  Widget _buildCurrentRoute() {
    final session = _ensureSession();
    final page = switch (_mode) {
      AppMode.splash => SplashScreen(
          key: const ValueKey<AppMode>(AppMode.splash),
          onComplete: () => setState(() => _mode = AppMode.onboarding),
        ),
      AppMode.onboarding => OnboardingPage(
          key: const ValueKey<AppMode>(AppMode.onboarding),
          onSignIn: _openSignIn,
          onQuickDemo: _enterQuickDemo,
          themeController: _themeController,
        ),
      AppMode.signIn || AppMode.liveUnavailable => SignInScreen(
          key: ValueKey<String>('signIn-${session.acceptsDemoCredential}'),
          session: session,
          workspace: _workspace,
          onCompleteLiveSignIn: _completeLiveSignIn,
          onEnterDemoRole: widget._injected == null
              ? (role) => _enterQuickDemo(role: role)
              : null,
          onAuthenticated: _onAuthenticated,
          onBack: () => setState(() => _mode = AppMode.onboarding),
          themeController: _themeController,
        ),
      AppMode.sample || AppMode.live => _AuthenticatedShell(
          key: const ValueKey<AppMode>(AppMode.sample),
          session: session,
          workspace: _workspace,
          themeController: _themeController,
          tab: _tab,
          schoolDayTab: _schoolDayTab,
          onSelectTab: _selectTab,
          onOpenSchoolDay: _openSchoolDay,
          onOpenQuickActions: _openQuickActionsSheet,
          onSignOut: () {
            _tabHistory.clear();
            _lastBackAt = null;
            _signOut();
          },
          onReplayOnboarding: () => setState(() => _mode = AppMode.onboarding),
        ),
    };

    return Builder(
      builder: (context) {
        final prefs = MotionPrefs.of(context);
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) {
              _handleRootBack(context);
            }
          },
          child: AnimatedSwitcher(
            duration: prefs.base,
            switchInCurve: Curves2.enter,
            switchOutCurve: Curves2.exit,
            transitionBuilder: (child, animation) {
              if (prefs.reduced) return child;
              final slide = Tween<Offset>(
                begin: const Offset(0.04, 0),
                end: Offset.zero,
              ).animate(animation);
              return FadeTransition(
                opacity: animation,
                child: SlideTransition(position: slide, child: child),
              );
            },
            child: page,
          ),
        );
      },
    );
  }
}

/// Role-based navigation shell — automatically adapts the bottom glass dock
/// destinations and pages to the signed-in staff role.
class _AuthenticatedShell extends StatelessWidget {
  const _AuthenticatedShell({
    super.key,
    required this.session,
    required this.workspace,
    required this.themeController,
    required this.tab,
    required this.schoolDayTab,
    required this.onSelectTab,
    required this.onOpenSchoolDay,
    required this.onOpenQuickActions,
    required this.onSignOut,
    required this.onReplayOnboarding,
  });

  final AppSession session;
  final SchoolWorkspace workspace;
  final ThemeController themeController;
  final int tab;
  final SchoolDayTab schoolDayTab;
  final ValueChanged<int> onSelectTab;
  final ValueChanged<SchoolDayTab> onOpenSchoolDay;
  final void Function(BuildContext) onOpenQuickActions;
  final VoidCallback onSignOut;
  final VoidCallback onReplayOnboarding;

  void _openAltrawarePitchSheet(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: tokens.canvas,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(Corners.hero)),
          border: Border.all(color: tokens.border),
        ),
        padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.xl),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: tokens.border,
                    borderRadius: BorderRadius.circular(Corners.pill),
                  ),
                ),
              ),
              const SizedBox(height: Space.md),
              const StatusPill(
                label: 'Altraware Technology Ltd · Tanzania',
                icon: Icons.verified_rounded,
              ),
              const SizedBox(height: Space.sm),
              Text(
                'Get Shule Altra branded for your school',
                style: Theme.of(ctx).textTheme.headlineSmall,
              ),
              const SizedBox(height: Space.xs),
              Text(
                'You are exploring a local Sandbox session — none of your edits touch live databases and everything resets cleanly when you sign out.',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
              const SizedBox(height: Space.md),
              ShuleGlassCard(
                padding: const EdgeInsets.all(Space.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    FactRow(label: 'Founders', value: 'David E. Mwijage & Clemence W. N\'gunda'),
                    FactRow(label: 'WhatsApp / Call', value: '+255 620 641 695'),
                    FactRow(label: 'Email', value: 'altrawaretechnology@gmail.com'),
                    FactRow(label: 'Web', value: 'altra.tanzaniareach.com'),
                  ],
                ),
              ),
              const SizedBox(height: Space.md),
              FilledButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  onSelectTab(4);
                },
                icon: const Icon(Icons.storefront_rounded, size: 18),
                label: const Text('Try Your School Name Now (More → Pitch Studio)'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openRolePreviewPicker(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: tokens.canvas,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(Corners.hero)),
          border: Border.all(color: tokens.border),
        ),
        padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: tokens.border,
                  borderRadius: BorderRadius.circular(Corners.pill),
                ),
              ),
            ),
            const SizedBox(height: Space.md),
            Text(
              'Preview app as role',
              style: Theme.of(ctx).textTheme.headlineSmall,
            ),
            Text(
              'Inspect how every department sees Shule Altra while keeping your Admin session.',
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
            const SizedBox(height: Space.md),
            for (final role in SchoolProfile.demoRoles) ...[
              ShuleInnerTile(
                onTap: () {
                  ShuleHaptics.selection();
                  workspace.previewAsRole(role);
                  onSelectTab(0);
                  Navigator.pop(ctx);
                },
                padding: const EdgeInsets.symmetric(
                  horizontal: Space.md,
                  vertical: Space.sm,
                ),
                child: Row(
                  children: [
                    Icon(
                      workspace.activeStaff.role == role.role
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_off_rounded,
                      size: 18,
                      color: workspace.activeStaff.role == role.role
                          ? tokens.primary
                          : tokens.inkMuted,
                    ),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            role.label,
                            style: Theme.of(ctx).textTheme.titleSmall,
                          ),
                          Text(
                            '${role.department} · ${role.scope}',
                            style: Theme.of(ctx).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: Space.xs),
            ],
          ],
        ),
      ),
    );
  }

  static const _aiTab = ShuleDockItem(
    label: 'AI',
    icon: Icons.auto_awesome_outlined,
    activeIcon: Icons.auto_awesome_rounded,
    isFeatured: true,
  );

  List<ShuleDockItem> _destinationsFor(String role) => switch (role) {
        'HOSTEL' => const [
            ShuleDockItem(
              label: 'Hostels',
              icon: Icons.bed_outlined,
              activeIcon: Icons.bed_rounded,
            ),
            ShuleDockItem(
              label: 'Boarders',
              icon: Icons.groups_outlined,
              activeIcon: Icons.groups_rounded,
            ),
            _aiTab,
            ShuleDockItem(
              label: 'Roll Call',
              icon: Icons.fact_check_outlined,
              activeIcon: Icons.fact_check_rounded,
            ),
            ShuleDockItem(
              label: 'More',
              icon: Icons.tune_outlined,
              activeIcon: Icons.tune_rounded,
            ),
          ],
        'BURSAR' => const [
            ShuleDockItem(
              label: 'Finance',
              icon: Icons.account_balance_wallet_outlined,
              activeIcon: Icons.account_balance_wallet_rounded,
            ),
            ShuleDockItem(
              label: 'Balances',
              icon: Icons.receipt_long_outlined,
              activeIcon: Icons.receipt_long_rounded,
            ),
            _aiTab,
            ShuleDockItem(
              label: 'Analytics',
              icon: Icons.analytics_outlined,
              activeIcon: Icons.analytics_rounded,
            ),
            ShuleDockItem(
              label: 'More',
              icon: Icons.tune_outlined,
              activeIcon: Icons.tune_rounded,
            ),
          ],
        'TEACHER' => const [
            ShuleDockItem(
              label: 'Academics',
              icon: Icons.workspace_premium_outlined,
              activeIcon: Icons.workspace_premium_rounded,
            ),
            ShuleDockItem(
              label: 'Attendance',
              icon: Icons.fact_check_outlined,
              activeIcon: Icons.fact_check_rounded,
            ),
            _aiTab,
            ShuleDockItem(
              label: 'Timetable',
              icon: Icons.calendar_today_outlined,
              activeIcon: Icons.calendar_today_rounded,
            ),
            ShuleDockItem(
              label: 'More',
              icon: Icons.tune_outlined,
              activeIcon: Icons.tune_rounded,
            ),
          ],
        'TRANSPORT' => const [
            ShuleDockItem(
              label: 'Routes',
              icon: Icons.directions_bus_outlined,
              activeIcon: Icons.directions_bus_rounded,
            ),
            ShuleDockItem(
              label: 'Riders',
              icon: Icons.groups_outlined,
              activeIcon: Icons.groups_rounded,
            ),
            _aiTab,
            ShuleDockItem(
              label: 'Roll Call',
              icon: Icons.fact_check_outlined,
              activeIcon: Icons.fact_check_rounded,
            ),
            ShuleDockItem(
              label: 'More',
              icon: Icons.tune_outlined,
              activeIcon: Icons.tune_rounded,
            ),
          ],
        'CANTEEN' => const [
            ShuleDockItem(
              label: 'Food',
              icon: Icons.soup_kitchen_outlined,
              activeIcon: Icons.soup_kitchen_rounded,
            ),
            ShuleDockItem(
              label: 'Diners',
              icon: Icons.badge_outlined,
              activeIcon: Icons.badge_rounded,
            ),
            _aiTab,
            ShuleDockItem(
              label: 'Analytics',
              icon: Icons.analytics_outlined,
              activeIcon: Icons.analytics_rounded,
            ),
            ShuleDockItem(
              label: 'More',
              icon: Icons.tune_outlined,
              activeIcon: Icons.tune_rounded,
            ),
          ],
        _ => const [
            ShuleDockItem(
              label: 'Home',
              icon: Icons.home_outlined,
              activeIcon: Icons.home_rounded,
            ),
            ShuleDockItem(
              label: 'Learners',
              icon: Icons.groups_outlined,
              activeIcon: Icons.groups_rounded,
            ),
            _aiTab,
            ShuleDockItem(
              label: 'School Day',
              icon: Icons.calendar_today_outlined,
              activeIcon: Icons.calendar_today_rounded,
            ),
            ShuleDockItem(
              label: 'More',
              icon: Icons.tune_outlined,
              activeIcon: Icons.tune_rounded,
            ),
          ],
      };

  Widget _pageFor(BuildContext context, String role) {
    if (tab == 2) {
      return AiAssistantScreen(
        workspace: workspace,
        embedded: true,
        onOpenSchoolDay: onOpenSchoolDay,
        onOpenFood: () => Navigator.of(context).push(
          ShulePageRoute<void>(
            builder: (_) => CanteenScreen(workspace: workspace),
          ),
        ),
        onOpenAnalytics: () => Navigator.of(context).push(
          ShulePageRoute<void>(
            builder: (_) => AnalyticsScreen(workspace: workspace),
          ),
        ),
        onOpenFacilities: () => Navigator.of(context).push(
          ShulePageRoute<void>(
            builder: (_) => InventoryScreen(workspace: workspace),
          ),
        ),
        onOpenCampusCare: () => Navigator.of(context).push(
          ShulePageRoute<void>(
            builder: (_) => CampusCareScreen(workspace: workspace),
          ),
        ),
      );
    }
    if (tab == 4) {
      return MoreScreen(
        session: session,
        workspace: workspace,
        themeController: themeController,
        onSignOut: onSignOut,
        onShowOnboarding: onReplayOnboarding,
      );
    }

    return switch (role) {
      'HOSTEL' => switch (tab) {
          0 => HostelHubView(
              workspace: workspace,
              onOpenBoarders: () => onSelectTab(1),
              onOpenRollCall: () => onSelectTab(3),
            ),
          1 => RegisterScreen(
              session: session,
              workspace: workspace,
              initialStatusFilter: 'Boarder',
              headerTitle: 'Boarders',
            ),
          _ => SchoolDayScreen(
              session: session,
              workspace: workspace,
              initialTab: SchoolDayTab.attendance,
            ),
        },
      'BURSAR' => switch (tab) {
          0 => SchoolDayScreen(
              session: session,
              workspace: workspace,
              initialTab: SchoolDayTab.finance,
            ),
          1 => RegisterScreen(
              session: session,
              workspace: workspace,
              initialStatusFilter: 'Owes fees',
              headerTitle: 'Fee Balances',
            ),
          _ => AnalyticsScreen(
              workspace: workspace,
              embedded: true,
            ),
        },
      'TEACHER' => switch (tab) {
          0 => SchoolDayScreen(
              session: session,
              workspace: workspace,
              initialTab: SchoolDayTab.academics,
              onOpenAi: () => onSelectTab(2),
            ),
          1 => SchoolDayScreen(
              session: session,
              workspace: workspace,
              initialTab: SchoolDayTab.attendance,
              onOpenAi: () => onSelectTab(2),
            ),
          _ => SchoolDayScreen(
              session: session,
              workspace: workspace,
              initialTab: SchoolDayTab.timetable,
              onOpenAi: () => onSelectTab(2),
            ),
        },
      'TRANSPORT' => switch (tab) {
          0 => TransportHubView(
              workspace: workspace,
              onOpenRiders: () => onSelectTab(1),
            ),
          1 => RegisterScreen(
              session: session,
              workspace: workspace,
              initialStatusFilter: 'Day',
              headerTitle: 'Bus Riders',
            ),
          _ => SchoolDayScreen(
              session: session,
              workspace: workspace,
              initialTab: SchoolDayTab.attendance,
            ),
        },
      'CANTEEN' => switch (tab) {
          0 => CanteenScreen(
              workspace: workspace,
              embedded: true,
            ),
          1 => RegisterScreen(
              session: session,
              workspace: workspace,
              headerTitle: 'Student Cards',
            ),
          _ => AnalyticsScreen(
              workspace: workspace,
              embedded: true,
            ),
        },
      _ => switch (tab) {
          0 => HomeScreen(
              session: session,
              workspace: workspace,
              onOpenLearners: () => onSelectTab(1),
              onOpenSchoolDay: onOpenSchoolDay,
              onOpenMore: () => onSelectTab(4),
            ),
          1 => RegisterScreen(
              session: session,
              workspace: workspace,
            ),
          _ => SchoolDayScreen(
              session: session,
              workspace: workspace,
              initialTab: schoolDayTab,
              onOpenAi: () => onSelectTab(2),
            ),
        },
    };
  }

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    final prefs = MotionPrefs.of(context);
    final wide = MediaQuery.sizeOf(context).width >= 960;

    return ListenableBuilder(
      listenable: workspace,
      builder: (context, _) {
        final role = workspace.activeStaff.role;
        final destinations = _destinationsFor(role);
        final page = _pageFor(context, role);

        final body = Column(
          children: [
            if (workspace.isSandboxTester)
              _SandboxPitchBanner(
                visitorEmail: workspace.sandboxVisitorEmail,
                onGetYours: () => _openAltrawarePitchSheet(context),
              ),
            if (workspace.isPreviewingRole)
              _RolePreviewBanner(
                activeLabel: workspace.activeStaff.label,
                onSwitchRole: () => _openRolePreviewPicker(context),
                onReset: () {
                  workspace.resetRolePreview();
                  onSelectTab(0);
                },
              ),
            if (workspace.isLive && workspace.syncStatus != SyncStatus.synced)
              _LiveSyncBanner(status: workspace.syncStatus),
            Expanded(
              child: AnimatedSwitcher(
                duration: prefs.fast,
                switchInCurve: Curves2.enter,
                switchOutCurve: Curves2.exit,
                transitionBuilder: (child, animation) {
                  if (prefs.reduced) return child;
                  final slide = Tween<Offset>(
                    begin: const Offset(0, 0.016),
                    end: Offset.zero,
                  ).animate(animation);
                  return FadeTransition(
                    opacity: animation,
                    child: SlideTransition(position: slide, child: child),
                  );
                },
                child: KeyedSubtree(key: ValueKey<String>('$role-$tab'), child: page),
              ),
            ),
          ],
        );

        if (wide) {
          return Scaffold(
            backgroundColor: tokens.canvas,
            body: ShuleBackdrop(
              child: SafeArea(
                child: Row(
                  children: [
                    NavigationRail(
                      selectedIndex: tab,
                      onDestinationSelected: onSelectTab,
                      labelType: NavigationRailLabelType.all,
                      backgroundColor: Colors.transparent,
                      destinations: [
                        for (final d in destinations)
                          NavigationRailDestination(
                            icon: Icon(d.icon),
                            selectedIcon: Icon(d.activeIcon),
                            label: Text(d.label),
                          ),
                      ],
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 960),
                          child: body,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        return Scaffold(
          backgroundColor: tokens.canvas,
          body: ShuleBackdrop(
            child: Stack(
              children: [
                SafeArea(bottom: false, child: body),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: ShuleGlassDock(
                    items: destinations,
                    selectedIndex: tab,
                    onSelected: onSelectTab,
                    quickActionTooltip: 'Quick school actions',
                    onQuickAction: () => onOpenQuickActions(context),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _QuickActionTile extends StatelessWidget {
  const _QuickActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    return ShuleGlassCard(
      padding: const EdgeInsets.all(Space.md),
      onTap: onTap,
      child: Row(
        children: [
          ShuleGlyph(icon: icon, size: 40),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleSmall),
                Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: tokens.inkMuted),
        ],
      ),
    );
  }
}

class _SandboxPitchBanner extends StatelessWidget {
  const _SandboxPitchBanner({
    required this.visitorEmail,
    required this.onGetYours,
  });

  final String visitorEmail;
  final VoidCallback onGetYours;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: 6),
      decoration: BoxDecoration(
        color: tokens.blueWash,
        border: Border(bottom: BorderSide(color: tokens.primary.withValues(alpha: 0.25))),
      ),
      child: Row(
        children: [
          Icon(Icons.science_outlined, size: 15, color: tokens.blueInk),
          const SizedBox(width: Space.xs),
          Expanded(
            child: Text(
              visitorEmail.isNotEmpty
                  ? 'Sandbox Mode (Local Only) · $visitorEmail'
                  : 'Sandbox Mode (Local Only · resets on sign out)',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: tokens.blueInk,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ),
          TextButton(
            onPressed: onGetYours,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 30),
            ),
            child: const Text('Get Yours'),
          ),
        ],
      ),
    );
  }
}

class _RolePreviewBanner extends StatelessWidget {
  const _RolePreviewBanner({
    required this.activeLabel,
    required this.onSwitchRole,
    required this.onReset,
  });

  final String activeLabel;
  final VoidCallback onSwitchRole;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: 6),
      decoration: BoxDecoration(
        color: tokens.primary.withValues(alpha: 0.12),
        border: Border(bottom: BorderSide(color: tokens.primary.withValues(alpha: 0.3))),
      ),
      child: Row(
        children: [
          Icon(Icons.visibility_rounded, size: 15, color: tokens.primary),
          const SizedBox(width: Space.xs),
          Expanded(
            child: Text(
              'Admin preview · $activeLabel',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: tokens.primary,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ),
          TextButton(
            onPressed: onSwitchRole,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 32),
            ),
            child: const Text('Switch'),
          ),
          TextButton(
            onPressed: onReset,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 32),
            ),
            child: const Text('Exit'),
          ),
        ],
      ),
    );
  }
}

class _LiveSyncBanner extends StatelessWidget {
  const _LiveSyncBanner({required this.status});

  final SyncStatus status;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    final (label, color) = switch (status) {
      SyncStatus.offline => ('Offline · syncing when connected', tokens.warning),
      SyncStatus.syncing => ('Syncing…', tokens.blueInk),
      SyncStatus.error => ('Sync attention · retrying', tokens.danger),
      SyncStatus.synced || SyncStatus.demo => ('Live', tokens.success),
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        border: Border(bottom: BorderSide(color: tokens.border)),
      ),
      child: Row(
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: Space.xs),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ),
    );
  }
}
