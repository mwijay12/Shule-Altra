/// Maktaba ya Shule — School Past Papers, Marking Schemes, Notes & Offline Reader.
///
/// Embedded inside `School Day → Maktaba` so the unified 5-tab floating dock
/// (`Home · Learners · AI · School Day · More`) stays intact.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:shared_preferences/shared_preferences.dart';

import '../app/locale_controller.dart';
import '../data/demo_school_store.dart';
import '../data/learner.dart';
import '../design/card_art.dart';
import '../design/glass.dart';
import '../design/tokens.dart';
import '../design/widgets.dart';
import '../format.dart';
import '../services/device_services.dart';

/// Swahili labels for filter/status values (stored values stay English).
String _libLabel(String value, bool sw) {
  if (!sw) return value;
  return switch (value) {
    'All' => 'Zote',
    'Form 1–4' => 'Darasa 1–4',
    'Form 1' => 'Darasa 1',
    'Form 2' => 'Darasa 2',
    'Form 3' => 'Darasa 3',
    'Form 4' => 'Darasa 4',
    'General' => 'Jumla',
    'Past Papers' => 'Karatasi za Zamani',
    'Past Paper' => 'Karatasi ya Zamani',
    'Marking Schemes' => 'Majibu ya Kupima',
    'Marking Scheme' => 'Majibu ya Kupima',
    'Notes' => 'Vidokezo',
    'Revision Notes' => 'Vidokezo vya Kujisomea',
    'Syllabus' => 'Mwango wa Mtaala',
    'Returned' => 'Amerudisha',
    'Lost' => 'Amepotea',
    'Borrowed' => 'Amezikopisha',
    _ => value,
  };
}

class MaktabaView extends StatefulWidget {
  const MaktabaView({
    super.key,
    required this.workspace,
    this.onOpenAi,
  });

  final SchoolWorkspace workspace;
  final VoidCallback? onOpenAi;

  @override
  State<MaktabaView> createState() => _MaktabaViewState();
}

class _MaktabaViewState extends State<MaktabaView> {
  final TextEditingController _searchController = TextEditingController();
  String _mode = 'digital'; // 'digital' | 'physical'
  String _query = '';
  String _selectedLevel = 'All';
  String _selectedCategory = 'All';

  Set<String> _offlineIds = <String>{};
  int _monthlyBytes = 0;
  bool _prefsLoaded = false;

  static const _levels = <String>['All', 'Form 1–4', 'FTNA', 'CSEE', 'ACSEE'];
  static const _categories = <(String, String)>[
    ('All', 'All'),
    ('past_paper', 'Past Papers'),
    ('marking_scheme', 'Marking Schemes'),
    ('notes', 'Notes'),
  ];

  String get _monthKey {
    final now = DateTime.now();
    final mm = now.month.toString().padLeft(2, '0');
    return 'shule_maktaba_bytes_${now.year}_$mm';
  }

  static const _offlineKey = 'shule_maktaba_offline_ids';

  @override
  void initState() {
    super.initState();
    unawaited(_loadLocalUsage());
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadLocalUsage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedIds = prefs.getStringList(_offlineKey) ?? const <String>[];
      final savedBytes = prefs.getInt(_monthKey) ?? 0;
      if (!mounted) return;
      setState(() {
        _offlineIds = savedIds.toSet();
        _monthlyBytes = savedBytes;
        _prefsLoaded = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _prefsLoaded = true);
    }
  }

  Future<void> _saveOffline(LibraryItem item) async {
    ShuleHaptics.light();
    final already = _offlineIds.contains(item.id);
    if (already) {
      _openReaderSheet(context, item);
      return;
    }
    final addedBytes = item.fileSizeBytes > 0 ? item.fileSizeBytes : 180000;
    final nextIds = <String>{..._offlineIds, item.id};
    final nextBytes = _monthlyBytes + addedBytes;
    setState(() {
      _offlineIds = nextIds;
      _monthlyBytes = nextBytes;
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_offlineKey, nextIds.toList());
      await prefs.setInt(_monthKey, nextBytes);
    } catch (_) {}
    if (!mounted) return;
    final sw = ShuleLocaleScope.isSwahiliOf(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(sw
            ? 'Imehifadhiwa nje ya mtandao: "${item.title}" (${item.formattedSize}).'
            : 'Saved "${item.title}" offline (${item.formattedSize}).'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _resetDataMeter() async {
    ShuleHaptics.selection();
    setState(() => _monthlyBytes = 0);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_monthKey, 0);
    } catch (_) {}
  }

  void _askAiAboutPaper(LibraryItem item) {
    ShuleHaptics.light();
    widget.workspace.setAiPaperContext(item);
    widget.onOpenAi?.call();
  }

  LibraryItem? _linkedMarkingScheme(LibraryItem item) {
    if (item.markingSchemeId.isEmpty) return null;
    for (final candidate in widget.workspace.libraryItems) {
      if (candidate.id == item.markingSchemeId) return candidate;
    }
    return null;
  }

  String _formatMb(int bytes) {
    final mb = bytes / (1024 * 1024);
    if (mb < 0.1 && bytes > 0) {
      return '${(bytes / 1024).round()} KB';
    }
    return '${mb.toStringAsFixed(1)} MB';
  }

  Future<void> _printStudySheet(LibraryItem item) async {
    final sw = ShuleLocaleScope.isSwahiliOf(context);
    await ShulePdfService.printDocument(
      name: 'Maktaba_${item.id}.pdf',
      build: () async {
        final doc = pw.Document();
        doc.addPage(
          pw.Page(
            pageFormat: PdfPageFormat.a4,
            margin: const pw.EdgeInsets.all(32),
            build: (_) => pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  '${widget.workspace.identity.name} · MAKTABA YA SHULE',
                  style: pw.TextStyle(
                    fontSize: 11,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.blue900,
                  ),
                ),
                pw.SizedBox(height: 8),
                pw.Text(
                  item.title,
                  style: pw.TextStyle(
                    fontSize: 20,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 6),
                pw.Text(
                  '${item.examLevel} · ${item.subject} · ${item.year} · ${item.categoryLabel}',
                  style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey700),
                ),
                pw.Divider(height: 24),
                pw.Text(
                  sw ? 'Muhtasari wa Masomo & Mada Muhimu' : 'Study Brief & Key Topics',
                  style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
                ),
                pw.SizedBox(height: 8),
                pw.Text(
                  item.summaryText.isNotEmpty
                      ? item.summaryText
                      : (sw
                          ? 'Rasilimali rasmi za shule zilizowekwa na ${item.uploadedBy}.'
                          : 'Official school study material uploaded by ${item.uploadedBy}.'),
                  style: const pw.TextStyle(fontSize: 11.5, lineSpacing: 4),
                ),
                pw.SizedBox(height: 20),
                pw.Text(
                  sw ? 'Imeliweka na: ${item.uploadedBy}' : 'Uploaded by: ${item.uploadedBy}',
                  style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600),
                ),
                if (item.fileKey.isNotEmpty)
                  pw.Text(
                    sw ? 'Ufunguo wa Hifadhi ya Cloudinary: ${item.fileKey}' : 'Cloudinary Archive Key: ${item.fileKey}',
                    style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600),
                  ),
              ],
            ),
          ),
        );
        return doc.save();
      },
    );
  }

  void _openReaderSheet(BuildContext context, LibraryItem item) {
    final tokens = ShuleTokens.of(context);
    final sw = ShuleLocaleScope.isSwahiliOf(context);
    final scheme = _linkedMarkingScheme(item);
    final isOffline = _offlineIds.contains(item.id);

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
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: tokens.border,
                      borderRadius: BorderRadius.circular(Corners.pill),
                    ),
                  ),
                ),
                const SizedBox(height: Space.md),
                Wrap(
                  spacing: Space.xs,
                  runSpacing: Space.xs,
                  children: [
                    StatusPill(label: item.examLevel),
                    StatusPill(label: item.categoryLabel),
                    StatusPill(label: '${item.year}'),
                    StatusPill(
                      label: isOffline ? (sw ? 'Imehifadhiwa Nje' : 'Saved Offline') : item.formattedSize,
                      icon: isOffline ? Icons.offline_pin_rounded : Icons.cloud_outlined,
                    ),
                  ],
                ),
                const SizedBox(height: Space.sm),
                Text(
                  item.title,
                  style: Theme.of(ctx).textTheme.headlineSmall,
                ),
                const SizedBox(height: 4),
                Text(
                  sw ? '${item.subject} · Imeliweka ${item.uploadedBy}' : '${item.subject} · Uploaded by ${item.uploadedBy}',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: Space.md),
                ShuleGlassCard(
                  padding: const EdgeInsets.all(Space.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        sw ? 'Muhtasari wa Karatasi & Mwango wa Mtaala' : 'Paper Brief & Syllabus Scope',
                        style: Theme.of(ctx).textTheme.titleSmall,
                      ),
                      const SizedBox(height: Space.xs),
                      Text(
                        item.summaryText.isNotEmpty
                            ? item.summaryText
                            : (sw
                                ? 'Karatasi rasmi ya shule imesawazishwa kutoka kwa Maktaba ya Shule Altra.'
                                : 'Official school paper synced from Shule Altra Maktaba.'),
                        style: Theme.of(ctx).textTheme.bodyMedium,
                      ),
                      if (item.fileKey.isNotEmpty) ...[
                        const SizedBox(height: Space.sm),
                        Text(
                          sw ? 'Hifadhi ya Cloudinary · ${item.fileKey}' : 'Cloudinary Archive · ${item.fileKey}',
                          style: Theme.of(ctx).textTheme.labelSmall,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: Space.md),
                Wrap(
                  spacing: Space.sm,
                  runSpacing: Space.sm,
                  children: [
                    FilledButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _askAiAboutPaper(item);
                      },
                      icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                      label: const Text('Uliza AI kuhusu paper hii'),
                    ),
                    if (scheme != null)
                      OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _openReaderSheet(context, scheme);
                        },
                        icon: const Icon(Icons.fact_check_outlined, size: 18),
                        label: const Text('Fungua Majibu'),
                      ),
                    OutlinedButton.icon(
                      onPressed: () => _printStudySheet(item),
                      icon: const Icon(Icons.print_rounded, size: 18),
                      label: Text(sw ? 'Hamisha PDF' : 'Export PDF'),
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

  void _openAddResourceSheet(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    final sw = ShuleLocaleScope.isSwahiliOf(context);
    final allowedSubjects = widget.workspace.allowedTeacherSubjects.toList();
    final isAcademic = widget.workspace.isAcademicMaster;
    final titleCtrl = TextEditingController();
    var selectedSubject =
        allowedSubjects.isNotEmpty ? allowedSubjects.first : 'Physics';
    final yearCtrl = TextEditingController(text: '2026');
    final urlCtrl = TextEditingController();
    final summaryCtrl = TextEditingController();
    var category = 'past_paper';
    var examLevel = 'CSEE';
    Uint8List? attachedScanBytes;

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
                Text(sw ? 'Ongeza Karatasi ya Mtihani / Faili ya Masomo' : 'Add Past Exam / Study File', style: Theme.of(ctx).textTheme.headlineSmall),
                Text(
                  isAcademic
                      ? (sw
                          ? 'Ufikiaji wa Msimamizi wa Masomo: weka karatasi kwa kila somo.'
                          : 'Academic Master / Admin access: upload papers for any subject.')
                      : (sw
                          ? 'Mkoa wa Mwalimu wa Soma: weka mitihani ya zamani na vidokezo kwa masomo yako.'
                          : 'Subject Teacher scope: upload past exams & notes for your assigned subjects.'),
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: Space.md),
                TextField(
                  controller: titleCtrl,
                  decoration: InputDecoration(
                    labelText: sw ? 'Kichwa cha rasilimali' : 'Resource title',
                    hintText: sw ? 'mf. CSEE 2025: Karatasi ya Physics 1' : 'e.g. CSEE 2025: Physics Paper 1',
                  ),
                ),
                const SizedBox(height: Space.sm),
                Text(sw ? 'Somo (${isAcademic ? 'Zote' : 'Zilizopewa Tu'})' : 'Subject (${isAcademic ? 'All' : 'Assigned Only'})',
                    style: Theme.of(ctx).textTheme.labelMedium),
                const SizedBox(height: Space.xs),
                Wrap(
                  spacing: Space.xs,
                  runSpacing: Space.xs,
                  children: [
                    for (final s in (isAcademic ? NectaGrading.subjects : allowedSubjects))
                      ChoicePill(
                        label: s,
                        compact: true,
                        selected: selectedSubject == s,
                        onSelected: () => setModalState(() => selectedSubject = s),
                      ),
                  ],
                ),
                const SizedBox(height: Space.sm),
                Text(sw ? 'Kiwango cha Mtihani' : 'Exam Level', style: Theme.of(ctx).textTheme.labelMedium),
                const SizedBox(height: Space.xs),
                Wrap(
                  spacing: Space.xs,
                  runSpacing: Space.xs,
                  children: [
                    for (final lvl in const ['Form 1–4', 'FTNA', 'CSEE', 'ACSEE'])
                      ChoicePill(
                        label: _libLabel(lvl, sw),
                        compact: true,
                        selected: examLevel == lvl,
                        onSelected: () => setModalState(() => examLevel = lvl),
                      ),
                  ],
                ),
                const SizedBox(height: Space.sm),
                Text(sw ? 'Aina' : 'Category', style: Theme.of(ctx).textTheme.labelMedium),
                const SizedBox(height: Space.xs),
                Wrap(
                  spacing: Space.xs,
                  runSpacing: Space.xs,
                  children: [
                    for (final cat in const [
                      ('past_paper', 'Past Paper'),
                      ('marking_scheme', 'Marking Scheme'),
                      ('notes', 'Revision Notes'),
                      ('syllabus', 'Syllabus'),
                    ])
                      ChoicePill(
                        label: _libLabel(cat.$2, sw),
                        compact: true,
                        selected: category == cat.$1,
                        onSelected: () => setModalState(() => category = cat.$1),
                      ),
                  ],
                ),
                const SizedBox(height: Space.sm),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: yearCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: sw ? 'Mwaka wa Mtihani' : 'Exam Year'),
                      ),
                    ),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      flex: 2,
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await ShuleMediaService.pickPhoto(fromCamera: false);
                          if (picked != null) {
                            setModalState(() => attachedScanBytes = picked);
                          }
                        },
                        icon: Icon(
                          attachedScanBytes != null
                              ? Icons.check_circle_rounded
                              : Icons.photo_library_outlined,
                          size: 18,
                        ),
                        label: Text(
                          attachedScanBytes != null
                              ? (sw
                                  ? 'Scan Imebandikwa (${(attachedScanBytes!.length / 1024).round()} KB)'
                                  : 'Scan Attached (${(attachedScanBytes!.length / 1024).round()} KB)')
                              : (sw ? 'Bandika Picha / Scan' : 'Attach Photo / Scan'),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Space.sm),
                TextField(
                  controller: urlCtrl,
                  decoration: InputDecoration(
                    labelText: sw ? 'URL ya PDF / Cloudinary (hiari)' : 'PDF / Cloudinary URL (optional)',
                    hintText: 'https://res.cloudinary.com/...',
                  ),
                ),
                const SizedBox(height: Space.sm),
                TextField(
                  controller: summaryCtrl,
                  maxLines: 3,
                  decoration: InputDecoration(
                    labelText: sw ? 'Mada muhimu / muhtasari wa masomo wa AI' : 'Key topics / AI study brief',
                    hintText: sw
                        ? 'Vipengele na fomula zilizomo kwenye karatasi hii…'
                        : 'Sections and formulas covered in this paper…',
                  ),
                ),
                const SizedBox(height: Space.md),
                FilledButton.icon(
                  onPressed: () {
                    final title = titleCtrl.text.trim();
                    if (title.length < 3) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        SnackBar(content: Text(sw ? 'Weka kichwa cha rasilimali.' : 'Enter a resource title.')),
                      );
                      return;
                    }
                    final year = int.tryParse(yearCtrl.text.trim()) ?? DateTime.now().year;
                    final rawUrl = urlCtrl.text.trim();
                    final safeUrl = rawUrl.startsWith('https://') || rawUrl.startsWith('http://')
                        ? rawUrl
                        : '';
                    final item = LibraryItem(
                      id: 'lib-${DateTime.now().millisecondsSinceEpoch}',
                      title: title,
                      category: category,
                      examLevel: examLevel,
                      subject: selectedSubject,
                      year: year.clamp(1990, 2035),
                      fileUrl: safeUrl,
                      fileSizeBytes: attachedScanBytes?.length ?? 320000,
                      summaryText: summaryCtrl.text.trim(),
                      uploadedBy: widget.workspace.activeStaff.fullName,
                    );
                    widget.workspace.addLibraryResource(item);
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(sw ? 'Imechapishwa "$title" ($selectedSubject) kwenye Maktaba.' : 'Published "$title" ($selectedSubject) to Maktaba.')),
                    );
                  },
                  icon: const Icon(Icons.upload_file_rounded, size: 18),
                  label: Text(sw ? 'Chapisha kwenye Maktaba' : 'Publish to Maktaba'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openRegisterBookSheet(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    final sw = ShuleLocaleScope.isSwahiliOf(context);
    final titleCtrl = TextEditingController();
    final codeCtrl = TextEditingController(text: 'TIE-PHY-F4');
    final shelfCtrl = TextEditingController(text: 'SHELF A-03');
    final copiesCtrl = TextEditingController(text: '40');
    final costCtrl = TextEditingController(text: '18000');
    var subject = 'Physics';
    var formLevel = 'Form 4';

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
                Text(sw ? 'Sajili Kitabu Halisi cha Maktaba' : 'Register Physical Library Book', style: Theme.of(ctx).textTheme.headlineSmall),
                Text(
                  sw
                      ? 'Hifadhi vitabu vya TIE, riwaya, au vipeperushi vya kujisomea pamoja na idadi za nukta na msimbo wa rafu.'
                      : 'Catalog TIE textbooks, novels, or revision booklets with copy counts & shelf code.',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: Space.md),
                TextField(
                  controller: titleCtrl,
                  decoration: InputDecoration(
                    labelText: sw ? 'Kichwa cha Kitabu' : 'Book Title',
                    hintText: sw ? 'mf. TIE Biology for Secondary Schools — Form 4' : 'e.g. TIE Biology for Secondary Schools — Form 4',
                  ),
                ),
                const SizedBox(height: Space.sm),
                Wrap(
                  spacing: Space.xs,
                  runSpacing: Space.xs,
                  children: [
                    for (final s in NectaGrading.subjects.take(8))
                      ChoicePill(
                        label: s,
                        compact: true,
                        selected: subject == s,
                        onSelected: () => setModalState(() => subject = s),
                      ),
                  ],
                ),
                const SizedBox(height: Space.sm),
                Wrap(
                  spacing: Space.xs,
                  children: [
                    for (final f in const ['Form 1', 'Form 2', 'Form 3', 'Form 4', 'General'])
                      ChoicePill(
                        label: _libLabel(f, sw),
                        compact: true,
                        selected: formLevel == f,
                        onSelected: () => setModalState(() => formLevel = f),
                      ),
                  ],
                ),
                const SizedBox(height: Space.sm),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: codeCtrl,
                        decoration: InputDecoration(labelText: sw ? 'Msimbo wa Kitabu / ISBN' : 'Book Code / ISBN'),
                      ),
                    ),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      child: TextField(
                        controller: shelfCtrl,
                        decoration: InputDecoration(labelText: sw ? 'Namba ya Rafu' : 'Shelf No.'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Space.sm),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: copiesCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: sw ? 'Idadi ya Nukta' : 'Total Copies'),
                      ),
                    ),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      child: TextField(
                        controller: costCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: sw ? 'Faini ya Kupoteza (TZS)' : 'Lost Fine (TZS)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Space.md),
                FilledButton.icon(
                  onPressed: () {
                    if (titleCtrl.text.trim().length < 3) return;
                    widget.workspace.registerPhysicalBook(
                      title: titleCtrl.text,
                      subject: subject,
                      formLevel: formLevel,
                      code: codeCtrl.text,
                      shelf: shelfCtrl.text,
                      totalCopies: int.tryParse(copiesCtrl.text.trim()) ?? 20,
                      replacementCostTzs: double.tryParse(costCtrl.text.trim()) ?? 15000,
                    );
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(sw ? 'Kitabu "${titleCtrl.text.trim()}" kimesajiliwa kwenye Maktaba Halisi.' : 'Registered "${titleCtrl.text.trim()}" into Physical Library.')),
                    );
                  },
                  icon: const Icon(Icons.library_add_rounded, size: 18),
                  label: Text(sw ? 'Sajili Kichwa cha Kitabu' : 'Register Book Title'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openBorrowBookSheet(BuildContext context, PhysicalBook book) {
    final tokens = ShuleTokens.of(context);
    final sw = ShuleLocaleScope.isSwahiliOf(context);
    var search = '';
    Learner? picked = widget.workspace.learners.isNotEmpty
        ? widget.workspace.learners.first
        : null;
    final copyCtrl = TextEditingController(text: '${book.code}-${(book.borrowedCopies + 1).toString().padLeft(3, '0')}');
    final dueCtrl = TextEditingController(text: 'End of Term 2');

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
            height: MediaQuery.sizeOf(ctx).height * 0.78,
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
                  Text(sw ? 'Toa Kitabu (Azima)' : 'Issue Book (Azima)', style: Theme.of(ctx).textTheme.headlineSmall),
                  Text(
                    sw ? '${book.title} (${book.availableCopies} zinapatikana)' : '${book.title} (${book.availableCopies} copies available)',
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                  const SizedBox(height: Space.sm),
                  TextField(
                    onChanged: (v) => setModalState(() => search = v.trim()),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: sw ? 'Tafuta jina la mkopeshaji au ID…' : 'Search borrower name or ID…',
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
                    controller: copyCtrl,
                    decoration: InputDecoration(labelText: sw ? 'Msimbo wa Nukta / Muhuri' : 'Copy Serial / Stamp Code'),
                  ),
                  const SizedBox(height: Space.sm),
                  TextField(
                    controller: dueCtrl,
                    decoration: InputDecoration(labelText: sw ? 'Tarehe ya Kurudisha' : 'Return Due Date'),
                  ),
                  const SizedBox(height: Space.md),
                  FilledButton.icon(
                    onPressed: picked == null
                        ? null
                        : () {
                            final ok = widget.workspace.borrowPhysicalBook(
                              bookId: book.id,
                              learner: picked!,
                              copyCode: copyCtrl.text,
                              dueDateLabel: dueCtrl.text,
                            );
                            Navigator.pop(ctx);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  ok
                                      ? (sw
                                          ? 'Kitabu ${book.title} kimetolewa kwa ${picked!.name}.'
                                          : 'Issued ${book.title} to ${picked!.name}.')
                                      : (sw
                                          ? 'Hakuna nukta zilizobaki za kichwa hiki.'
                                          : 'No available copies left for this title.'),
                                ),
                              ),
                            );
                          },
                    icon: const Icon(Icons.menu_book_rounded, size: 18),
                    label: Text(sw ? 'Thibitisha Kutoa Kitabu' : 'Confirm Book Issue'),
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
    final items = widget.workspace.libraryItems;
    final filtered = items.where((item) {
      if (_selectedLevel != 'All' && item.examLevel != _selectedLevel) {
        return false;
      }
      if (_selectedCategory != 'All' && item.category != _selectedCategory) {
        return false;
      }
      if (_query.isNotEmpty) {
        final q = _query.toLowerCase();
        final hay = '${item.title} ${item.subject} ${item.examLevel} ${item.year} ${item.summaryText}'
            .toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();

    final canUpload = widget.workspace.access.canViewAcademics;
    const bundleBudgetBytes = 50 * 1024 * 1024; // 50 MB visual reference bar
    final bundleProgress = (_monthlyBytes / bundleBudgetBytes).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ShuleArtSurface(
          motif: CardArtMotif.books,
          child: ShuleGlassCard(
            glowCorner: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          StatusPill(
                            label: sw ? 'Cloudinary CDN · Tayari Nje ya Mtandao' : 'Cloudinary CDN · Offline Ready',
                            icon: Icons.cloud_done_outlined,
                          ),
                          const SizedBox(height: Space.xs),
                          Text(
                            sw ? 'Hifadhi ya Masomo ya Shule' : 'School Study Vault',
                            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                          Text(
                            sw
                                ? 'Karatasi za zamani, majibu ya kupima na vidokezo vimesawazishwa kati ya Wavuti na Simu.'
                                : 'Past papers, marking schemes & notes synced across Web and Mobile.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    if (MediaQuery.sizeOf(context).width >= 355 &&
                        MediaQuery.textScalerOf(context).scale(1.0) <= 1.25) ...[
                      const SizedBox(width: Space.sm),
                      SizedBox(
                        width: 82,
                        height: 82,
                        child: ExcludeSemantics(
                          child: Image.asset(
                            'assets/images/maktaba_books.png',
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: Space.md),
                Row(
                  children: [
                    Expanded(
                      child: MetricBlock(
                        value: '${items.length}',
                        label: sw ? 'Faili za Maktaba' : 'Maktaba files',
                        caption: sw ? 'Zimesawazishwa · Cloudinary' : 'Synced · Cloudinary',
                      ),
                    ),
                    Expanded(
                      child: MetricBlock(
                        value: '${_offlineIds.length}',
                        label: sw ? 'Imehifadhiwa nje' : 'Saved offline',
                        caption: sw ? 'Tayari bila data' : 'Zero-data ready',
                      ),
                    ),
                    Expanded(
                      child: MetricBlock(
                        value: _prefsLoaded ? _formatMb(_monthlyBytes) : '0.0 MB',
                        label: sw ? 'Kifurushi kilichotumika' : 'Bundle used',
                        caption: sw ? 'Mwezi huu' : 'This month',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Space.sm),
                ClipRRect(
                  borderRadius: BorderRadius.circular(Corners.pill),
                  child: LinearProgressIndicator(
                    value: bundleProgress,
                    minHeight: 6,
                    backgroundColor: tokens.blueWash,
                    valueColor: AlwaysStoppedAnimation<Color>(tokens.primary),
                  ),
                ),
                const SizedBox(height: Space.xs),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        sw
                            ? 'Kipimo cha Kuokoa Data Tanzania · vipakuliwa vinabaki kuhifadhiwa nje'
                            : 'Tanzania Data-Saver meter · downloads stay cached offline',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ),
                    if (_monthlyBytes > 0)
                      TextButton(
                        onPressed: _resetDataMeter,
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        child: Text(sw ? 'Weka upya' : 'Reset'),
                      ),
                  ],
                ),
                if (canUpload) ...[
                  const SizedBox(height: Space.xs),
                  Wrap(
                    spacing: Space.xs,
                    runSpacing: Space.xs,
                    children: [
                      FilledButton.icon(
                        onPressed: () => _mode == 'digital'
                            ? _openAddResourceSheet(context)
                            : _openRegisterBookSheet(context),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: Text(
                          _mode == 'digital'
                              ? (sw ? 'Ongeza Karatasi / Vidokezo' : 'Add Past Paper / Notes')
                              : (sw ? 'Sajili Kitabu Halisi' : 'Register Physical Book'),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: Space.md),
        Row(
          children: [
            ChoicePill(
              label: sw ? 'Hifadhi ya Kidijitali (${items.length})' : 'Digital Vault (${items.length})',
              selected: _mode == 'digital',
              onSelected: () => setState(() => _mode = 'digital'),
            ),
            const SizedBox(width: Space.xs),
            ChoicePill(
              label: sw ? 'Vitabu Halisi (${widget.workspace.physicalBooks.length})' : 'Physical Books (${widget.workspace.physicalBooks.length})',
              selected: _mode == 'physical',
              onSelected: () => setState(() => _mode = 'physical'),
            ),
          ],
        ),
        const SizedBox(height: Space.md),
        if (_mode == 'physical') ...[
          SectionHead(
            title: sw ? 'Vitabu vya TIE Halisi & Katalogi' : 'Physical TIE Books & Catalog',
            trailing: '${widget.workspace.activeBookLoansCount} borrowed',
          ),
          const SizedBox(height: Space.sm),
          for (final book in widget.workspace.physicalBooks) ...[
            ShuleGlassCard(
              padding: const EdgeInsets.all(Space.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const ShuleGlyph(icon: Icons.menu_book_rounded, size: 40),
                      const SizedBox(width: Space.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(book.title, style: Theme.of(context).textTheme.titleSmall),
                            Text(
                              '${book.formLevel} · ${book.subject} · ${book.code} · ${book.shelf}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            Text(
                              sw ? 'Faini ya kupoteza: ${formatTzs(book.replacementCostTzs)}' : 'Lost replacement fine: ${formatTzs(book.replacementCostTzs)}',
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ],
                        ),
                      ),
                      StatusPill(
                        label: '${book.availableCopies}/${book.totalCopies}',
                        background: tokens.blueWash,
                        foreground: tokens.blueInk,
                      ),
                    ],
                  ),
                  const SizedBox(height: Space.xs),
                  Row(
                    children: [
                      Text(
                        sw ? '${book.borrowedCopies} zimechukuliwa' : '${book.borrowedCopies} checked out',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                      const Spacer(),
                      FilledButton.tonalIcon(
                        onPressed: book.availableCopies <= 0
                            ? null
                            : () => _openBorrowBookSheet(context, book),
                        style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
                        icon: const Icon(Icons.outbound_outlined, size: 16),
                        label: Text(sw ? 'Azima / Toa' : 'Azima / Issue'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: Space.sm),
          ],
          const SizedBox(height: Space.md),
          SectionHead(
            title: sw ? 'Wakopeshaji Hai (Ufuatiliaji wa Utoaji)' : 'Active Book Borrowers (Clearance Tracked)',
            trailing: sw ? '${widget.workspace.bookLoans.length} kumbukumbu' : '${widget.workspace.bookLoans.length} records',
          ),
          const SizedBox(height: Space.sm),
          for (final loan in widget.workspace.bookLoans) ...[
            ShuleGlassCard(
              padding: const EdgeInsets.all(Space.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${loan.learnerName} (${loan.className})',
                                style: Theme.of(context).textTheme.titleSmall),
                            Text(
                              '${loan.bookTitle} · ${loan.copyCode}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            Text(
                              sw ? 'Inapaswa: ${loan.dueDateLabel} · Imetolewa na ${loan.issuedBy}' : 'Due: ${loan.dueDateLabel} · Issued by ${loan.issuedBy}',
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ],
                        ),
                      ),
                      StatusPill(
                        label: _libLabel(loan.status, sw),
                        background: loan.status == 'Returned'
                            ? tokens.success.withValues(alpha: 0.14)
                            : loan.status == 'Lost'
                                ? tokens.danger.withValues(alpha: 0.14)
                                : tokens.warning.withValues(alpha: 0.16),
                        foreground: loan.status == 'Returned'
                            ? tokens.success
                            : loan.status == 'Lost'
                                ? tokens.danger
                                : tokens.warning,
                      ),
                    ],
                  ),
                  if (loan.status == 'Borrowed') ...[
                    const SizedBox(height: Space.xs),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: () => widget.workspace.returnPhysicalBook(loan.id),
                          child: Text(sw ? 'Weka Amerudisha' : 'Mark Returned'),
                        ),
                        TextButton(
                          onPressed: () => widget.workspace.markBookLost(loan.id),
                          child: Text(sw ? 'Amepotea (Faini)' : 'Lost (Fine)'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: Space.sm),
          ],
        ] else ...[
        TextField(
          controller: _searchController,
          onChanged: (v) => setState(() => _query = v.trim()),
          decoration: InputDecoration(
            hintText: sw ? 'Tafuta Physics, CSEE 2025, vidokezo vya Chemistry…' : 'Search Physics, CSEE 2025, Chemistry notes…',
            prefixIcon: Icon(Icons.search_rounded, color: tokens.inkMuted),
            suffixIcon: _query.isNotEmpty
                ? IconButton(
                    tooltip: sw ? 'Futa utafutaji' : 'Clear search',
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _query = '');
                    },
                    icon: const Icon(Icons.close_rounded, size: 18),
                  )
                : null,
          ),
        ),
        const SizedBox(height: Space.sm),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final lvl in _levels) ...[
                ChoicePill(
                  label: _libLabel(lvl, sw),
                  compact: true,
                  selected: _selectedLevel == lvl,
                  onSelected: () => setState(() => _selectedLevel = lvl),
                ),
                const SizedBox(width: Space.xs),
              ],
            ],
          ),
        ),
        const SizedBox(height: Space.xs),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final cat in _categories) ...[
                ChoicePill(
                  label: _libLabel(cat.$2, sw),
                  compact: true,
                  selected: _selectedCategory == cat.$1,
                  onSelected: () => setState(() => _selectedCategory = cat.$1),
                ),
                const SizedBox(width: Space.xs),
              ],
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        SectionHead(
          title: 'Maktaba ya Shule',
          trailing: sw ? '${filtered.length} rasilimali' : '${filtered.length} resources',
        ),
        const SizedBox(height: Space.sm),
        if (filtered.isEmpty)
          ShuleGlassCard(
            child: Column(
              children: [
                Icon(Icons.menu_book_outlined, size: 32, color: tokens.inkMuted),
                const SizedBox(height: Space.xs),
                Text(
                  sw ? 'Hakuna faili za masomo zinazolingana na kichuja chako.' : 'No study files match your current filter.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ),
          )
        else
          for (final item in filtered) ...[
            Builder(
              builder: (context) {
                final isOffline = _offlineIds.contains(item.id);
                final scheme = _linkedMarkingScheme(item);
                return ShuleGlassCard(
                  padding: const EdgeInsets.all(Space.md),
                  onTap: () => _openReaderSheet(context, item),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ShuleGlyph(
                            icon: item.category == 'marking_scheme'
                                ? Icons.fact_check_rounded
                                : item.category == 'notes'
                                    ? Icons.auto_stories_rounded
                                    : Icons.description_rounded,
                            size: 40,
                          ),
                          const SizedBox(width: Space.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.title,
                                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 15),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${item.examLevel} · ${item.subject} · ${item.year} · ${item.formattedSize}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          if (isOffline)
                            StatusPill(
                              label: sw ? 'Nje ya Mtandao' : 'Offline',
                              background: tokens.success.withValues(alpha: 0.14),
                              foreground: tokens.success,
                            ),
                        ],
                      ),
                      if (item.summaryText.isNotEmpty) ...[
                        const SizedBox(height: Space.sm),
                        Text(
                          item.summaryText,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                      const SizedBox(height: Space.sm),
                      Wrap(
                        spacing: Space.xs,
                        runSpacing: Space.xs,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () => _openReaderSheet(context, item),
                            style: OutlinedButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            ),
                            icon: const Icon(Icons.menu_book_rounded, size: 16),
                            label: const Text('Soma'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _saveOffline(item),
                            style: OutlinedButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            ),
                            icon: Icon(
                              isOffline ? Icons.offline_pin_rounded : Icons.download_rounded,
                              size: 16,
                            ),
                            label: Text(isOffline ? (sw ? 'Imehifadhiwa' : 'Saved') : 'Pakua'),
                          ),
                          if (scheme != null)
                            OutlinedButton.icon(
                              onPressed: () => _openReaderSheet(context, scheme),
                              style: OutlinedButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              ),
                              icon: const Icon(Icons.check_circle_outline_rounded, size: 16),
                              label: const Text('Fungua Majibu'),
                            ),
                          FilledButton.tonalIcon(
                            onPressed: () => _askAiAboutPaper(item),
                            style: FilledButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            ),
                            icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                            label: const Text('Uliza AI'),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: Space.sm),
          ],
        ],
      ],
    );
  }
}
