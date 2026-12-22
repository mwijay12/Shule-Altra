/// Campus Care: Sick Bay (Zahanati ya Shule) & Gate Pass / Exeat Management.
///
/// Built specifically for Tanzanian Day & Boarding schools so matrons, nurses,
/// wardens, and school admins track sick learners, hospital referrals, parent
/// notifications, and authorized gate check-outs / returns in real time.
library;

import 'package:flutter/material.dart';

import '../app/locale_controller.dart';
import '../data/demo_school_store.dart';
import '../data/learner.dart';
import '../design/card_art.dart';
import '../design/glass.dart';
import '../design/tokens.dart';
import '../design/widgets.dart';

/// Swahili labels for stored disposition/status values (values stay English).
String _careLabel(String value, bool sw) {
  if (!sw) return value;
  return switch (value) {
    'Resting' => 'Pumziko',
    'Returned to Class' => 'Amerudi Darasani',
    'Hospital Referral' => 'Kuelekezwa Hospitali',
    'Approved' => 'Imeidhinishwa',
    'Checked Out' => 'Ametoka',
    'Returned' => 'Amerudi',
    _ => value,
  };
}

class CampusCareScreen extends StatefulWidget {
  const CampusCareScreen({super.key, required this.workspace});

  final SchoolWorkspace workspace;

  @override
  State<CampusCareScreen> createState() => _CampusCareScreenState();
}

class _CampusCareScreenState extends State<CampusCareScreen> {
  String _tab = 'sickbay'; // 'sickbay' | 'gatepass'

  void _openSickBaySheet(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    final sw = ShuleLocaleScope.isSwahiliOf(context);
    var search = '';
    Learner? picked = widget.workspace.learners.isNotEmpty
        ? widget.workspace.learners.first
        : null;
    final symptomsCtrl = TextEditingController();
    final treatmentCtrl = TextEditingController();
    var disposition = 'Resting';
    var notifyParent = true;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final matches = widget.workspace.learners.where((l) {
            if (search.isEmpty) return true;
            final q = search.toLowerCase();
            return l.name.toLowerCase().contains(q) || l.id.toLowerCase().contains(q);
          }).take(12).toList();

          return Container(
            height: MediaQuery.sizeOf(ctx).height * 0.84,
            decoration: BoxDecoration(
              color: tokens.canvas,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(Corners.hero)),
              border: Border.all(color: tokens.border),
            ),
            padding: EdgeInsets.fromLTRB(
              Space.lg,
              Space.md,
              Space.lg,
              MediaQuery.of(ctx).viewInsets.bottom + Space.lg,
            ),
            child: SingleChildScrollView(
              child: Column(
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
                  Text(sw ? 'Rekodi Ziara ya Zahanati' : 'Record Sick Bay Visit', style: Theme.of(ctx).textTheme.headlineSmall),
                  Text(
                    sw
                        ? 'Rekodi dalili, dawa ya kwanza, na hali ya kumjulisha mlezi.'
                        : 'Log symptoms, first-aid medication, and guardian notification status.',
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                  const SizedBox(height: Space.sm),
                  TextField(
                    onChanged: (v) => setModalState(() => search = v.trim()),
                    decoration: const InputDecoration(
                      isDense: true,
                      hintText: sw ? 'Tafuta mwanafunzi (500+ tayari)…' : 'Search learner (500+ ready)…',
                      prefixIcon: Icon(Icons.search_rounded, size: 18),
                    ),
                  ),
                  const SizedBox(height: Space.xs),
                  SizedBox(
                    height: 38,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: matches.length,
                      separatorBuilder: (_, __) => const SizedBox(width: Space.xs),
                      itemBuilder: (_, idx) {
                        final l = matches[idx];
                        return ChoicePill(
                          label: '${l.name} (${l.className})',
                          compact: true,
                          selected: picked?.id == l.id,
                          onSelected: () => setModalState(() => picked = l),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                  TextField(
                    controller: symptomsCtrl,
                    decoration: const InputDecoration(
                      labelText: sw ? 'Dalili / Uchunguzi' : 'Symptoms / Observation',
                      hintText: sw ? 'mf. Hombo 38.2C, maumivu ya tumbo, msongo wa mchezo…' : 'e.g. Fever 38.2C, stomach ache, sports sprain…',
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                  TextField(
                    controller: treatmentCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: sw ? 'Dawa ya Kwanza / Iliyotolewa' : 'First Aid / Medication Given',
                      hintText: sw ? 'mf. Paracetamol, ORS, barafu, kuelekezwa kliniki…' : 'e.g. Paracetamol, ORS, ice compress, clinic referral…',
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                  Wrap(
                    spacing: Space.xs,
                    runSpacing: Space.xs,
                    children: [
                      for (final d in const ['Resting', 'Returned to Class', 'Hospital Referral'])
                        ChoicePill(
                          label: _careLabel(d, sw),
                          compact: true,
                          selected: disposition == d,
                          onSelected: () => setModalState(() => disposition = d),
                        ),
                    ],
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(sw ? 'Mlezi Amefahamiwa' : 'Parent / Guardian Notified'),
                    subtitle: Text(picked != null ? picked!.guardianPhone : ''),
                    value: notifyParent,
                    onChanged: (v) => setModalState(() => notifyParent = v),
                  ),
                  const SizedBox(height: Space.sm),
                  FilledButton.icon(
                    onPressed: picked == null
                        ? null
                        : () {
                            if (symptomsCtrl.text.trim().isEmpty) return;
                            widget.workspace.recordSickBayVisit(
                              learner: picked!,
                              symptoms: symptomsCtrl.text,
                              treatment: treatmentCtrl.text,
                              disposition: disposition,
                              parentNotified: notifyParent,
                            );
                            Navigator.pop(ctx);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(sw ? 'Ziara ya zahanati imeandikwa kwa ${picked!.name}.' : 'Logged Sick Bay visit for ${picked!.name}.')),
                            );
                          },
                    icon: const Icon(Icons.local_hospital_rounded, size: 18),
                    label: Text(sw ? 'Hifadhi Kumbukumbu ya Zahanati' : 'Save Sick Bay Record'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _openGatePassSheet(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    final sw = ShuleLocaleScope.isSwahiliOf(context);
    var search = '';
    Learner? picked = widget.workspace.learners.isNotEmpty
        ? widget.workspace.learners.first
        : null;
    final reasonCtrl = TextEditingController();
    final escortCtrl = TextEditingController(text: picked?.guardianName ?? '');
    final phoneCtrl = TextEditingController(text: picked?.guardianPhone ?? '');

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final matches = widget.workspace.learners.where((l) {
            if (search.isEmpty) return true;
            final q = search.toLowerCase();
            return l.name.toLowerCase().contains(q) || l.id.toLowerCase().contains(q);
          }).take(12).toList();

          return Container(
            height: MediaQuery.sizeOf(ctx).height * 0.82,
            decoration: BoxDecoration(
              color: tokens.canvas,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(Corners.hero)),
              border: Border.all(color: tokens.border),
            ),
            padding: EdgeInsets.fromLTRB(
              Space.lg,
              Space.md,
              Space.lg,
              MediaQuery.of(ctx).viewInsets.bottom + Space.lg,
            ),
            child: SingleChildScrollView(
              child: Column(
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
                  Text(sw ? 'Toa Kibali Rasmi cha Geti (Exeat)' : 'Issue Official Gate Pass (Exeat)', style: Theme.of(ctx).textTheme.headlineSmall),
                  Text(
                    sw
                        ? 'Usalama unathibitisha kuchukua na kurudi kwa mlezi aliyoidhinishwa mlango wa shule.'
                        : 'Security verifies authorized guardian pickup & return at the school gate.',
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                  const SizedBox(height: Space.sm),
                  TextField(
                    onChanged: (v) => setModalState(() => search = v.trim()),
                    decoration: const InputDecoration(
                      isDense: true,
                      hintText: 'Search learner (500+ ready)…',
                      prefixIcon: Icon(Icons.search_rounded, size: 18),
                    ),
                  ),
                  const SizedBox(height: Space.xs),
                  SizedBox(
                    height: 38,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: matches.length,
                      separatorBuilder: (_, __) => const SizedBox(width: Space.xs),
                      itemBuilder: (_, idx) {
                        final l = matches[idx];
                        return ChoicePill(
                          label: '${l.name} (${l.className})',
                          compact: true,
                          selected: picked?.id == l.id,
                          onSelected: () {
                            setModalState(() {
                              picked = l;
                              escortCtrl.text = l.guardianName;
                              phoneCtrl.text = l.guardianPhone;
                            });
                          },
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                  TextField(
                    controller: reasonCtrl,
                    decoration: const InputDecoration(
                      labelText: sw ? 'Sababu ya Exeat / Kibali cha Geti' : 'Reason for Exeat / Gate Pass',
                      hintText: sw ? 'mf. Kliniki ya hospitali, kuchukua katikati ya muhula, dharura ya kifamilia…' : 'e.g. Hospital clinic, Mid-term pickup, Family emergency…',
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                  TextField(
                    controller: escortCtrl,
                    decoration: InputDecoration(labelText: sw ? 'Jina la Mlezi aliyoidhinishwa' : 'Authorized Escort / Parent Name'),
                  ),
                  const SizedBox(height: Space.sm),
                  TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(labelText: sw ? 'Namba ya Simu ya Mlezi' : 'Escort Phone Number'),
                  ),
                  const SizedBox(height: Space.md),
                  FilledButton.icon(
                    onPressed: picked == null
                        ? null
                        : () {
                            if (reasonCtrl.text.trim().isEmpty) return;
                            widget.workspace.issueGatePass(
                              learner: picked!,
                              reason: reasonCtrl.text,
                              escortName: escortCtrl.text,
                              escortPhone: phoneCtrl.text,
                            );
                            Navigator.pop(ctx);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(sw ? 'Kibali cha geti kimetolewa kwa ${picked!.name}.' : 'Issued Gate Pass for ${picked!.name}.')),
                            );
                          },
                    icon: const Icon(Icons.verified_user_rounded, size: 18),
                    label: Text(sw ? 'Idhinisha Kibali cha Geti' : 'Approve Gate Pass'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    final sw = ShuleLocaleScope.isSwahiliOf(context);
    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(title: Text(sw ? 'Zahanati na Kibali cha Geti' : 'Sick Bay & Gate Pass')),
      body: ShuleBackdrop(
        child: ListenableBuilder(
          listenable: widget.workspace,
          builder: (context, _) {
            return ListView(
              padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.xl),
              children: [
                ShuleArtSurface(
                  motif: CardArtMotif.orbits,
                  child: ShuleGlassCard(
                    glowCorner: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: MetricBlock(
                                value: '${widget.workspace.activeSickBayCount}',
                                label: sw ? 'Zahanatini' : 'In Sick Bay',
                                caption: sw ? '${widget.workspace.sickBayVisits.length} kumbukumbu zote' : '${widget.workspace.sickBayVisits.length} total logs',
                              ),
                            ),
                            Expanded(
                              child: MetricBlock(
                                value: '${widget.workspace.activeGateOutCount}',
                                label: sw ? 'Nje kwa Exeat' : 'Out on Exeat',
                                caption: sw ? '${widget.workspace.gatePasses.length} vitambulisho' : '${widget.workspace.gatePasses.length} passes',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: Space.md),
                        Wrap(
                          spacing: Space.xs,
                          runSpacing: Space.xs,
                          children: [
                            FilledButton.icon(
                              onPressed: () => _openSickBaySheet(context),
                              icon: const Icon(Icons.medical_services_rounded, size: 18),
                              label: Text(sw ? 'Rekodi Zahanati' : 'Log Sick Bay'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => _openGatePassSheet(context),
                              icon: const Icon(Icons.badge_outlined, size: 18),
                              label: Text(sw ? 'Toa Kibali cha Geti' : 'Issue Gate Pass'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: Space.md),
                Row(
                  children: [
                    ChoicePill(
                      label: sw ? 'Zahanati' : 'Sick Bay (Zahanati)',
                      selected: _tab == 'sickbay',
                      onSelected: () => setState(() => _tab = 'sickbay'),
                    ),
                    const SizedBox(width: Space.xs),
                    ChoicePill(
                      label: sw ? 'Kibali cha Geti / Exeat' : 'Gate Pass / Exeat',
                      selected: _tab == 'gatepass',
                      onSelected: () => setState(() => _tab = 'gatepass'),
                    ),
                  ],
                ),
                const SizedBox(height: Space.md),
                if (_tab == 'sickbay') ...[
                  SectionHead(
                    title: sw ? 'Kumbukumbu za Zahanati' : 'Sick Bay Medical Log',
                    trailing: sw ? '${widget.workspace.sickBayVisits.length} ziara' : '${widget.workspace.sickBayVisits.length} visits',
                  ),
                  const SizedBox(height: Space.sm),
                  for (final v in widget.workspace.sickBayVisits) ...[
                    ShuleGlassCard(
                      padding: const EdgeInsets.all(Space.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const ShuleGlyph(icon: Icons.local_hospital_rounded, size: 38),
                              const SizedBox(width: Space.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('${v.learnerName} (${v.className})',
                                        style: Theme.of(context).textTheme.titleSmall),
                                    Text('${v.timeLabel} · ${v.recordedBy}',
                                        style: Theme.of(context).textTheme.labelSmall),
                                  ],
                                ),
                              ),
                              StatusPill(
                                label: _careLabel(v.disposition, sw),
                                background: v.disposition == 'Hospital Referral'
                                    ? tokens.danger.withValues(alpha: 0.14)
                                    : v.disposition == 'Resting'
                                        ? tokens.warning.withValues(alpha: 0.16)
                                        : tokens.success.withValues(alpha: 0.14),
                                foreground: v.disposition == 'Hospital Referral'
                                    ? tokens.danger
                                    : v.disposition == 'Resting'
                                        ? tokens.warning
                                        : tokens.success,
                              ),
                            ],
                          ),
                          const SizedBox(height: Space.xs),
                          Text(sw ? 'Dalili: ${v.symptoms}' : 'Symptoms: ${v.symptoms}', style: Theme.of(context).textTheme.bodySmall),
                          if (v.treatment.isNotEmpty)
                            Text(sw ? 'Matibabu: ${v.treatment}' : 'Treatment: ${v.treatment}', style: Theme.of(context).textTheme.bodySmall),
                          const SizedBox(height: Space.xs),
                          Row(
                            children: [
                              StatusPill(
                                label: v.parentNotified
                                    ? (sw ? 'Mlezi amefahamiwa' : 'Parent Notified')
                                    : (sw ? 'Mlezi anaksubiri' : 'Parent Pending'),
                                background: tokens.blueWash,
                                foreground: tokens.blueInk,
                              ),
                              const Spacer(),
                              if (v.disposition == 'Resting')
                                TextButton(
                                  onPressed: () => widget.workspace.updateSickBayDisposition(
                                    v.id,
                                    'Returned to Class',
                                  ),
                                  child: Text(sw ? 'Rudi Darasani' : 'Return to Class'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: Space.sm),
                  ],
                ] else ...[
                  SectionHead(
                    title: sw ? 'Vitambulisho vya Geti Vilivyoidhinishwa (Exeat)' : 'Authorized Gate Passes (Exeat)',
                    trailing: sw ? '${widget.workspace.gatePasses.length} kumbukumbu' : '${widget.workspace.gatePasses.length} records',
                  ),
                  const SizedBox(height: Space.sm),
                  for (final g in widget.workspace.gatePasses) ...[
                    ShuleGlassCard(
                      padding: const EdgeInsets.all(Space.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const ShuleGlyph(icon: Icons.verified_user_outlined, size: 38),
                              const SizedBox(width: Space.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('${g.learnerName} (${g.className})',
                                        style: Theme.of(context).textTheme.titleSmall),
                                    Text('${g.reason} · ${g.timeLabel}',
                                        style: Theme.of(context).textTheme.bodySmall),
                                    Text(sw ? 'Mwakilishi: ${g.escortName} (${g.escortPhone})' : 'Escort: ${g.escortName} (${g.escortPhone})',
                                        style: Theme.of(context).textTheme.labelSmall),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: Space.xs),
                          Row(
                            children: [
                              StatusPill(
                                label: _careLabel(g.status, sw),
                                background: g.status == 'Checked Out'
                                    ? tokens.warning.withValues(alpha: 0.16)
                                    : g.status == 'Returned'
                                        ? tokens.success.withValues(alpha: 0.14)
                                        : tokens.blueWash,
                                foreground: g.status == 'Checked Out'
                                    ? tokens.warning
                                    : g.status == 'Returned'
                                        ? tokens.success
                                        : tokens.blueInk,
                              ),
                              const Spacer(),
                              if (g.status == 'Approved')
                                TextButton(
                                  onPressed: () =>
                                      widget.workspace.updateGatePassStatus(g.id, 'Checked Out'),
                                  child: Text(sw ? 'Thibitisha Kutoka' : 'Check Out'),
                                ),
                              if (g.status == 'Checked Out')
                                TextButton(
                                  onPressed: () =>
                                      widget.workspace.updateGatePassStatus(g.id, 'Returned'),
                                  child: Text(sw ? 'Weka Amerudi' : 'Mark Returned'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: Space.sm),
                  ],
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
