/// Admin People & Access Management + Role-Scoped Campus Operations Desk:
///  * `ADMIN`: full Staff & Role Management (add staff, filter by role, reassign
///    role/department, suspend/reactivate accounts, inspect RBAC matrix), plus
///    5 Boarding Hostels & 5 School Bus Routes.
///  * `HOSTEL`: 5 Boarding Hostels occupancy & wardens only.
///  * `TRANSPORT`: 5 School Bus Routes & drivers only.
library;

import 'package:flutter/material.dart';

import '../app/locale_controller.dart';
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
    final sw = ShuleLocaleScope.isSwahiliOf(context);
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
                    Text(sw ? 'Idhinisha mwalimu' : 'Authorize staff member', style: Theme.of(ctx).textTheme.headlineSmall),
                    Text(
                      sw
                          ? 'Idhinisha barua pepe yao ya Gmail au ya kazi. Wakitiingia kwa Google (au kuweka nenosiri), Shule Altra humpa wadhifa huu moja kwa moja.'
                          : 'Pre-authorize their Gmail or work email. When they sign in with Google (or set a password), Shule Altra assigns this exact role automatically.',
                      style: Theme.of(ctx).textTheme.bodySmall,
                    ),
                    const SizedBox(height: Space.md),
                    TextField(
                      controller: nameCtrl,
                      decoration: InputDecoration(
                        labelText: sw ? 'Jina kamili' : 'Full name',
                        hintText: sw ? 'mf. Mwl. Juma Bakari' : 'e.g. Mwl. Juma Bakari',
                      ),
                    ),
                    const SizedBox(height: Space.sm),
                    Text(sw ? 'Pega Wadhifa' : 'Assign Role', style: Theme.of(ctx).textTheme.labelMedium),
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
                                  'ADMIN' => sw ? 'Utawala' : 'Administration',
                                  'BURSAR' => sw ? 'Hesabu' : 'Accounts',
                                  'HOSTEL' => sw ? 'Ulezi na Bweni' : 'Boarding & Hostels',
                                  'TRANSPORT' => sw ? 'Usafiri wa Shule' : 'Campus Transport',
                                  'CANTEEN' => sw ? 'Chakula na Upishi' : 'Food & Catering',
                                  _ => sw ? 'Masomo' : 'Academics',
                                };
                                if (r != 'TEACHER') {
                                  titleCtrl.text = switch (r) {
                                    'ADMIN' => sw ? 'Msimamizi wa Shule' : 'School Administrator',
                                    'BURSAR' => sw ? 'Mhasibu wa Shule' : 'School Bursar',
                                    'HOSTEL' => sw ? 'Msimamizi wa Bweni' : 'Hostel Warden',
                                    'TRANSPORT' => sw ? 'Msajili wa Usafiri' : 'Transport Coordinator',
                                    'CANTEEN' => sw ? 'Meneja wa Chakula na Jiko' : 'Food & Kitchen Manager',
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
                      title: sw ? '$role · Ruhusa za kuingia · Google tayari' : '$role access scope · Google Sign-In ready',
                      body: preview.summary,
                    ),
                    if (role == 'TEACHER') ...[
                      const SizedBox(height: Space.sm),
                      Text(sw ? 'Ujuzi wa Somo (kwa Ratiba na AI)' : 'Subject Specialty (for Timetable & AI)', style: Theme.of(ctx).textTheme.labelMedium),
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
                        labelText: sw ? 'Barua pepe iliyoidhinishwa (Gmail/kazi)' : 'Authorized Gmail / Work Email',
                        hintText: 'mwalimu.juma@gmail.com',
                      ),
                    ),
                    const SizedBox(height: Space.sm),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: deptCtrl,
                            decoration: InputDecoration(labelText: sw ? 'Idara' : 'Department'),
                          ),
                        ),
                        const SizedBox(width: Space.sm),
                        Expanded(
                          child: TextField(
                            controller: titleCtrl,
                            decoration: InputDecoration(labelText: sw ? 'Cheo' : 'Job title'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: Space.sm),
                    TextField(
                      controller: phoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: InputDecoration(labelText: sw ? 'Namba ya simu' : 'Phone number'),
                    ),
                    const SizedBox(height: Space.lg),
                    GradientButton(
                      label: sw ? 'Idhinisha Mwalimu & Mwalike' : 'Authorize Staff & Invite',
                      icon: Icons.person_add_alt_1_rounded,
                      onPressed: () {
                        if (nameCtrl.text.trim().isEmpty) return;
                        final fallbackEmail =
                            '${nameCtrl.text.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '.')}@shulealtra.ac.tz';
                        w.addStaffMember(
                          fullName: nameCtrl.text,
                          role: role,
                          department: deptCtrl.text.trim().isEmpty ? (sw ? 'Jumla' : 'General') : deptCtrl.text,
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
        SnackBar(
          content: Text(
            sw
                ? 'Barua pepe ya mwalimu imeidhinishwa! Sasa anaweza kuingia kwa Google au kuweka nenosiri chini ya wadhifa huu.'
                : 'Staff email authorized! They can now sign in with Google or set a password under this role.',
          ),
        ),
      );
    }
  }

  Future<void> _openManageStaffSheet(SchoolWorkspace w, StaffMember member) async {
    final sw = ShuleLocaleScope.isSwahiliOf(context);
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
                      title: sw ? 'Ruhusa za $role' : 'Permissions for $role',
                      body: preview.summary,
                    ),
                    const SizedBox(height: Space.sm),
                    TextField(
                      controller: deptCtrl,
                      decoration: InputDecoration(labelText: sw ? 'Idara' : 'Department'),
                    ),
                    const SizedBox(height: Space.sm),
                    TextField(
                      controller: titleCtrl,
                      decoration: InputDecoration(labelText: sw ? 'Cheo' : 'Job title'),
                    ),
                    const SizedBox(height: Space.lg),
                    GradientButton(
                      label: sw ? 'Hifadhi wadhifa na idara' : 'Save role & department',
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
                          SnackBar(content: Text(sw ? 'Imesasishwa: ${member.fullName} sasa ni $role.' : 'Updated ${member.fullName} to $role.')),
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
                      label: Text(member.active ? (sw ? 'Simamisha akaunti ya mwalimu' : 'Suspend staff account') : (sw ? 'Washa upya akaunti ya mwalimu' : 'Reactivate staff account')),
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
    final sw = ShuleLocaleScope.isSwahiliOf(context);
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
                              sw ? 'Watu na Usimamizi wa Majukumu' : 'People & Role Governance',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              sw
                                  ? 'Dhibiti nani anaona matokeo, daftari za ada, bweni, au orodha za basi.'
                                  : 'Control who sees academic results, fee ledgers, hostels, or bus manifests.',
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
                          label: sw ? 'Walimu hai' : 'Active staff',
                          caption: sw ? '${staff.length - activeCount} zimesimamishwa' : '${staff.length - activeCount} suspended',
                        ),
                      ),
                      Expanded(
                        child: MetricBlock(
                          value: '${staff.length}',
                          label: sw ? 'Akaunti zote' : 'Total accounts',
                          caption: sw ? 'Majukumu 6 ya RBAC' : '6 RBAC roles',
                        ),
                      ),
                      if (w != null)
                        FilledButton.icon(
                          onPressed: () => _openAddStaffSheet(w),
                          icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                          label: Text(sw ? 'Ongeza mwalimu' : 'Add staff'),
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
              title: sw ? 'Orodha ya walimu' : 'Staff directory',
              trailing: sw ? '${filteredStaff.length} watu' : '${filteredStaff.length} people',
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
                                label: member.active ? (sw ? 'Hai' : 'Active') : (sw ? 'Imesimamishwa' : 'Suspended'),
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
                      title: sw ? 'Bweni' : 'Boarding hostels',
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
                                        sw ? 'Msimamizi: ${hostel.warden}' : 'Warden: ${hostel.warden}',
                                        style: Theme.of(context).textTheme.labelSmall,
                                      ),
                                    ],
                                  ),
                                ),
                                StatusPill(
                                  label: w != null ? '$occupied/${hostel.capacity}' : (sw ? '${hostel.capacity} vitanda' : '${hostel.capacity} beds'),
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
                      title: sw ? 'Njia za usafiri' : 'Transport routes',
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
                                        sw ? 'Dereva: ${route.driver} (${route.phone})' : 'Driver: ${route.driver} (${route.phone})',
                                        style: Theme.of(context).textTheme.labelSmall,
                                      ),
                                    ],
                                  ),
                                ),
                                StatusPill(
                                  label: w != null ? (sw ? '$riders abiria' : '$riders riders') : route.status,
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
        title: Text(access.canManageStaff ? (sw ? 'Walimu na Meza ya Shule' : 'Staff & Campus Desk') : (sw ? 'Operesheni za Shule' : 'Campus Operations')),
      ),
      body: ShuleBackdrop(
        child: w != null
            ? ListenableBuilder(listenable: w, builder: (_, __) => buildBody())
            : buildBody(),
      ),
    );
  }
}
