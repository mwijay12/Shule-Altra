/// Settings, Appearance (Auto / Light / Dark), Device Permissions
/// (Notifications, Gallery/Photos, Camera, Printing), Role Switcher &
/// full website module launchers.
library;

import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../app/locale_controller.dart';
import '../app/session.dart';
import '../app/theme_controller.dart';
import '../data/demo_school_store.dart';
import '../data/firebase_gateway.dart';
import '../design/card_art.dart';
import '../design/glass.dart';
import '../design/tokens.dart';
import '../design/widgets.dart';
import '../services/device_services.dart';
import 'campus.dart';
import 'campus_care.dart';
import 'modules.dart';
import 'reports.dart';

class MoreScreen extends StatefulWidget {
  const MoreScreen({
    super.key,
    required this.session,
    required this.workspace,
    required this.themeController,
    required this.onSignOut,
    this.onShowOnboarding,
  });

  final AppSession session;
  final SchoolWorkspace workspace;
  final ThemeController themeController;
  final VoidCallback onSignOut;
  final VoidCallback? onShowOnboarding;

  @override
  State<MoreScreen> createState() => _MoreScreenState();
}

class _MoreScreenState extends State<MoreScreen> {
  DevicePermissionSnapshot _perms = DevicePermissionSnapshot.initial;
  String? _deviceFeedback;

  @override
  void initState() {
    super.initState();
    _refreshPermissions();
  }

  Future<void> _refreshPermissions() async {
    final snap = await ShuleMediaService.readStatus();
    if (!mounted) return;
    setState(() => _perms = snap);
  }

  Future<void> _requestNotificationPerm() async {
    final status = await ShuleMediaService.requestNotifications();
    await _refreshPermissions();
    if (!mounted) return;
    setState(() => _deviceFeedback = 'Notifications permission: $status');
  }

  Future<void> _sendTestAlert() async {
    await ShuleMediaService.requestNotifications();
    final sent = await ShuleNotificationService.sendAlert(
      title: 'Shule Altra Notification Test',
      body: '${SchoolProfile.schoolName} alerts are active on this phone.',
    );
    await _refreshPermissions();
    if (!mounted) return;
    setState(
      () => _deviceFeedback = sent
          ? 'Test school notification sent to your status bar.'
          : 'Notification queued (native status-bar banners appear on Android phones).',
    );
  }

  Future<void> _requestGalleryPerm() async {
    final status = await ShuleMediaService.requestPhotos();
    await _refreshPermissions();
    if (!mounted) return;
    setState(() => _deviceFeedback = 'Gallery & Photos permission: $status');
  }

  Future<void> _requestCameraPerm() async {
    final status = await ShuleMediaService.requestCamera();
    await _refreshPermissions();
    if (!mounted) return;
    setState(() => _deviceFeedback = 'Camera permission: $status');
  }

  void _push(Widget screen) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  void _openChangePasswordSheet(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    final passCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    final gw = widget.session.gateway;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: tokens.canvas,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(Corners.hero)),
          border: Border.all(color: tokens.border),
        ),
        padding: EdgeInsets.fromLTRB(
          Space.lg,
          Space.md,
          Space.lg,
          MediaQuery.viewInsetsOf(ctx).bottom + Space.xl,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Account Password & Security', style: Theme.of(ctx).textTheme.headlineSmall),
              Text(
                'Change your initial staff password or send a password setup/reset link to ${widget.workspace.activeStaff.email}.',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
              const SizedBox(height: Space.md),
              TextField(
                controller: passCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'New Password (min 6 characters)',
                ),
              ),
              const SizedBox(height: Space.sm),
              TextField(
                controller: confirmCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Confirm New Password',
                ),
              ),
              const SizedBox(height: Space.md),
              FilledButton.icon(
                onPressed: () async {
                  final p1 = passCtrl.text.trim();
                  final p2 = confirmCtrl.text.trim();
                  if (p1.length < 6 || p1 != p2) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Passwords must match and be at least 6 characters.')),
                    );
                    return;
                  }
                  if (gw is FirebaseSchoolGateway) {
                    try {
                      await gw.changePassword(p1);
                      if (!ctx.mounted) return;
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Password updated cleanly!')),
                      );
                    } catch (e) {
                      if (!ctx.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(e.toString())),
                      );
                    }
                  } else {
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Demo mode active — password updates apply on live Firebase accounts.'),
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.lock_reset_rounded, size: 18),
                label: const Text('Update Password'),
              ),
              const SizedBox(height: Space.xs),
              OutlinedButton.icon(
                onPressed: () async {
                  final email = widget.workspace.activeStaff.email;
                  if (gw is FirebaseSchoolGateway && email.contains('@')) {
                    try {
                      await gw.sendPasswordResetEmail(email);
                      if (!ctx.mounted) return;
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Password setup/reset email sent to $email.')),
                      );
                    } catch (e) {
                      if (!ctx.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(e.toString())),
                      );
                    }
                  } else {
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Reset link ready for live account ($email).')),
                    );
                  }
                },
                icon: const Icon(Icons.mark_email_read_outlined, size: 18),
                label: const Text('Send Password Setup / Reset Email'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openPitchStudioSheet(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    final id = widget.workspace.identity;
    final nameCtrl = TextEditingController(text: id.shortName);
    final mottoCtrl = TextEditingController(text: id.motto);
    final districtCtrl = TextEditingController(text: id.district);
    final regionCtrl = TextEditingController(text: id.region);
    final centerCtrl = TextEditingController(text: id.centerId);
    Uint8List? pickedLogo = widget.workspace.customLogoBytes;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Container(
          decoration: BoxDecoration(
            color: tokens.canvas,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(Corners.hero)),
            border: Border.all(color: tokens.border),
          ),
          padding: EdgeInsets.fromLTRB(
            Space.lg,
            Space.md,
            Space.lg,
            MediaQuery.of(ctx).viewInsets.bottom + Space.xl,
          ),
          child: SingleChildScrollView(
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
                Text('5-Min White-Label Pitch Studio', style: Theme.of(ctx).textTheme.headlineSmall),
                Text(
                  'Preview any school name AND logo on this phone and on printed PDF Report Cards & Fee Receipts (local session only — zero database edits).',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: Space.md),
                Row(
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: tokens.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: tokens.border),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(13),
                        child: pickedLogo != null && pickedLogo!.isNotEmpty
                            ? Image.memory(pickedLogo!, fit: BoxFit.cover)
                            : const ShuleLogoMark(size: 56, radius: 13),
                      ),
                    ),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final bytes = await ShuleMediaService.pickPhoto(fromCamera: false);
                          if (bytes != null) {
                            setModalState(() => pickedLogo = bytes);
                          }
                        },
                        icon: const Icon(Icons.image_outlined, size: 18),
                        label: Text(
                          pickedLogo != null ? 'Change School Logo' : 'Pick School Logo (Gallery)',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Space.md),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'School Name',
                    hintText: 'e.g. St. Francis Secondary School',
                  ),
                ),
                const SizedBox(height: Space.sm),
                TextField(
                  controller: mottoCtrl,
                  decoration: const InputDecoration(labelText: 'School Motto'),
                ),
                const SizedBox(height: Space.sm),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: districtCtrl,
                        decoration: const InputDecoration(labelText: 'District'),
                      ),
                    ),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      child: TextField(
                        controller: regionCtrl,
                        decoration: const InputDecoration(labelText: 'Region'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Space.sm),
                TextField(
                  controller: centerCtrl,
                  decoration: const InputDecoration(labelText: 'NECTA Center / Reg ID'),
                ),
                const SizedBox(height: Space.md),
                Wrap(
                  spacing: Space.sm,
                  runSpacing: Space.sm,
                  children: [
                    FilledButton.icon(
                      onPressed: () {
                        widget.workspace.customizePitchIdentity(
                          name: nameCtrl.text,
                          motto: mottoCtrl.text,
                          district: districtCtrl.text,
                          region: regionCtrl.text,
                          centerId: centerCtrl.text,
                          logoBytes: pickedLogo,
                        );
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Applied "${nameCtrl.text.trim()}" & logo to App + Printed PDFs.',
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
                      label: const Text('Apply Name & Logo'),
                    ),
                    if (widget.workspace.isPitchCustomized)
                      OutlinedButton(
                        onPressed: () {
                          widget.workspace.resetPitchIdentity();
                          Navigator.pop(ctx);
                        },
                        child: const Text('Reset to Shule Altra'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.workspace, widget.themeController, widget.session]),
      builder: (context, _) {
        final staff = widget.workspace.activeStaff;
        final currentMode = widget.themeController.mode;

        return ListView(
          padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.dockClearance),
          children: [
            Text(
              'More & Settings',
              style: Theme.of(context).textTheme.displayMedium?.copyWith(fontSize: 28),
            ),
            Text(
              '${widget.workspace.identity.shortName} · Full website parity',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: Space.lg),
            ShuleGlassCard(
              glowCorner: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const ShuleLogoMark(size: 46),
                      const SizedBox(width: Space.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              staff.fullName,
                              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 15),
                            ),
                            Text(
                              '${staff.title} · ${staff.email}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (widget.workspace.canPreviewRoles) ...[
                    const SizedBox(height: Space.md),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            widget.workspace.isLive
                                ? 'Admin role preview (live data stays active)'
                                : 'Switch staff role (adapts bottom bar)',
                            style: Theme.of(context).textTheme.labelMedium,
                          ),
                        ),
                        if (widget.workspace.isPreviewingRole)
                          TextButton(
                            onPressed: widget.workspace.resetRolePreview,
                            child: const Text('Back to Admin'),
                          ),
                      ],
                    ),
                    const SizedBox(height: Space.xs),
                    Wrap(
                      spacing: Space.xs,
                      runSpacing: Space.xs,
                      children: [
                        for (final role in SchoolProfile.demoRoles)
                          ChoicePill(
                            label: role.label,
                            selected: staff.role == role.role,
                            onSelected: () {
                              widget.workspace.previewAsRole(role);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Viewing as ${role.label} — bottom navigation updated for ${role.department}.',
                                  ),
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                  ] else ...[
                    const SizedBox(height: Space.sm),
                    Text(
                      'Live role: ${staff.role} · ${widget.workspace.identity.name}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                  const SizedBox(height: Space.md),
                  Wrap(
                    spacing: Space.xs,
                    runSpacing: Space.xs,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => _openChangePasswordSheet(context),
                        icon: const Icon(Icons.lock_outline_rounded, size: 18),
                        label: const Text('Password & Security'),
                      ),
                      OutlinedButton.icon(
                        onPressed: widget.onSignOut,
                        icon: const Icon(Icons.logout_rounded, size: 18),
                        label: const Text('Sign out'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (widget.workspace.canPreviewRoles) ...[
              const SizedBox(height: Space.lg),
              const SectionHead(
                title: 'Altraware Pitch Studio',
                trailing: '5-Min Demo',
              ),
              const SizedBox(height: Space.sm),
              ShuleArtSurface(
                motif: CardArtMotif.sparkles,
                child: ShuleGlassCard(
                  padding: const EdgeInsets.all(Space.md),
                  onTap: () => _openPitchStudioSheet(context),
                  child: Row(
                    children: [
                      const ShuleGlyph(icon: Icons.storefront_rounded, size: 42),
                      const SizedBox(width: Space.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.workspace.isPitchCustomized
                                  ? 'Pitching: ${widget.workspace.identity.shortName}'
                                  : 'White-Label School Branding',
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            Text(
                              'Swap school name, logo & NECTA center on phone + printed PDFs locally without touching live data.',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: Space.xs),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: ShuleTokens.of(context).inkMuted,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: Space.sm),
              ShuleGlassCard(
                padding: const EdgeInsets.all(Space.md),
                child: Row(
                  children: [
                    const ShuleGlyph(icon: Icons.science_outlined, size: 40),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.workspace.demoModulesEnabled
                                ? 'Showcase Demo Data: Active'
                                : 'Showcase Demo Data: Wiped (Clean Client)',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          Text(
                            widget.workspace.demoModulesEnabled
                                ? 'Food, Fuel, Menu, Suppliers, TIE Books, Facilities & Sick Bay are pre-populated for demos.'
                                : 'Operational demo data wiped cleanly for real school onboarding.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: Space.xs),
                    OutlinedButton(
                      onPressed: () {
                        if (widget.workspace.demoModulesEnabled) {
                          widget.workspace.wipeOperationalDemoData();
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Wiped operational demo data (clean client slate).'),
                            ),
                          );
                        } else {
                          widget.workspace.restoreOperationalDemoData();
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Restored realistic Tanzanian demo data across all modules.'),
                            ),
                          );
                        }
                      },
                      child: Text(widget.workspace.demoModulesEnabled ? 'Wipe' : 'Enable'),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: Space.xl),
            const SectionHead(title: 'Appearance', trailing: 'Adapts to phone'),
            const SizedBox(height: Space.sm),
            ShuleGlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Light theme is enabled by default for crisp readability. Switch to Dark or Auto (Phone) anytime.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: Space.md),
                  Wrap(
                    spacing: Space.sm,
                    runSpacing: Space.sm,
                    children: [
                      ChoicePill(
                        label: 'Light',
                        selected: currentMode == ThemeMode.light,
                        onSelected: () => widget.themeController.setMode(ThemeMode.light),
                      ),
                      ChoicePill(
                        label: 'Dark',
                        selected: currentMode == ThemeMode.dark,
                        onSelected: () => widget.themeController.setMode(ThemeMode.dark),
                      ),
                      ChoicePill(
                        label: 'Auto (Phone)',
                        selected: currentMode == ThemeMode.system,
                        onSelected: () => widget.themeController.setMode(ThemeMode.system),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (ShuleLocaleScope.maybeOf(context) != null) ...[
              const SizedBox(height: Space.xl),
              const SectionHead(title: 'Language', trailing: 'EN / SW'),
              const SizedBox(height: Space.sm),
              Builder(
                builder: (context) {
                  final localeCtrl = ShuleLocaleScope.maybeOf(context)!;
                  return ShuleGlassCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Choose a single interface language across the mobile workspace.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: Space.md),
                        Wrap(
                          spacing: Space.sm,
                          runSpacing: Space.sm,
                          children: [
                            ChoicePill(
                              label: 'English (EN)',
                              selected: !localeCtrl.isSwahili,
                              onSelected: () => localeCtrl.setLocale(AppLocale.en),
                            ),
                            ChoicePill(
                              label: 'Kiswahili (SW)',
                              selected: localeCtrl.isSwahili,
                              onSelected: () => localeCtrl.setLocale(AppLocale.sw),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
            const SizedBox(height: Space.xl),
            const SectionHead(title: 'Device permissions', trailing: 'Android ready'),
            const SizedBox(height: Space.sm),
            if (_deviceFeedback != null) ...[
              Notice(
                tone: NoticeTone.done,
                title: 'Device capability',
                body: _deviceFeedback!,
              ),
              const SizedBox(height: Space.sm),
            ],
            _PermissionRow(
              icon: Icons.notifications_active_outlined,
              title: 'Notifications',
              subtitle: 'School notices, attendance reminders & fee alerts',
              status: _perms.notifications,
              onAllow: _requestNotificationPerm,
              extraActionLabel: 'Test alert',
              onExtraAction: _sendTestAlert,
            ),
            const SizedBox(height: Space.sm),
            _PermissionRow(
              icon: Icons.photo_library_outlined,
              title: 'Gallery & Photos',
              subtitle: 'Pick learner passport photos from phone gallery',
              status: _perms.photos,
              onAllow: _requestGalleryPerm,
            ),
            const SizedBox(height: Space.sm),
            _PermissionRow(
              icon: Icons.photo_camera_outlined,
              title: 'Camera',
              subtitle: 'Capture student ID photos on campus',
              status: _perms.camera,
              onAllow: _requestCameraPerm,
            ),
            const SizedBox(height: Space.xl),
            SectionHead(
              title: 'School modules',
              trailing: '${staff.label} access',
            ),
            const SizedBox(height: Space.sm),
            if (widget.workspace.access.canManageStaff) ...[
              _ModuleRow(
                icon: Icons.admin_panel_settings_rounded,
                title: 'Staff & Access Management',
                subtitle:
                    '${widget.workspace.activeStaffCount} active of ${widget.workspace.staffRoster.length} staff · roles, hostels & routes',
                onTap: () => _push(CampusScreen(workspace: widget.workspace)),
              ),
              const SizedBox(height: Space.sm),
            ] else if (widget.workspace.access.canViewHostels ||
                widget.workspace.access.canViewTransport) ...[
              _ModuleRow(
                icon: Icons.domain_rounded,
                title: widget.workspace.access.canViewHostels
                    ? 'Boarding Hostels'
                    : 'Transport Routes',
                subtitle: widget.workspace.access.canViewHostels
                    ? '5 boarding wings · live occupancy'
                    : '5 school bus routes · drivers & riders',
                onTap: () => _push(CampusScreen(workspace: widget.workspace)),
              ),
              const SizedBox(height: Space.sm),
            ],
            if (widget.workspace.access.canViewAnalytics) ...[
              _ModuleRow(
                icon: Icons.analytics_outlined,
                title: 'Role Analytics & Forecasts',
                subtitle: 'Live metrics tailored to ${staff.label}',
                onTap: () => _push(AnalyticsScreen(workspace: widget.workspace)),
              ),
              const SizedBox(height: Space.sm),
            ],
            if (widget.workspace.access.canBroadcast) ...[
              _ModuleRow(
                icon: Icons.campaign_outlined,
                title: 'Communications',
                subtitle: 'Guardian & staff notices with live notifications',
                onTap: () => _push(CommunicationsScreen(workspace: widget.workspace)),
              ),
              const SizedBox(height: Space.sm),
            ],
            if (widget.workspace.access.canViewCanteen) ...[
              _ModuleRow(
                icon: Icons.soup_kitchen_rounded,
                title: 'Food, Kitchen & Suppliers',
                subtitle: 'Dry store rations, weekly menu, gas/mkaa, suppliers & audit PDF',
                onTap: () => _push(CanteenScreen(workspace: widget.workspace)),
              ),
              const SizedBox(height: Space.sm),
            ],
            if (widget.workspace.access.canViewInventory) ...[
              _ModuleRow(
                icon: Icons.build_circle_outlined,
                title: 'Facilities & Maintenance',
                subtitle:
                    '${widget.workspace.facilities.length} rooms & labs · ${widget.workspace.openMaintenanceCount} open faults · ${widget.workspace.assets.length} assets',
                onTap: () => _push(InventoryScreen(workspace: widget.workspace)),
              ),
              const SizedBox(height: Space.sm),
            ],
            if (widget.workspace.access.canViewHostels ||
                widget.workspace.access.canViewAcademics) ...[
              _ModuleRow(
                icon: Icons.local_hospital_outlined,
                title: 'Sick Bay & Gate Pass',
                subtitle:
                    'Zahanati (${widget.workspace.activeSickBayCount} resting) · Exeat (${widget.workspace.activeGateOutCount} checked out)',
                onTap: () => _push(CampusCareScreen(workspace: widget.workspace)),
              ),
              const SizedBox(height: Space.sm),
            ],
            _ModuleRow(
              icon: Icons.print_rounded,
              title: 'Printing & Official PDFs',
              subtitle: 'Website-exact vector PDFs scoped to your role',
              onTap: () => _push(ReportsScreen(workspace: widget.workspace)),
            ),
            if (widget.workspace.access.canViewAudit) ...[
              const SizedBox(height: Space.sm),
              _ModuleRow(
                icon: Icons.history_rounded,
                title: 'Audit Trail',
                subtitle: '${widget.workspace.auditTrail.length} logged institutional actions',
                onTap: () => _push(AuditTrailScreen(workspace: widget.workspace)),
              ),
            ],
            if (widget.onShowOnboarding != null) ...[
              const SizedBox(height: Space.sm),
              _ModuleRow(
                icon: Icons.slideshow_rounded,
                title: 'Replay welcome tour',
                subtitle: 'View the Shule Altra onboarding screens again',
                onTap: widget.onShowOnboarding!,
              ),
            ],
          ],
        );
      },
    );
  }
}

class _ModuleRow extends StatelessWidget {
  const _ModuleRow({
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

class _PermissionRow extends StatelessWidget {
  const _PermissionRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.status,
    required this.onAllow,
    this.extraActionLabel,
    this.onExtraAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String status;
  final VoidCallback onAllow;
  final String? extraActionLabel;
  final VoidCallback? onExtraAction;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    final allowed = status == 'Allowed';
    return ShuleGlassCard(
      padding: const EdgeInsets.all(Space.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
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
              StatusPill(
                label: status,
                background: allowed
                    ? tokens.success.withValues(alpha: 0.14)
                    : tokens.blueWash,
                foreground: allowed ? tokens.success : tokens.blueInk,
              ),
            ],
          ),
          const SizedBox(height: Space.sm),
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.xs,
            children: [
              OutlinedButton(
                onPressed: onAllow,
                child: Text(allowed ? 'Recheck permission' : 'Allow $title'),
              ),
              if (extraActionLabel != null && onExtraAction != null)
                FilledButton.tonal(
                  style: FilledButton.styleFrom(
                    backgroundColor: tokens.blueWash,
                    foregroundColor: tokens.blueInk,
                  ),
                  onPressed: onExtraAction,
                  child: Text(
                    extraActionLabel!,
                    style: TextStyle(color: tokens.blueInk, fontWeight: FontWeight.w700),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
