/// Admin People & Access Management + Role-Scoped Campus Operations Desk:
///  * `ADMIN`: full Staff & Role Management (add staff, filter by role, reassign
///    role/department, suspend/reactivate accounts, inspect RBAC matrix), plus
///    5 Boarding Hostels & 5 School Bus Routes.
///  * `HOSTEL`: 5 Boarding Hostels occupancy & wardens only.
///  * `TRANSPORT`: 5 School Bus Routes & drivers only.
library;

import 'package:flutter/material.dart';

import '../data/demo_school_store.dart';
import '../design/glass.dart';
import '../design/motion.dart';
import '../design/tokens.dart';
import '../design/widgets.dart';
import 'modules.dart';

class CampusScreen extends StatefulWidget {
  const CampusScreen({super.key, this.workspace});

  final SchoolWorkspace? workspace;

  @override
  State<CampusScreen> createState() => _CampusScreenState();
}

class _CampusScreenState extends State<CampusScreen> {
  String _roleFilter = 'All';

  static const _roles = <String>[
    'All',
    'ADMIN',
    'TEACHER',
    'BURSAR',
    'HOSTEL',
    'TRANSPORT',
    'CANTEEN',
  ];

  static const _assignableRoles = <String>[
    'ADMIN',
    'TEACHER',
    'BURSAR',
    'HOSTEL',
    'TRANSPORT',
    'CANTEEN',
  ];

  Future<void> _openAddStaffSheet(SchoolWorkspace w) async {
    final nameCtrl = TextEditingController();
    final deptCtrl = TextEditingController(text: 'Sciences');
    final titleCtrl = TextEditingController(text: 'Subject Master');
    final emailCtrl = TextEditingController();
    final phoneCtrl = TextEditingController(text: '+255 7');
    var role = 'TEACHER';
    var subjectSpecialty = 'Mathematics';

    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final tokens = ShuleTokens.of(ctx);
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final preview = RoleAccess.forRole(role);
            return Container(
              decoration: BoxDecoration(
                color: tokens.canvas,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(Corners.hero)),
                border: Border.all(color: tokens.glassBorder),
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
                    Text('Authorize staff member', style: Theme.of(ctx).textTheme.headlineSmall),
                    Text(
                      'Pre-authorize their Gmail or work email. When they sign in with Google (or set a password), Shule Altra assigns this exact role automatically.',
                      style: Theme.of(ctx).textTheme.bodySmall,
                    ),
                    const SizedBox(height: Space.md),
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Full name',
                        hintText: 'e.g. Mwl. Juma Bakari',
                      ),
                    ),
                    const SizedBox(height: Space.sm),
                    Text('Assign Role', style: Theme.of(ctx).textTheme.labelMedium),
                    const SizedBox(height: Space.xs),
                    Wrap(
                      spacing: Space.xs,
                      runSpacing: Space.xs,
                      children: [
                        for (final r in _assignableRoles)
                          ChoicePill(
                            label: r,
                            compact: true,
                            selected: role == r,
                            onSelected: () {
                              setSheetState(() {
                                role = r;
                                deptCtrl.text = switch (r) {
                                  'ADMIN' => 'Administration',
                                  'BURSAR' => 'Accounts',
                                  'HOSTEL' => 'Boarding & Hostels',
                                  'TRANSPORT' => 'Campus Transport',
                                  'CANTEEN' => 'Food & Catering',
                                  _ => 'Academics',
                                };
                                if (r != 'TEACHER') {
                                  titleCtrl.text = switch (r) {
                                    'ADMIN' => 'School Administrator',
                                    'BURSAR' => 'School Bursar',
                                    'HOSTEL' => 'Hostel Warden',
                                    'TRANSPORT' => 'Transport Coordinator',
                                    'CANTEEN' => 'Food & Kitchen Manager',
                                    _ => r,
                                  };
                                }
                              });
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: Space.xs),
                    Notice(
                      tone: NoticeTone.info,
                      title: '$role access scope · Google Sign-In ready',
                      body: preview.summary,
                    ),
                    if (role == 'TEACHER') ...[
                      const SizedBox(height: Space.sm),
                      Text('Subject Specialty (for Timetable & AI)', style: Theme.of(ctx).textTheme.labelMedium),
                      const SizedBox(height: Space.xs),
                      Wrap(
                        spacing: Space.xs,
                        runSpacing: Space.xs,
                        children: [
                          for (final subj in NectaGrading.subjects)
                            ChoicePill(
                              label: subj,
                              compact: true,
                              selected: subjectSpecialty == subj,
                              onSelected: () => setSheetState(() {
                                subjectSpecialty = subj;
                                titleCtrl.text = '$subj Master';
                              }),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: Space.sm),
                    TextField(
                      controller: emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Authorized Gmail / Work Email',
                        hintText: 'mwalimu.juma@gmail.com',
                      ),
                    ),
                    const SizedBox(height: Space.sm),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: deptCtrl,
                            decoration: const InputDecoration(labelText: 'Department'),
                          ),
                        ),
                        const SizedBox(width: Space.sm),
                        Expanded(
                          child: TextField(
                            controller: titleCtrl,
                            decoration: const InputDecoration(labelText: 'Job title'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: Space.sm),
                    TextField(
                      controller: phoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(labelText: 'Phone number'),
                    ),
                    const SizedBox(height: Space.lg),
                    GradientButton(
                      label: 'Authorize Staff & Invite',
                      icon: Icons.person_add_alt_1_rounded,
                      onPressed: () {
                        if (nameCtrl.text.trim().isEmpty) return;
                        final fallbackEmail =
                            '${nameCtrl.text.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '.')}@shulealtra.ac.tz';
                        w.addStaffMember(
                          fullName: nameCtrl.text,
                          role: role,
                          department: deptCtrl.text.trim().isEmpty ? 'General' : deptCtrl.text,
                          title: titleCtrl.text.trim().isEmpty ? role : titleCtrl.text,
                          email: emailCtrl.text.trim().isEmpty ? fallbackEmail : emailCtrl.text,
                          phone: phoneCtrl.text,
                          subjectSpecialty: role == 'TEACHER' ? subjectSpecialty : deptCtrl.text,
                        );
                        Navigator.pop(ctx, true);
                      },
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (created == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Staff email authorized! They can now sign in with Google or set a password under this role.',
          ),
        ),
      );
    }
  }

  Future<void> _openManageStaffSheet(SchoolWorkspace w, StaffMember member) async {
    var role = _assignableRoles.contains(member.role) ? member.role : 'TEACHER';
    final deptCtrl = TextEditingController(text: member.department);
    final titleCtrl = TextEditingController(text: member.title);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final tokens = ShuleTokens.of(ctx);
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final preview = RoleAccess.forRole(role);
            return Container(
              decoration: BoxDecoration(
                color: tokens.canvas,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(Corners.hero)),
                border: Border.all(color: tokens.glassBorder),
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
                    Text(member.fullName, style: Theme.of(ctx).textTheme.headlineSmall),
                    Text('${member.staffNo} · ${member.email}', style: Theme.of(ctx).textTheme.bodySmall),
                    const SizedBox(height: Space.md),
                    Wrap(
                      spacing: Space.xs,
                      runSpacing: Space.xs,
                      children: [
                        for (final r in _assignableRoles)
                          ChoicePill(
                            label: r,
                            compact: true,
                            selected: role == r,
                            onSelected: () => setSheetState(() => role = r),
                          ),
                      ],
                    ),
                    const SizedBox(height: Space.xs),
                    Notice(
                      tone: NoticeTone.info,
                      title: 'Permissions for $role',
                      body: preview.summary,
                    ),
                    const SizedBox(height: Space.sm),
                    TextField(
                      controller: deptCtrl,
                      decoration: const InputDecoration(labelText: 'Department'),
                    ),
                    const SizedBox(height: Space.sm),
                    TextField(
                      controller: titleCtrl,
                      decoration: const InputDecoration(labelText: 'Job title'),
                    ),
                    const SizedBox(height: Space.lg),
                    GradientButton(
                      label: 'Save role & department',
                      icon: Icons.verified_user_rounded,
                      onPressed: () {
                        w.updateStaffRole(
                          staffId: member.id,
                          role: role,
                          department: deptCtrl.text,
                          title: titleCtrl.text,
                        );
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Updated ${member.fullName} to $role.')),
                        );
                      },
                    ),
                    const SizedBox(height: Space.sm),
                    OutlinedButton.icon(
                      onPressed: () {
                        w.toggleStaffStatus(member.id);
                        Navigator.pop(ctx);
                      },
                      icon: Icon(
                        member.active ? Icons.block_rounded : Icons.check_circle_outline_rounded,
                        size: 18,
                      ),
                      label: Text(member.active ? 'Suspend staff account' : 'Reactivate staff account'),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    final w = widget.workspace;
    final access = w?.access ?? RoleAccess.forRole('ADMIN');

    Widget buildBody() {
      final staff = w?.staffRoster ?? SchoolProfile.staffRoster;
      final activeCount = staff.where((s) => s.active).length;
      final filteredStaff = _roleFilter == 'All'
          ? staff
          : staff.where((s) => s.role == _roleFilter).toList();

      return ListView(
        padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.xl),
        children: [
          if (access.canManageStaff) ...[
            ShuleGlassCard(
              glowCorner: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'People & Role Governance',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Control who sees academic results, fee ledgers, hostels, or bus manifests.',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: Space.md),
                  Row(
                    children: [
                      Expanded(
                        child: MetricBlock(
                          value: '$activeCount',
                          label: 'Active staff',
                          caption: '${staff.length - activeCount} suspended',
                        ),
                      ),
                      Expanded(
                        child: MetricBlock(
                          value: '${staff.length}',
                          label: 'Total accounts',
                          caption: '6 RBAC roles',
                        ),
                      ),
                      if (w != null)
                        FilledButton.icon(
                          onPressed: () => _openAddStaffSheet(w),
                          icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                          label: const Text('Add staff'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: Space.md),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final role in _roles) ...[
                    ChoicePill(
                      label: role,
                      compact: true,
                      selected: _roleFilter == role,
                      onSelected: () => setState(() => _roleFilter = role),
                    ),
                    const SizedBox(width: Space.xs),
                  ],
                ],
              ),
            ),
            const SizedBox(height: Space.md),
            SectionHead(
              title: 'Staff directory',
              trailing: '${filteredStaff.length} people',
            ),
            const SizedBox(height: Space.sm),
            for (var i = 0; i < filteredStaff.length; i++) ...[
              Builder(
                builder: (context) {
                  final member = filteredStaff[i];
                  return Rise(
                    delay: MotionPrefs.of(context).delay(i),
                    child: ShuleGlassCard(
                      padding: const EdgeInsets.all(Space.md),
                      onTap: w == null ? null : () => _openManageStaffSheet(w, member),
                      child: Row(
                        children: [
                          ShuleGlyph(
                            icon: switch (member.role) {
                              'ADMIN' => Icons.admin_panel_settings_rounded,
                              'BURSAR' || 'ACCOUNTANT' => Icons.account_balance_wallet_rounded,
                              'HOSTEL' => Icons.bed_rounded,
                              'TRANSPORT' => Icons.directions_bus_rounded,
                              'CANTEEN' => Icons.restaurant_rounded,
                              _ => Icons.school_rounded,
                            },
                            size: 40,
                          ),
                          const SizedBox(width: Space.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(member.fullName, style: Theme.of(context).textTheme.titleSmall),
                                Text(
                                  '${member.title} · ${member.department}${member.subjectSpecialty.isNotEmpty && !member.title.toLowerCase().contains(member.subjectSpecialty.toLowerCase()) ? ' · ${member.subjectSpecialty}' : ''}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                Text(
                                  '${member.email} · ${member.phone}',
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              StatusPill(
                                label: member.role,
                                background: tokens.blueWash,
                                foreground: tokens.blueInk,
                              ),
                              const SizedBox(height: 4),
                              StatusPill(
                                label: member.active ? 'Active' : 'Suspended',
                                background: member.active
                                    ? tokens.success.withValues(alpha: 0.14)
                                    : tokens.danger.withValues(alpha: 0.14),
                                foreground: member.active ? tokens.success : tokens.danger,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: Space.sm),
            ],
            const SizedBox(height: Space.lg),
          ],
          if (access.canViewHostels) ...[
            Builder(
              builder: (context) {
                final hostelList = w?.hostels ?? SchoolProfile.hostels;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SectionHead(
                      title: 'Boarding hostels',
                      trailing: '${hostelList.length} wings',
                    ),
                    const SizedBox(height: Space.sm),
                    for (final hostel in hostelList) ...[
                      Builder(
                        builder: (context) {
                          final occupied = w?.hostelOccupancy(hostel.name) ?? 0;
                          return ShuleGlassCard(
                            padding: const EdgeInsets.all(Space.md),
                            onTap: w == null
                                ? null
                                : () => showHostelWingSheet(
                                      context: context,
                                      workspace: w,
                                      wing: hostel,
                                    ),
                            child: Row(
                              children: [
                                const ShuleGlyph(icon: Icons.bed_rounded, size: 40),
                                const SizedBox(width: Space.md),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(hostel.name, style: Theme.of(context).textTheme.titleSmall),
                                      Text(
                                        '${hostel.type} · ${hostel.block} · ${hostel.rooms} rooms',
                                        style: Theme.of(context).textTheme.bodySmall,
                                      ),
                                      Text(
                                        'Warden: ${hostel.warden}',
                                        style: Theme.of(context).textTheme.labelSmall,
                                      ),
                                    ],
                                  ),
                                ),
                                StatusPill(
                                  label: w != null ? '$occupied/${hostel.capacity}' : '${hostel.capacity} beds',
                                  background: tokens.blueWash,
                                  foreground: tokens.blueInk,
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: Space.sm),
                    ],
                  ],
                );
              },
            ),
            const SizedBox(height: Space.lg),
          ],
          if (access.canViewTransport) ...[
            Builder(
              builder: (context) {
                final routeList = w?.routes ?? SchoolProfile.routes;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SectionHead(
                      title: 'Transport routes',
                      trailing: '${routeList.length} buses',
                    ),
                    const SizedBox(height: Space.sm),
                    for (final route in routeList) ...[
                      Builder(
                        builder: (context) {
                          final riders = w?.routeRiders(route.name) ?? 0;
                          return ShuleGlassCard(
                            padding: const EdgeInsets.all(Space.md),
                            child: Row(
                              children: [
                                const ShuleGlyph(icon: Icons.directions_bus_rounded, size: 40),
                                const SizedBox(width: Space.md),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(route.name, style: Theme.of(context).textTheme.titleSmall),
                                      Text(
                                        '${route.vehicle} · Departs ${route.departureTime}',
                                        style: Theme.of(context).textTheme.bodySmall,
                                      ),
                                      Text(
                                        'Driver: ${route.driver} (${route.phone})',
                                        style: Theme.of(context).textTheme.labelSmall,
                                      ),
                                    ],
                                  ),
                                ),
                                StatusPill(
                                  label: w != null ? '$riders riders' : route.status,
                                  background: tokens.blueWash,
                                  foreground: tokens.blueInk,
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: Space.sm),
                    ],
                  ],
                );
              },
            ),
          ],
        ],
      );
    }

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        title: Text(access.canManageStaff ? 'Staff & Campus Desk' : 'Campus Operations'),
      ),
      body: ShuleBackdrop(
        child: w != null
            ? ListenableBuilder(listenable: w, builder: (_, __) => buildBody())
            : buildBody(),
      ),
    );
  }
}
