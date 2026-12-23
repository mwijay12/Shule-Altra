/// Full 150-Student Directory screen — mirrors `https://shule-direct-pro.vercel.app/dashboard/students`.
///
/// Uses `ListView.builder` for silky 60fps scrolling over all 150 O-Level
/// learners (`ALT-2026-001` – `ALT-2026-150`), showing Boarder/Day split,
/// conduct points, hostel wing / bus route tags, live search & filters,
/// learner enrolment with passport photo, and one-tap PDF register printing.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../app/locale_controller.dart';
import '../app/session.dart';
import '../data/demo_school_store.dart';
import '../data/learner.dart';
import '../design/glass.dart';
import '../design/tokens.dart';
import '../design/widgets.dart';
import '../format.dart';
import '../services/device_services.dart';
import 'learner_detail.dart';
import 'modules.dart';

/// Swahili display labels for filter/state values (stored values stay English).
String _registerLabel(String value, bool sw) {
  if (!sw) return value;
  return switch (value) {
    'All' => 'Zote',
    'Owes fees' => 'Wadaiwa',
    'Cleared' => 'Wamelipa',
    'Boarder' => 'Wa bweni',
    'Day' => 'Wa mchana',
    'Absent / Late' => 'Hawapo/chelewa',
    'Form 1' => 'Darasa 1',
    'Form 2' => 'Darasa 2',
    'Form 3' => 'Darasa 3',
    'Form 4' => 'Darasa 4',
    'Form 5' => 'Darasa 5',
    'Form 6' => 'Darasa 6',
    'Standard 1' => 'Darasa la 1',
    'Standard 2' => 'Darasa la 2',
    'Standard 3' => 'Darasa la 3',
    'Standard 4' => 'Darasa la 4',
    'Standard 5' => 'Darasa la 5',
    'Standard 6' => 'Darasa la 6',
    'Standard 7' => 'Darasa la 7',
    'Baby Class' => 'Darasa la Bebi',
    'Middle Class' => 'Darasa la Kati',
    'Pre-Primary' => 'Elimu ya Awali',
    'Present' => 'Yupo',
    'Absent' => 'Hayupo',
    'Late' => 'Amchelewa',
    'Learners' => 'Wanafunzi',
    'Boarders' => 'Walezi',
    'Fee Balances' => 'Salio la Ada',
    'Bus Riders' => 'Abiria wa Basi',
    'Student Cards' => 'Vitambulisho vya Wanafunzi',
    _ => value,
  };
}

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({
    super.key,
    required this.session,
    required this.workspace,
    this.initialStatusFilter = 'All',
    this.headerTitle = 'Learners',
  });

  final AppSession session;
  final SchoolWorkspace workspace;
  final String initialStatusFilter;
  final String headerTitle;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final TextEditingController _search = TextEditingController();
  String _selectedClass = 'All';
  late String _statusFilter = widget.initialStatusFilter;

  // Class filters follow the school's active level (Form 1–4 for the demo).
  static List<String> get _classFilters =>
      <String>['All', ...SchoolProfile.classTiers];
  static const _statusFilters = <String>['All', 'Owes fees', 'Cleared', 'Boarder', 'Day', 'Absent / Late'];

  @override
  void didUpdateWidget(covariant RegisterScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialStatusFilter != widget.initialStatusFilter) {
      _statusFilter = widget.initialStatusFilter;
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<Learner> _filter(List<Learner> source) {
    final q = _search.text.trim().toLowerCase();
    return source.where((l) {
      if (_selectedClass != 'All' && l.className != _selectedClass) return false;
      final att = widget.workspace.attendanceFor(l.id);
      if (_statusFilter == 'Owes fees' && (l.balance ?? 0) <= 0) return false;
      if (_statusFilter == 'Cleared' && (l.balance ?? 0) > 0) return false;
      if (_statusFilter == 'Boarder' && l.type != 'Boarder') return false;
      if (_statusFilter == 'Day' && l.type == 'Boarder') return false;
      if (_statusFilter == 'Absent / Late' && att == 'Present') return false;
      if (q.isNotEmpty) {
        final extra = widget.workspace.extraFor(l.id);
        final hay =
            '${l.name} ${l.id} ${l.className} ${l.stream} ${l.guardianName} ${extra.hostel} ${extra.route}'
                .toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  Future<void> _openEnrolSheet() async {
    final sw = ShuleLocaleScope.isSwahiliOf(context);
    final nameCtrl = TextEditingController();
    final guardianCtrl = TextEditingController();
    final phoneCtrl = TextEditingController(text: '+255 7');
    final emailCtrl = TextEditingController();
    var cls = SchoolProfile.classTiers.first;
    var stream = 'A';
    var type = 'Boarder';
    Uint8List? photoBytes;
    var phoneError = '';

    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final tokens = ShuleTokens.of(ctx);
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
              child: Container(
                decoration: BoxDecoration(
                  color: tokens.canvas,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(Corners.hero)),
                  border: Border.all(color: tokens.glassBorder),
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.xl),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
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
                      Text(sw ? 'Sajili mwanafunzi mpya' : 'Enrol new learner', style: Theme.of(ctx).textTheme.headlineSmall),
                      const SizedBox(height: Space.xs),
                      Text(
                        sw
                            ? 'Huongeza moja kwa moja kwenye ${SchoolProfile.schoolName} ukiwa na picha ya pasipoti hiari.'
                            : 'Adds directly to ${SchoolProfile.schoolName} with optional passport photo.',
                        style: Theme.of(ctx).textTheme.bodySmall,
                      ),
                      const SizedBox(height: Space.md),
                      Row(
                        children: [
                          Container(
                            width: 60,
                            height: 60,
                            decoration: BoxDecoration(
                              color: tokens.blueWash,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: tokens.border),
                            ),
                            clipBehavior: Clip.antiAlias,
                            alignment: Alignment.center,
                            child: photoBytes != null
                                ? Image.memory(photoBytes!, width: 60, height: 60, fit: BoxFit.cover)
                                : Icon(Icons.person_outline_rounded, color: tokens.blueInk, size: 28),
                          ),
                          const SizedBox(width: Space.md),
                          Expanded(
                            child: Wrap(
                              spacing: Space.xs,
                              runSpacing: Space.xs,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: () async {
                                    await ShuleMediaService.requestPhotos();
                                    final bytes = await ShuleMediaService.pickPhoto(fromCamera: false);
                                    if (bytes != null) setSheetState(() => photoBytes = bytes);
                                  },
                                  icon: const Icon(Icons.photo_library_outlined, size: 17),
                                  label: Text(sw ? 'Picha' : 'Gallery'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () async {
                                    await ShuleMediaService.requestCamera();
                                    final bytes = await ShuleMediaService.pickPhoto(fromCamera: true);
                                    if (bytes != null) setSheetState(() => photoBytes = bytes);
                                  },
                                  icon: const Icon(Icons.photo_camera_outlined, size: 17),
                                  label: Text(sw ? 'Kamera' : 'Camera'),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: Space.md),
                      TextField(
                        controller: nameCtrl,
                        textCapitalization: TextCapitalization.words,
                        decoration: InputDecoration(
                          labelText: sw ? 'Jina kamili la mwanafunzi' : 'Learner full name',
                          hintText: sw ? 'mf. Asha Ramadhani' : 'e.g. Asha Ramadhani',
                        ),
                      ),
                      const SizedBox(height: Space.sm),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              value: cls,
                              decoration: InputDecoration(labelText: sw ? 'Darasa' : 'Form'),
                              items: SchoolProfile.classTiers
                                  .map((c) => DropdownMenuItem(value: c, child: Text(_registerLabel(c, sw))))
                                  .toList(),
                              onChanged: (v) => setSheetState(() => cls = v ?? cls),
                            ),
                          ),
                          const SizedBox(width: Space.sm),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              value: stream,
                              decoration: InputDecoration(labelText: sw ? 'Mkondo' : 'Stream'),
                              items: const ['A', 'B']
                                  .map((s) => DropdownMenuItem(value: s, child: Text(sw ? 'Mkondo $s' : 'Stream $s')))
                                  .toList(),
                              onChanged: (v) => setSheetState(() => stream = v ?? stream),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: Space.sm),
                      DropdownButtonFormField<String>(
                        value: type,
                        decoration: InputDecoration(labelText: sw ? 'Kategoria' : 'Category'),
                        items: const ['Boarder', 'Day']
                            .map((t) => DropdownMenuItem(value: t, child: Text(_registerLabel(t, sw))))
                            .toList(),
                        onChanged: (v) => setSheetState(() => type = v ?? type),
                      ),
                      const SizedBox(height: Space.sm),
                      TextField(
                        controller: guardianCtrl,
                        textCapitalization: TextCapitalization.words,
                        decoration: InputDecoration(
                          labelText: sw ? 'Jina la mlezi' : 'Guardian name',
                          hintText: sw ? 'mf. Ramadhani Ally' : 'e.g. Ramadhani Ally',
                        ),
                      ),
                      const SizedBox(height: Space.sm),
                      TextField(
                        controller: phoneCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: InputDecoration(
                          labelText: sw ? 'Simu ya mlezi' : 'Guardian phone',
                          hintText: '0712345678 or +255712345678',
                          errorText: phoneError.isEmpty ? null : phoneError,
                        ),
                      ),
                      const SizedBox(height: Space.sm),
                      TextField(
                        controller: emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        decoration: InputDecoration(
                          labelText: sw ? 'Barua pepe ya mlezi (hiari)' : 'Guardian email (optional)',
                          hintText: 'parent@example.com',
                        ),
                      ),
                      const SizedBox(height: Space.lg),
                      GradientButton(
                        label: sw ? 'Hifadhi na sajili mwanafunzi' : 'Save & enrol learner',
                        icon: Icons.person_add_alt_1_rounded,
                        onPressed: () {
                          if (nameCtrl.text.trim().isEmpty) return;
                          // The same rule the website's enrol form enforces:
                          // a Tanzanian number, spaces or not. A number the
                          // school cannot dial is worse than no number, and
                          // absence alerts are the feature parents notice.
                          final phone =
                              phoneCtrl.text.replaceAll(RegExp(r'\s+'), '');
                          if (!RegExp(r'^(\+255|0)\d{9}$').hasMatch(phone)) {
                            setSheetState(
                              () => phoneError = sw
                                  ? 'Weka 0712345678 au +255712345678.'
                                  : 'Enter 0712345678 or +255712345678.',
                            );
                            return;
                          }
                          widget.workspace.enrolLearner(
                            name: nameCtrl.text,
                            className: cls,
                            stream: stream,
                            type: type,
                            guardianName: guardianCtrl.text.trim().isEmpty
                                ? (sw ? 'Mlezi' : 'Parent / Guardian')
                                : guardianCtrl.text,
                            guardianPhone: phone,
                            guardianEmail: emailCtrl.text,
                            photoBytes: photoBytes,
                          );
                          Navigator.pop(ctx, true);
                        },
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    if (created == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(sw ? 'Mwanafunzi amesajiliwa kwenye Shule Altra.' : 'Learner enrolled into Shule Altra.')),
      );
    }
  }

  Future<void> _printRegister(List<Learner> visible) async {
    final access = widget.workspace.access;
    final sw = ShuleLocaleScope.isSwahiliOf(context);
    final title = _selectedClass == 'All'
        ? '${_registerLabel(widget.headerTitle, sw)} ${sw ? 'Sajili' : 'Register'}'
        : '${_registerLabel(_selectedClass, sw)} ${_registerLabel(widget.headerTitle, sw)} ${sw ? 'Sajili' : 'Register'}';
    await ShulePdfService.printDocument(
      name: '${title.replaceAll(' ', '_')}.pdf',
      build: () => ShulePdfService.buildClassRegisterPdf(
        title: title,
        learners: visible,
        attendanceOf: widget.workspace.attendanceFor,
        includeBalances: access.canViewFinance,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sw = ShuleLocaleScope.isSwahiliOf(context);
    return ListenableBuilder(
      listenable: Listenable.merge([widget.workspace, widget.session]),
      builder: (context, _) {
        final all = widget.workspace.learners;
        final visible = _filter(all);

        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.sm),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _registerLabel(widget.headerTitle, sw),
                                style: Theme.of(context).textTheme.displayMedium?.copyWith(fontSize: 28),
                              ),
                              Text(
                                sw ? '${SchoolProfile.schoolName} · ${all.length} wanafunzi wa ${SchoolProfile.levelLabel}' : '${SchoolProfile.schoolName} · ${all.length} ${SchoolProfile.levelLabel} learners',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        if (widget.workspace.access.canEnrolLearners)
                          FilledButton.icon(
                            onPressed: _openEnrolSheet,
                            icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                            label: Text(sw ? 'Sajili' : 'Enrol'),
                          ),
                      ],
                    ),
                    const SizedBox(height: Space.md),
                    ShuleGlassCard(
                      padding: const EdgeInsets.all(Space.md),
                      child: Row(
                        children: [
                          Expanded(
                            child: MetricBlock(
                              value: '${all.length}',
                              label: sw ? 'Wamesajiliwa' : 'Enrolled',
                              caption: sw ? '${widget.workspace.boarderCount} wa bweni' : '${widget.workspace.boarderCount} boarders',
                            ),
                          ),
                          Expanded(
                            child: MetricBlock(
                              value: '${widget.workspace.attendanceRate.toStringAsFixed(1)}%',
                              label: sw ? 'Yupo' : 'Present',
                              caption: sw ? '${widget.workspace.absentCount} hayupo' : '${widget.workspace.absentCount} absent',
                            ),
                          ),
                          Expanded(
                            child: widget.workspace.access.canViewFinance
                                ? MetricBlock(
                                    value: formatCompactTzs(widget.workspace.totalOutstandingFees),
                                    label: sw ? 'Deni' : 'Outstanding',
                                    caption: sw ? '${widget.workspace.learnersWithBalanceCount} wanadaiwa' : '${widget.workspace.learnersWithBalanceCount} owing',
                                  )
                                : widget.workspace.access.canViewHostels
                                    ? MetricBlock(
                                        value: '${SchoolProfile.hostels.length}',
                                        label: sw ? 'Mabweni' : 'Hostel wings',
                                        caption: sw ? '${widget.workspace.boarderCount} wa bweni' : '${widget.workspace.boarderCount} boarders',
                                      )
                                    : widget.workspace.access.canViewTransport
                                        ? MetricBlock(
                                            value: '${SchoolProfile.routes.length}',
                                            label: sw ? 'Njia za basi' : 'Bus routes',
                                            caption: sw ? '${widget.workspace.dayScholarCount} abiria' : '${widget.workspace.dayScholarCount} riders',
                                          )
                                        : MetricBlock(
                                            value: '4',
                                            label: sw ? 'Darasa' : 'Forms',
                                            caption: 'O-Level F1–F4',
                                          ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: Space.md),
                    TextField(
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: sw ? 'Tafuta jina, ALT-2026 ID, bweni, njia au mlezi' : 'Search name, ALT-2026 ID, wing, route or guardian',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _search.text.isEmpty
                            ? IconButton(
                                tooltip: sw ? 'Chapisha PDF ya orodha iliyochujwa' : 'Print filtered register PDF',
                                onPressed: () => _printRegister(visible),
                                icon: const Icon(Icons.print_rounded),
                              )
                            : IconButton(
                                tooltip: sw ? 'Futa utafutaji' : 'Clear search',
                                onPressed: () {
                                  _search.clear();
                                  setState(() {});
                                },
                                icon: const Icon(Icons.close_rounded),
                              ),
                      ),
                    ),
                    const SizedBox(height: Space.md),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final cls in _classFilters) ...[
                            ChoicePill(
                              label: _registerLabel(cls, sw),
                              selected: _selectedClass == cls,
                              onSelected: () => setState(() => _selectedClass = cls),
                            ),
                            const SizedBox(width: Space.xs),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: Space.sm),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final filter in widget.workspace.access.canViewFinance
                              ? _statusFilters
                              : const <String>['All', 'Boarder', 'Day', 'Absent / Late']) ...[
                            ChoicePill(
                              label: _registerLabel(filter, sw),
                              compact: true,
                              selected: _statusFilter == filter,
                              onSelected: () => setState(() => _statusFilter = filter),
                            ),
                            const SizedBox(width: Space.xs),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: Space.md),
                    Row(
                      children: [
                        Expanded(
                          child: SectionHead(
                            title: _selectedClass == 'All'
                                ? (sw ? 'Orodha' : 'Directory')
                                : _registerLabel(_selectedClass, sw),
                            trailing: sw ? '${visible.length} zimeonyeshwa' : '${visible.length} shown',
                          ),
                        ),
                        const SizedBox(width: Space.xs),
                        TextButton.icon(
                          onPressed: () => _printRegister(visible),
                          icon: const Icon(Icons.print_outlined, size: 18),
                          label: Text(sw ? 'Chapisha PDF' : 'Print PDF'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (visible.isEmpty)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, Space.dockClearance),
                sliver: SliverToBoxAdapter(
                  child: EmptyState(
                    title: sw ? 'Hakuna wanafunzi waliofanana' : 'No matching learners',
                    body: sw
                        ? 'Jaribu kufuta utafutaji au chagua kichuja tofauti cha darasa.'
                        : 'Try clearing the search query or choosing a different class filter.',
                    action: OutlinedButton(
                      onPressed: () {
                        _search.clear();
                        setState(() {
                          _selectedClass = 'All';
                          _statusFilter = 'All';
                        });
                      },
                      child: Text(sw ? 'Weka upya vichujio' : 'Reset filters'),
                    ),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.dockClearance),
                sliver: SliverList.separated(
                  itemCount: visible.length,
                  separatorBuilder: (_, __) => const SizedBox(height: Space.sm),
                  itemBuilder: (context, index) {
                    final learner = visible[index];
                    return _LearnerRowCard(
                      learner: learner,
                      extra: widget.workspace.extraFor(learner.id),
                      photo: widget.workspace.photoFor(learner.id),
                      attendance: widget.workspace.attendanceFor(learner.id),
                      showBalance: widget.workspace.access.canViewFinance,
                      onTap: () => showLearnerDetail(
                        context: context,
                        workspace: widget.workspace,
                        learnerId: learner.id,
                      ),
                    );
                  },
                ),
              ),
          ],
        );
      },
    );
  }
}

class _LearnerRowCard extends StatelessWidget {
  const _LearnerRowCard({
    required this.learner,
    required this.extra,
    required this.photo,
    required this.attendance,
    required this.showBalance,
    required this.onTap,
  });

  final Learner learner;
  final LearnerExtra extra;
  final Uint8List? photo;
  final String attendance;
  final bool showBalance;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    final sw = ShuleLocaleScope.isSwahiliOf(context);
    final owes = (learner.balance ?? 0) > 0;
    final tag = extra.hostel.isNotEmpty ? extra.hostel : extra.route;
    return ShuleGlassCard(
      padding: const EdgeInsets.all(Space.md),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: tokens.mutedSurface,
              shape: BoxShape.circle,
              border: Border.all(color: tokens.border, width: 1),
            ),
            clipBehavior: Clip.antiAlias,
            alignment: Alignment.center,
            child: photo != null
                ? Image.memory(photo!, width: 44, height: 44, fit: BoxFit.cover)
                : Text(
                    learner.initials,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: tokens.ink,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  learner.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 14.5),
                ),
                const SizedBox(height: 2),
                Text(
                  '${learner.id} · ${learner.className} · ${tag.isNotEmpty ? tag : learner.type}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 5),
                Wrap(
                  spacing: Space.xs,
                  runSpacing: Space.xs,
                  children: [
                    StatusPill(
                      label: _registerLabel(attendance, sw),
                      background: attendance == 'Present'
                          ? tokens.success.withValues(alpha: 0.14)
                          : attendance == 'Absent'
                              ? tokens.danger.withValues(alpha: 0.14)
                              : tokens.warning.withValues(alpha: 0.16),
                      foreground: attendance == 'Present'
                          ? tokens.success
                          : attendance == 'Absent'
                              ? tokens.danger
                              : tokens.warning,
                    ),
                    if (showBalance)
                      StatusPill(
                        label: owes ? formatTzs(learner.balance) : (sw ? 'Wamelipa' : 'Cleared'),
                        background: owes ? tokens.blueWash : tokens.success.withValues(alpha: 0.12),
                        foreground: owes ? tokens.blueInk : tokens.success,
                      ),
                    StatusPill(
                      label: sw ? '${extra.conductPoints} pointi' : '${extra.conductPoints} PTS',
                      background: tokens.innerSurface,
                      foreground: tokens.inkMuted,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: Space.xs),
          Icon(Icons.chevron_right_rounded, color: tokens.inkMuted),
        ],
      ),
    );
  }
}
