/// Hardened Shule Altra AI Assistant screen backed by the EC2 n8n hub.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import '../app/locale_controller.dart';

import '../data/demo_school_store.dart';
import '../data/learner.dart';
import '../design/card_art.dart';
import '../design/glass.dart';
import '../design/motion.dart';
import '../design/tokens.dart';
import '../design/voice_bar.dart';
import '../design/widgets.dart';
import '../format.dart';
import '../services/n8n_ai_service.dart';
import '../services/voice_dictation.dart';
import 'school_day.dart';

/// English/Swahili display string for the current locale (payloads stay English).
String _sd(BuildContext context, String en, String sw) =>
    ShuleLocaleScope.isSwahiliOf(context) ? sw : en;

class AiAssistantScreen extends StatefulWidget {
  const AiAssistantScreen({
    super.key,
    required this.workspace,
    this.embedded = false,
    this.onOpenSchoolDay,
    this.onOpenFood,
    this.onOpenAnalytics,
    this.onOpenFacilities,
    this.onOpenCampusCare,
    N8nAiService? service,
  }) : _service = service;

  final SchoolWorkspace workspace;
  final bool embedded;
  final ValueChanged<SchoolDayTab>? onOpenSchoolDay;
  final VoidCallback? onOpenFood;
  final VoidCallback? onOpenAnalytics;
  final VoidCallback? onOpenFacilities;
  final VoidCallback? onOpenCampusCare;
  final N8nAiService? _service;

  @override
  State<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

class _AiAssistantScreenState extends State<AiAssistantScreen> {
  late final N8nAiService _service = widget._service ?? N8nAiService();
  // The composer is a VoiceBar, which owns its own field and controller. The
  // screen used to keep a controller and clear it on send; the bar now empties
  // itself after a successful reply, so there is one owner of that text.
  final ScrollController _scrollController = ScrollController();

  final List<_ChatBubbleItem> _items = [];
  bool _sending = false;
  String? _lastError;
  String? _lastFailedPrompt;
  String _studyLevel = 'Form 1–4';

  // The composer's own state. Dictation is real: the platform recogniser feeds
  // words into the field and its loudness moves the wave, so a silent room
  // paints a still bar instead of a decorative one.
  VoiceBarState _barState = VoiceBarState.idle;
  bool _micMuted = false;
  final VoiceDictation _dictation = VoiceDictation();
  String _dictationError = '';

  /// The field's text, owned here so nothing fights the person typing.
  /// Dictation is the only other writer, and it writes here too — one owner, so
  /// a parent rebuild cannot replace what was typed mid-word.
  String _composerText = '';

  /// The recogniser's phrase so far. Kept apart from [_composerText] because it
  /// also drives the word flights, and those must not replay on every keystroke.
  String _dictatedPhrase = '';

  Future<void> _startListening() async {
    ShuleHaptics.selection();
    if (_micMuted) {
      setState(() => _micMuted = false);
      return;
    }
    _dictatedPhrase = '';
    // Say "not on this phone" before any await: a person who taps the mic and
    // sees nothing happen deserves the reason in the same frame as the tap.
    if (!_dictation.isSupported) {
      setState(() => _dictationError = VoiceDictationUnavailable.notOnThisPlatform.message);
      return;
    }
    _dictation
      ..onWords = (text) {
        if (!mounted) return;
        setState(() {
          _dictatedPhrase = text;
          // The recogniser revises its guess, so the field shows the phrase so
          // far rather than appending every partial to what is already there.
          _composerText = text;
        });
      }
      ..onDone = (text) {
        if (!mounted) return;
        final phrase = text.isEmpty ? _dictatedPhrase : text;
        setState(() {
          _dictatedPhrase = phrase;
          if (phrase.isNotEmpty) {
            _composerText = phrase;
            _lastError = null;
          }
        });
      }
      ..onError = (failure) {
        if (!mounted) return;
        setState(() {
          _dictationError = failure.message;
          _barState = VoiceBarState.idle;
        });
      };
    try {
      await _dictation.start();
      if (!mounted) return;
      setState(() => _dictationError = '');
    } on VoiceDictationException catch (failure) {
      if (!mounted) return;
      setState(() {
        _dictationError = failure.message;
        _barState = VoiceBarState.idle;
      });
    }
  }

  void _stopListening() {
    unawaited(_dictation.stop());
    // The words that arrived stay in the field; the bar's own state machine
    // folds the wave back into the composer.
  }

  /// Dictation is asleep, so the mic would do nothing: say why in one line
  /// rather than opening a wave that never moves.
  String get _voiceHint {
    if (_dictationError.isNotEmpty) return _dictationError;
    if (!_dictation.isSupported) return VoiceDictationUnavailable.notOnThisPlatform.message;
    return _sd(context, 'Listening — speak, and your words land in the field. Tap the circle to stop.', 'Inasikiliza — sema, neno lako litakuwa kwenye sehemu. Gusa duara la kusimamisha.');
  }

  static const _studyLevels = <String>['Form 1–4', 'Form 5–6', 'General'];
  static const _teacherSpecialties = <String>[
    'School Administration',
    'Kiswahili',
    'Mathematics',
    'Physics',
    'Chemistry',
    'Biology',
    'English',
    'Geography',
    'History',
    'Civics',
    'Commerce',
  ];

  String _headlineFor(BuildContext context, String role, String specialty) {
    final lowerSpec = specialty.toLowerCase();
    if (role == 'TEACHER' || (role == 'ADMIN' && lowerSpec != 'school administration' && lowerSpec != 'administration')) {
      if (lowerSpec.contains('kiswahili')) {
        return _sd(context, 'Msaidizi wa Mwalimu wa Kiswahili', 'Msaidizi wa Mwalimu wa Kiswahili');
      }
      if (lowerSpec.contains('math')) {
        return _sd(context, 'Mathematics & NECTA Problem Coach', 'Mwalimu wa Hisabati na Maswali ya NECTA');
      }
      if (lowerSpec.isNotEmpty) {
        return _sd(context, '$specialty Teacher Assistant', 'Msaidizi wa Mwalimu wa $specialty');
      }
    }
    return switch (role) {
      'BURSAR' || 'ACCOUNTANT' => _sd(context, 'Bursar & Tuition Reconciliation AI', 'Mhasimu wa Ada na Fedha AI'),
      'HOSTEL' => _sd(context, 'Hostel Warden & Boarding Care AI', 'Mlezi wa Bweni na Ulezi AI'),
      'TRANSPORT' => _sd(context, 'Campus Transport & Safety AI', 'Usafiri wa Shule na Usalama AI'),
      'CANTEEN' => _sd(context, 'Food, Rations & Kitchen Operations AI', 'Chakula, Ration na Jiko AI'),
      _ => _sd(context, 'Head Master & School Operations AI', 'Mkuu wa Shule na Shughuli AI'),
    };
  }

  List<String> _starterPrompts(String role, String specialty, LibraryItem? paper) {
    if (paper != null) {
      return <String>[
        _sd(context, 'Explain the key NECTA concepts tested in ${paper.title} in clear steps.', 'Eleza dhana muhimu za NECTA zilizojaribiwa katika ${paper.title} kwa hatua rahisi.'),
        _sd(context, 'Summarize how students can score an A in ${paper.subject} (${paper.examLevel}).', 'Kwa ufupi jinsi mwanafunzi anaweza kupata A katika ${paper.subject} (${paper.examLevel}).'),
        _sd(context, 'Create 3 practice questions with solutions based on ${paper.title}.', 'Tengeneza maswali 3 ya mazoezi yenye majibu kutoka ${paper.title}.'),
      ];
    }
    final lowerSpec = specialty.toLowerCase();
    if (lowerSpec.contains('kiswahili')) {
      return const [
        'Andaa mpango wa somo (Lesson Plan) wa Fasihi Simulizi Kidato cha 3 (dakika 40).',
        'Tengeneza maswali 5 ya NECTA Kiswahili Karatasi ya 2 na mwongozo wa kusahihisha.',
        'Pendekeza mbinu bora za kuwasaidia wanafunzi kufaulu Ufahamu na Insha CSEE.',
      ];
    }
    if (lowerSpec.contains('math')) {
      return const [
        _sd(context, 'Create a 40-minute Form 4 lesson plan with worked examples on Quadratic Equations.', 'Tengeneza mpango wa somo la dakika 40 la Darasa 4 lenye mifano ya kufanya kazi na Maswali ya Quadratic.'),
        _sd(context, 'Generate 5 CSEE Basic Mathematics Section B drills with method & accuracy marks.', 'Tengeneza mazoezi 5 ya Sehemu B ya Hisabati CSEE yenye alama za njia na usahihi.'),
        _sd(context, 'Suggest a 2-week remedial plan for students scoring below 45% in Mathematics.', 'Pendekeza mpango wa wiki 2 wa kurekebisha wanafunzi walio chini ya 45% katika Hisabati.'),
      ];
    }
    if (lowerSpec.contains('physics') ||
        lowerSpec.contains('chemistry') ||
        lowerSpec.contains('biology')) {
      return [
        'Prepare a Form 4 NECTA $specialty Paper 2 practical checklist & apparatus list.',
        'Create 5 CSEE $specialty exam questions with full marking scheme allocations.',
        'Explain the most commonly failed $specialty concepts in O-Level mock exams.',
      ];
    }
    if (lowerSpec.contains('english') ||
        lowerSpec.contains('history') ||
        lowerSpec.contains('geography') ||
        lowerSpec.contains('civics') ||
        lowerSpec.contains('commerce')) {
      return [
        'Build a 40-minute interactive O-Level $specialty lesson starter for Form 3.',
        'Create 4 NECTA-style essay / structured questions in $specialty with key points.',
        'Draft a concise revision handout for Form 4 $specialty candidates.',
      ];
    }
    return switch (role) {
      'BURSAR' || 'ACCOUNTANT' => const [
          _sd(context, 'Draft a polite fee balance reminder for Form 4 parents in Kiswahili.', 'Andika kumbusho cha salio la ada kwa wazazi wa Darasa 4 kwa Kiswahili.'),
          _sd(context, 'Summarize daily mobile money & bank slip reconciliation checklist for bursar.', 'Kwa ufupi orodha ya kila siku ya kulinganisha simu na risiti za benki kwa mhunzi.'),
          _sd(context, 'Suggest a clear installment payment plan structure for partial fee payers.', 'Pendekeza mpango wazi wa kulipa kwa awamu kwa wanaolipa sehemu.'),
        ],
      'HOSTEL' => const [
          _sd(context, 'Prepare an evening hostel roll-call, dorm hygiene inspection & lights-out checklist.', 'Andaa orodha ya kupiga ndani jioni, ukaguzi wa usafi wa bweni na kulala.'),
          _sd(context, 'Draft a Kiswahili & English notice for boarders on dorm cleanliness and Gate Pass rules.', 'Andika taarifa ya Kiswahili na Kiingereza kwa wa bweni kuhusu usafi na sheria za Gate Pass.'),
          _sd(context, 'List safe Sick Bay escalation steps for a boarding student with high fever at night.', 'Orodha hatua salama za Zahanati kwa mwanafunzi wa bweni mwenye joto kali usiku.'),
        ],
      'TRANSPORT' => const [
          _sd(context, 'Write a safety briefing for morning school bus drivers in Kiswahili.', 'Andika maelezo ya usalama kwa madereva wa basi la asubuhi kwa Kiswahili.'),
          _sd(context, 'Draft a parent SMS update for a 15-minute bus delay due to Dar es Salaam rain.', 'Andika ujumbe wa SMS kwa wazazi kuhusu ucheleweshaji wa dakika 15 wa basi kwa mvua ya Dar es Salaam.'),
          _sd(context, 'List daily pre-trip vehicle checks before departure.', 'Orodha ya ukaguzi wa kila siku wa gari kabla ya kuondoka.'),
        ],
      'CANTEEN' => const [
          _sd(context, 'Calculate weekly Mchele, Maharage, Sembe & Cooking Oil rations for 150 diners.', 'Hesabu rations za wiki za Mchele, Maharage, Sembe na Mafuta kwa walaji 150.'),
          _sd(context, 'Draft a Kiswahili supplier LPO message for Taifa Gas LPG cylinders and rice delivery.', 'Andika ujumbe wa Kiswahili wa LPO kwa msambazaji wa silinga za Taifa Gas na mchele.'),
          _sd(context, 'Suggest a balanced, cost-effective 7-day Tanzanian school dining hall menu.', 'Pendekeza menyu ya siku 7 iliyo sawa na nafuu ya chakula cha shule ya Tanzania.'),
        ],
      _ => const [
          _sd(context, 'Summarize 3 practical ways to boost Form 4 NECTA Division I passes.', 'Kwa ufupi njia 3 za kuongeza waliofaulu Daraja I ya NECTA Darasa 4.'),
          _sd(context, 'Draft a concise English & Kiswahili notice for Friday parent meeting.', 'Andika taarifa fupi ya Kiingereza na Kiswahili kwa mkutano wa wazazi wa Ijumaa.'),
          'Give an executive briefing on today\'s attendance, truancy, fees, and kitchen stock.',
        ],
    };
  }

  @override
  void dispose() {
    // A recogniser left running holds the microphone and the notification,
    // so leaving the screen stops it here rather than at the OS's discretion.
    unawaited(_dictation.stop());
    _scrollController.dispose();
    super.dispose();
  }

  static String? _extractWeekday(String lower) {
    if (lower.contains('monday') || lower.contains('jumatatu')) return 'Monday';
    if (lower.contains('tuesday') || lower.contains('jumanne')) return 'Tuesday';
    if (lower.contains('wednesday') || lower.contains('jumatano')) return 'Wednesday';
    if (lower.contains('thursday') || lower.contains('alhamisi')) return 'Thursday';
    if (lower.contains('friday') || lower.contains('ijumaa')) return 'Friday';
    return null;
  }

  static String _extractFormClass(String lower, {String fallback = 'Form 4'}) {
    if (lower.contains('form 4') || lower.contains('f4')) return 'Form 4';
    if (lower.contains('form 3') || lower.contains('f3')) return 'Form 3';
    if (lower.contains('form 2') || lower.contains('f2')) return 'Form 2';
    if (lower.contains('form 1') || lower.contains('f1')) return 'Form 1';
    return fallback;
  }

  static String _todaySchoolDay() {
    return switch (DateTime.now().weekday) {
      DateTime.tuesday => 'Tuesday',
      DateTime.wednesday => 'Wednesday',
      DateTime.thursday => 'Thursday',
      DateTime.friday => 'Friday',
      _ => 'Monday',
    };
  }

  /// Executes safe, RBAC-scoped live school commands directly inside the app
  /// (replacing the legacy offline Shule Guide screen). Returns a reply bubble
  /// when a direct command matched, or null to forward to EC2 n8n with live
  /// school snapshot context.
  _ChatBubbleItem? _tryExecuteCommand(String raw) {
    final lower = raw.toLowerCase();
    final w = widget.workspace;
    final access = w.access;

    // 1. Mark attendance command ("mark form 4 present", "weka form 3 present")
    if ((lower.contains('mark') || lower.contains('weka')) && lower.contains('present')) {
      final cls = _extractFormClass(lower, fallback: 'All');
      w.markClassPresent(cls);
      return _ChatBubbleItem.assistant(
        _sd(context, 'Done. Marked all $cls learners Present for today. School presence is now ${w.attendanceRate.toStringAsFixed(1)}% (${w.presentCount} present, ${w.absentCount} absent).', 'Imekamilika. Wanafunzi wote wa $cls wamewekwa Waliopo leo. Uwepo wa sasa ni ${w.attendanceRate.toStringAsFixed(1)}% (${w.presentCount} waliopo, ${w.absentCount} hawapo).'),
        meta: _sd(context, 'Live School Command · Executed', 'Amri ya Shule · Imetekelezwa'),
        actionLabel: _sd(context, 'Open Roll Call', 'Fungua Hudhuria'),
        onAction: () => widget.onOpenSchoolDay?.call(SchoolDayTab.attendance),
      );
    }

    // 2. Truancy ("Mkwepa Vipindi") & Absent learners check
    if (lower.contains('truant') ||
        lower.contains('mkwepa') ||
        lower.contains('wakwepa') ||
        lower.contains('skipped')) {
      final truants = w.truantLearners;
      final names = truants.isEmpty
          ? 'None detected today — all morning attendees stayed through Afternoon & Prep!'
          : truants.take(8).map((l) => '${l.name} (${l.className} ${l.stream})').join(', ');
      return _ChatBubbleItem.assistant(
        _sd(context, 'Smart Truancy Watch (Mkwepa Vipindi · ${truants.length} flagged):\nPresent in Morning 07:30 but Absent in Afternoon/Evening Prep:\n$names', 'Ufuatiliaji wa Mkwepa Vipindi (${truants.length} wamewekwa alama):\nWapo Asubuhi 07:30 lakini hawapo Mchana/Jioni:\n$names'),
        meta: _sd(context, 'Live Multi-Session Attendance', 'Hudhuria Nyingi Moja kwa Moja'),
        actionLabel: _sd(context, 'Open Roll Call', 'Fungua Hudhuria'),
        onAction: () => widget.onOpenSchoolDay?.call(SchoolDayTab.attendance),
      );
    }

    if (lower.contains('absent') || lower.contains('watoro') || lower.contains('hawajafika')) {
      final absent = w.learners.where((l) => w.attendanceFor(l.id) == 'Absent').toList();
      final names = absent.isEmpty
          ? 'None — 100% present!'
          : absent.take(8).map((l) => '${l.name} (${l.className} ${l.stream})').join(', ');
      return _ChatBubbleItem.assistant(
        'Attendance today at ${w.identity.shortName}: ${w.attendanceRate.toStringAsFixed(1)}% (${w.presentCount} present, ${w.lateCount} late, ${absent.length} absent · ${w.truantCount} afternoon truants).\nAbsent: $names',
        meta: _sd(context, 'Live Register Snapshot', 'Picha ya Sajili Moja kwa Moja'),
        actionLabel: _sd(context, 'Open Roll Call', 'Fungua Hudhuria'),
        onAction: () => widget.onOpenSchoolDay?.call(SchoolDayTab.attendance),
      );
    }

    // 3. Add a Timetable lesson directly ("add physics on monday at 14:20", "ongeza biology jumatatu 15:00")
    final requestedDay = _extractWeekday(lower);
    if ((lower.contains('add') || lower.contains('ongeza') || lower.contains('schedule')) &&
        requestedDay != null &&
        (lower.contains('timetable') ||
            lower.contains('ratiba') ||
            lower.contains('lesson') ||
            lower.contains('period') ||
            lower.contains('at ') ||
            RegExp(r'\b\d{1,2}:\d{2}\b').hasMatch(lower))) {
      if (!access.canViewAcademics) {
        return _ChatBubbleItem.assistant(
          _sd(context, 'Timetable edits are restricted to Academic and Admin staff.', 'Kuhariri ratiba kunazuiwa kwa wafanyakazi wa Masomo na Utawala.'),
          meta: _sd(context, 'RBAC Guard', 'Mlinzi wa Ruhusa'),
        );
      }
      final timeMatch = RegExp(r'\b(\d{1,2}:\d{2})\b').firstMatch(raw);
      final slotTime = timeMatch?.group(1) ?? '15:00';
      var subject = 'Remedial Lesson';
      for (final known in NectaGrading.subjects) {
        if (lower.contains(known.toLowerCase())) {
          subject = known;
          break;
        }
      }
      if (subject == 'Remedial Lesson') {
        final subjMatch = RegExp(
          r'(?:add|ongeza|schedule)\s+([a-zA-Z0-9\s\-]+?)(?:\s+(?:on|ya|at|kwa)\b|$)',
          caseSensitive: false,
        ).firstMatch(raw);
        final extracted = subjMatch?.group(1)?.trim() ?? '';
        if (extracted.isNotEmpty) {
          subject = extracted[0].toUpperCase() + extracted.substring(1);
        }
      }
      w.addTimetableLesson(
        requestedDay,
        (time: slotTime, subject: subject, teacher: w.activeStaff.fullName),
      );
      return _ChatBubbleItem.assistant(
        _sd(context, 'Added "$subject" to $requestedDay timetable at $slotTime (${w.activeStaff.fullName}). $requestedDay now has ${w.lessonsForDay(requestedDay).length} periods.', 'Imeongezwa "$subject" kwenye ratiba ya $requestedDay saa $slotTime (${w.activeStaff.fullName}). $requestedDay sasa ina vipindi ${w.lessonsForDay(requestedDay).length}.'),
        meta: _sd(context, 'Live Timetable Command · Executed', 'Amri ya Ratiba · Imetekelezwa'),
        actionLabel: _sd(context, 'Open Timetable', 'Fungua Ratiba'),
        onAction: () => widget.onOpenSchoolDay?.call(SchoolDayTab.timetable),
      );
    }

    // 4. Show Timetable for a weekday ("monday timetable", "ratiba ya jumanne", "today's timetable")
    if ((lower.contains('timetable') || lower.contains('ratiba')) &&
        !lower.contains('chakula') &&
        !lower.contains('menu') &&
        (requestedDay != null ||
            lower.contains('show') ||
            lower.contains('today') ||
            lower.contains('leo') ||
            lower.contains('open') ||
            lower.contains('fungua') ||
            lower.contains('my '))) {
      final day = requestedDay ?? _todaySchoolDay();
      final lessons = w.lessonsForDay(day);
      final lines = lessons.isEmpty
          ? _sd(context, 'No lessons scheduled yet for $day.', 'Bado hakuna vipindi vilivyopangwa kwa $day.')
          : lessons.map((l) => '• ${l.time} — ${l.subject} (${l.teacher})').join('\n');
      return _ChatBubbleItem.assistant(
        _sd(context, '$day Timetable (${lessons.length} periods):\n$lines\nTip: Say "Add Physics on Monday at 15:00" to insert a period.', 'Ratiba ya $day (vipindi ${lessons.length}):\n$lines\nKidokezo: Sema "Ongeza Physics Jumatatu saa 15:00" kuongeza kipindi.'),
        meta: _sd(context, 'Live Timetable Snapshot', 'Picha ya Ratiba Moja kwa Moja'),
        actionLabel: _sd(context, 'Open Timetable', 'Fungua Ratiba'),
        onAction: () => widget.onOpenSchoolDay?.call(SchoolDayTab.timetable),
      );
    }

    // 5. Academics: Top students ranking ("top students form 4", "wanafunzi bora form 3")
    if ((lower.contains('top') ||
            lower.contains('best') ||
            lower.contains('bora') ||
            lower.contains('ranking')) &&
        (lower.contains('student') ||
            lower.contains('learner') ||
            lower.contains('wanafunzi') ||
            lower.contains('form') ||
            lower.contains('performer'))) {
      if (!access.canViewAcademics) {
        return _ChatBubbleItem.assistant(
          _sd(context, 'Student academic rankings are restricted to Academic and Admin staff.', 'Uorodhaji wa kitaaluma unazuiwa kwa wafanyakazi wa Masomo na Utawala.'),
          meta: _sd(context, 'RBAC Guard', 'Mlinzi wa Ruhusa'),
        );
      }
      final cls = _extractFormClass(lower);
      final ranked = w.learners.where((l) => l.className == cls).toList()
        ..sort((a, b) {
          final ra = w.resultFor(a.id);
          final rb = w.resultFor(b.id);
          final ptsCmp = ra.points.compareTo(rb.points);
          if (ptsCmp != 0) return ptsCmp;
          return rb.average.compareTo(ra.average);
        });
      final topLines = <String>[];
      for (var i = 0; i < ranked.take(5).length; i++) {
        final l = ranked[i];
        final r = w.resultFor(l.id);
        topLines.add(
          '${i + 1}. ${l.name} — ${r.division} (${r.points} pts · ${r.average.toStringAsFixed(1)}%)',
        );
      }
      return _ChatBubbleItem.assistant(
        _sd(context, 'Top 5 $cls Scholars (${w.activeTerm} ${w.activeExamType}):\n${topLines.join('\n')}', 'Wataalamu 5 bora wa $cls (${w.activeTerm} ${w.activeExamType}):\n${topLines.join('\n')}'),
        meta: _sd(context, 'Live Matokeo Ranking', 'Uorodhaji wa Matokeo Moja kwa Moja'),
        actionLabel: _sd(context, 'Open Academics', 'Fungua Masomo'),
        onAction: () => widget.onOpenSchoolDay?.call(SchoolDayTab.academics),
      );
    }

    // 6. Academics: Weakest / remedial subjects ("weakest subjects form 4", "masomo magumu")
    if ((lower.contains('weak') ||
            lower.contains('lowest') ||
            lower.contains('remedial') ||
            lower.contains('magumu') ||
            lower.contains('subject performance')) &&
        (lower.contains('subject') || lower.contains('masomo') || lower.contains('form'))) {
      if (!access.canViewAcademics) {
        return _ChatBubbleItem.assistant(
          _sd(context, 'Subject performance breakdowns are restricted to Academic and Admin staff.', 'Maelezo ya utendaji wa masomo unazuiwa kwa wafanyakazi wa Masomo na Utawala.'),
          meta: _sd(context, 'RBAC Guard', 'Mlinzi wa Ruhusa'),
        );
      }
      final cls = _extractFormClass(lower);
      final perf = w.subjectPerformanceFor(cls);
      if (perf.isEmpty) {
        return _ChatBubbleItem.assistant(
          _sd(context, 'No graded subject marks recorded yet for $cls in ${w.activeTerm} ${w.activeExamType}.', 'Bado hakuna alama za masomo zilizorekodiwa kwa $cls katika ${w.activeTerm} ${w.activeExamType}.'),
          meta: _sd(context, 'Live Matokeo Snapshot', 'Picha ya Matokeo Moja kwa Moja'),
          actionLabel: _sd(context, 'Open Academics', 'Fungua Masomo'),
          onAction: () => widget.onOpenSchoolDay?.call(SchoolDayTab.academics),
        );
      }
      final weakest = perf.reversed.take(3).map(
            (s) => '• ${s.subject}: ${s.average.toStringAsFixed(1)}% (Grade ${s.grade} · ${s.passRate.toStringAsFixed(0)}% pass)',
          );
      final strongest = perf.take(2).map(
            (s) => '• ${s.subject}: ${s.average.toStringAsFixed(1)}% (Grade ${s.grade})',
          );
      return _ChatBubbleItem.assistant(
        _sd(context, '$cls Subject Diagnostics (${w.activeTerm} ${w.activeExamType}):\nNeeds remedial focus:\n${weakest.join('\n')}\nStrongest subjects:\n${strongest.join('\n')}', 'Uchunguzi wa masomo wa $cls (${w.activeTerm} ${w.activeExamType}):\nVinahitaji kurekebishwa:\n${weakest.join('\n')}\nMasomo imara:\n${strongest.join('\n')}'),
        meta: _sd(context, 'Live Subject Analytics', 'Uchambuzi wa Masomo Moja kwa Moja'),
        actionLabel: _sd(context, 'Open Academics', 'Fungua Masomo'),
        onAction: () => widget.onOpenSchoolDay?.call(SchoolDayTab.academics),
      );
    }

    // 7. Auto 4-Department Student Clearance lookup ("check clearance for ALT-2026-001", "clearance ya ...")
    if (lower.contains('clearance') || lower.contains('kibali cha kumaliza')) {
      if (!access.canViewAcademics && !access.canViewFinance) {
        return _ChatBubbleItem.assistant(
          _sd(context, 'Student clearance records are restricted to Academic, Bursar, and Admin desks.', 'Kumbukumbu za usafi/ua za wanafunzi zinazuiwa kwa Masomo, Fedha na Utawala.'),
          meta: _sd(context, 'RBAC Guard', 'Mlinzi wa Ruhusa'),
        );
      }
      Learner? matched;
      final idMatch = RegExp(r'alt-\d{4}-\d{3}', caseSensitive: false).firstMatch(raw);
      if (idMatch != null) {
        final code = idMatch.group(0)!.toUpperCase();
        for (final l in w.learners) {
          if (l.id.toUpperCase() == code) {
            matched = l;
            break;
          }
        }
      }
      if (matched == null) {
        final tokens = lower
            .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
            .split(RegExp(r'\s+'))
            .where((t) =>
                t.length >= 3 &&
                !const {
                  'check',
                  'clearance',
                  'for',
                  'status',
                  'student',
                  'learner',
                  'show',
                  'kibali',
                  'cha',
                  'kumaliza',
                  'kwa',
                }.contains(t))
            .toList();
        if (tokens.isNotEmpty) {
          for (final l in w.learners) {
            final lname = l.name.toLowerCase();
            if (tokens.every(lname.contains)) {
              matched = l;
              break;
            }
          }
        }
      }
      if (matched != null) {
        final c = w.clearanceFor(matched);
        final feeLine = access.canViewFinance
            ? (c.feesCleared ? 'Cleared (TZS 0)' : 'Pending (${formatTzs(c.feeBalance)})')
            : (c.feesCleared ? 'Cleared' : 'Pending Bursar sign-off');
        final libLine = c.libraryCleared
            ? 'Cleared (0 books held)'
            : 'Blocked (${c.unreturnedBookCount} unreturned book(s)${c.bookFineTzs > 0 ? ' · Fine ${formatTzs(c.bookFineTzs)}' : ''})';
        return _ChatBubbleItem.assistant(
          '4-Department Clearance · ${matched.name} (${matched.id}, ${matched.className}):\nOverall: ${c.allCleared ? 'CLEARED FOR CERTIFICATE' : 'PENDING (${c.clearedCount}/4 cleared)'}\n• Bursar: $feeLine\n• Library: $libLine\n• Gate Pass: ${c.gateCleared ? 'Cleared' : 'Checked Out'}\n• Conduct: ${c.conductCleared ? 'Good (${c.conductPoints}/100)' : 'Review (${c.conductPoints}/100)'}',
          meta: _sd(context, 'Live Clearance Engine', 'Injini ya Usafi/UA Moja kwa Moja'),
        );
      }
      final withBooks = w.bookLoans.where((b) => b.status != 'Returned').length;
      return _ChatBubbleItem.assistant(
        'Clearance overview across ${w.learners.length} learners:\n• Unreturned TIE books blocking clearance: $withBooks\n• Learners checked out on Gate Pass: ${w.activeGateOutCount}\nTip: Ask "Check clearance for ALT-2026-001" or a student name for an instant 4-department check.',
        meta: _sd(context, 'Live Clearance Engine', 'Injini ya Usafi/UA Moja kwa Moja'),
      );
    }

    // 8. Physical Library Books: Who owes / borrowed books ("who owes books", "vitabu vilivyoazimwa")
    if ((lower.contains('book') || lower.contains('vitabu') || lower.contains('kitabu')) &&
        (lower.contains('owe') ||
            lower.contains('borrow') ||
            lower.contains('azim') ||
            lower.contains('unreturned') ||
            lower.contains('overdue') ||
            lower.contains('physical') ||
            lower.contains('lost') ||
            lower.contains('nani') ||
            lower.contains('list'))) {
      final activeLoans = w.bookLoans.where((l) => l.status != 'Returned').toList();
      final totalCopies = w.physicalBooks.fold<int>(0, (sum, b) => sum + b.totalCopies);
      final availCopies = w.physicalBooks.fold<int>(0, (sum, b) => sum + b.availableCopies);
      final lines = activeLoans.isEmpty
          ? 'All physical library textbooks are safely returned.'
          : activeLoans.take(6).map((l) {
              final extra = l.status == 'Lost'
                  ? 'LOST · Fine ${formatTzs(l.fineTzs)}'
                  : 'Due ${l.dueDateLabel}';
              return '• ${l.learnerName} (${l.className}) — ${l.bookTitle} [${l.copyCode}] ($extra)';
            }).join('\n');
      return _ChatBubbleItem.assistant(
        'Physical TIE Library (${w.physicalBooks.length} titles · $availCopies/$totalCopies copies on shelf · ${activeLoans.length} active loans):\n$lines',
        meta: _sd(context, 'Live Physical Library Register', 'Sajili ya Maktaba Halisi Moja kwa Moja'),
        actionLabel: _sd(context, 'Open Maktaba', 'Fungua Maktaba'),
        onAction: () => widget.onOpenSchoolDay?.call(SchoolDayTab.library),
      );
    }

    // 9. Search Maktaba (Digital + Physical TIE Textbooks)
    if ((lower.contains('search') || lower.contains('find') || lower.contains('tafuta')) &&
        (lower.contains('library') ||
            lower.contains('maktaba') ||
            lower.contains('paper') ||
            lower.contains('book') ||
            lower.contains('kitabu'))) {
      final cleanWords = lower
          .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
          .split(RegExp(r'\s+'))
          .where((t) =>
              t.length >= 2 &&
              !const {
                'search',
                'find',
                'tafuta',
                'library',
                'maktaba',
                'paper',
                'papers',
                'book',
                'books',
                'kitabu',
                'vitabu',
                'for',
                'in',
                'ya',
                'za',
              }.contains(t))
          .toList();
      final q = cleanWords.join(' ').trim();
      final digitalMatches = w.libraryItems
          .where((i) =>
              q.isEmpty ||
              i.title.toLowerCase().contains(q) ||
              i.subject.toLowerCase().contains(q) ||
              i.examLevel.toLowerCase().contains(q))
          .take(4)
          .toList();
      final physicalMatches = w.physicalBooks
          .where((b) =>
              q.isEmpty ||
              b.title.toLowerCase().contains(q) ||
              b.subject.toLowerCase().contains(q) ||
              b.formLevel.toLowerCase().contains(q))
          .take(4)
          .toList();
      final buf = StringBuffer('Maktaba Search${q.isNotEmpty ? ' for "$q"' : ''}:\n');
      buf.writeln(
        'Digital Vault (${digitalMatches.length}): ${digitalMatches.isEmpty ? 'None' : digitalMatches.map((i) => '${i.title} (${i.examLevel})').join('; ')}',
      );
      buf.write(
        'Physical TIE Shelves (${physicalMatches.length}): ${physicalMatches.isEmpty ? 'None' : physicalMatches.map((b) => '${b.title} [${b.shelf} · ${b.availableCopies}/${b.totalCopies} avail]').join('; ')}',
      );
      return _ChatBubbleItem.assistant(
        buf.toString(),
        meta: _sd(context, 'Live Maktaba Search', 'Utafutaji wa Maktaba Moja kwa Moja'),
        actionLabel: _sd(context, 'Open Maktaba', 'Fungua Maktaba'),
        onAction: () => widget.onOpenSchoolDay?.call(SchoolDayTab.library),
      );
    }

    // 10. Food, Kitchen, Weekly Menu, Rations, Gas, Mkaa & Suppliers live status
    if (lower.contains('food') ||
        lower.contains('kitchen') ||
        lower.contains('chakula') ||
        lower.contains('msosi') ||
        lower.contains('menu') ||
        lower.contains('ration') ||
        lower.contains('mchele') ||
        lower.contains('gas') ||
        lower.contains('mkaa') ||
        lower.contains('supplier')) {
      if (!access.canViewCanteen && !access.canViewFinance) {
        return _ChatBubbleItem.assistant(
          'Food & Kitchen store logs are restricted to Food & Kitchen, Bursar, and Admin desks.',
          meta: _sd(context, 'RBAC Guard', 'Mlinzi wa Ruhusa'),
        );
      }
      final lowList = w.foodStock
          .where((s) => s.isLowStock || w.daysRemainingFor(s) <= 5)
          .map((s) => '${s.name}: ${s.quantity.toStringAsFixed(0)} ${s.unit} (~${w.daysRemainingFor(s)}d left)')
          .join(', ');
      final todayName = _todaySchoolDay();
      final todayMenu = w.weeklyMenu.where((m) => m.day == todayName).firstOrNull ??
          (w.weeklyMenu.isNotEmpty ? w.weeklyMenu.first : null);
      final menuLine = todayMenu == null
          ? ''
          : '\n${todayMenu.day} Menu: Breakfast (${todayMenu.breakfast}) · Lunch (${todayMenu.lunch}) · Dinner (${todayMenu.dinner}).';
      return _ChatBubbleItem.assistant(
                  _sd(context, 'Food & Kitchen Store (${w.foodStock.length} staples tracked):\nReorder / low-runway alerts: ${lowList.isEmpty ? 'All staples have >5 days runway' : lowList}.\nSupplier deliveries total: ${formatTzs(w.totalFoodSpendTzs)} (Pending invoices: ${formatTzs(w.pendingFoodInvoicesTzs)}).$menuLine', 'Duka la Chakula na Jiko (bidhaa ${w.foodStock.length} zinafuatiliwa):\nTahadhari za kuagiza upya: ${lowList.isEmpty ? 'Zote zina zaidi ya siku 5' : lowList}.\nJumla ya mizigo ya wasambazaji: ${formatTzs(w.totalFoodSpendTzs)} (Ankara zinasubiri: ${formatTzs(w.pendingFoodInvoicesTzs)}).$menuLine'),
        meta: _sd(context, 'Live Kitchen & Rations Snapshot', 'Picha ya Jiko na Rations Moja kwa Moja'),
        actionLabel: _sd(context, 'Open Food & Kitchen', 'Fungua Chakula na Jiko'),
        onAction: widget.onOpenFood,
      );
    }

    // 11. Facilities, Labs & Maintenance Faults ("open maintenance faults", "hitilafu", "labs")
    if (lower.contains('maintenance') ||
        lower.contains('fault') ||
        lower.contains('hitilafu') ||
        lower.contains('fundi') ||
        lower.contains('facilit') ||
        (lower.contains('lab') &&
            (lower.contains('status') ||
                lower.contains('open') ||
                lower.contains('show') ||
                lower.contains('booking')))) {
      if (!access.canViewInventory) {
        return _ChatBubbleItem.assistant(
          _sd(context, 'Facilities and maintenance tickets are restricted to Operations and Admin desks.', 'Tiketi za maboma na matengenezo zinazuiwa kwa Shughuli na Utawala.'),
          meta: _sd(context, 'RBAC Guard', 'Mlinzi wa Ruhusa'),
        );
      }
      final openTickets = w.maintenanceTickets.where((t) => t.status != 'Fixed').toList();
      final readySpaces = w.facilities.where((f) => f.status == 'Ready').length;
      final ticketLines = openTickets.isEmpty
          ? _sd(context, 'No open maintenance faults — all rooms & labs are ready!', 'Hakuna hitilafu zilizo wazi — vyote viko tayari!')
          : openTickets
              .take(5)
              .map((t) =>
                  '• [${t.priority}] ${t.facilityName}: ${t.issue} (${t.status} · ${t.assignedFundi})')
              .join('\n');
      return _ChatBubbleItem.assistant(
        'Facilities & Labs ($readySpaces/${w.facilities.length} spaces ready · ${openTickets.length} open faults):\n$ticketLines',
        meta: _sd(context, 'Live Facilities Snapshot', 'Picha ya Maboma Moja kwa Moja'),
        actionLabel: _sd(context, 'Open Facilities', 'Fungua Maboma'),
        onAction: widget.onOpenFacilities,
      );
    }

    // 12. Sick Bay (Zahanati) & Gate Pass / Exeat ("sick bay", "gate pass", "zahanati")
    if (lower.contains('sick') ||
        lower.contains('zahanati') ||
        lower.contains('gate pass') ||
        lower.contains('exeat') ||
        lower.contains('ruhusa getini') ||
        lower.contains('clinic')) {
      if (!access.canViewHostels && !access.canViewAcademics) {
        return _ChatBubbleItem.assistant(
          _sd(context, 'Sick Bay and Gate Pass logs are restricted to Warden, Academic, and Admin desks.', 'Kumbukumbu za Zahanati na Gate Pass zinazuiwa kwa Mlezi, Masomo na Utawala.'),
          meta: _sd(context, 'RBAC Guard', 'Mlinzi wa Ruhusa'),
        );
      }
      final activeSick = w.sickBayVisits
          .where((v) => v.disposition == 'Resting' || v.disposition == 'Referred')
          .toList();
      final activeGate = w.gatePasses
          .where((g) => g.status == 'Checked Out' || g.status == 'Approved')
          .toList();
      final sickText = activeSick.isEmpty
          ? _sd(context, 'None resting', 'Hakuna anayepumzika')
          : activeSick.take(4).map((v) => '${v.learnerName} (${v.symptoms} · ${v.disposition})').join('; ');
      final gateText = activeGate.isEmpty
          ? _sd(context, 'None active', 'Hakuna hai')
          : activeGate.take(4).map((g) => '${g.learnerName} (${g.reason} · ${g.status})').join('; ');
      return _ChatBubbleItem.assistant(
        _sd(context, 'Campus Care Live Desk:\n• Sick Bay (${activeSick.length}): $sickText\n• Gate Pass / Exeat (${activeGate.length}): $gateText', 'Kituo cha Kampasi:\n• Zahanati (${activeSick.length}): $sickText\n• Gate Pass / Exeat (${activeGate.length}): $gateText'),
        meta: _sd(context, 'Live Sick Bay & Gate Snapshot', 'Picha ya Zahanati na Geti Moja kwa Moja'),
        actionLabel: _sd(context, 'Open Sick Bay & Gate', 'Fungua Zahanati na Geti'),
        onAction: widget.onOpenCampusCare,
      );
    }

    // 13. Open / inspect NECTA GPA & Matokeo
    if ((lower.contains('open') || lower.contains('fungua') || lower.contains('show')) &&
        (lower.contains('matokeo') || lower.contains('academic') || lower.contains('gpa') || lower.contains('necta'))) {
      if (!access.canViewAcademics) {
        return _ChatBubbleItem.assistant(
          _sd(context, 'NECTA results are restricted to Academic and Admin staff.', 'Matokeo ya NECTA yanazuiwa kwa wafanyakazi wa Masomo na Utawala.'),
          meta: _sd(context, 'RBAC Guard', 'Mlinzi wa Ruhusa'),
        );
      }
      final cls = _extractFormClass(lower);
      final gpa = w.classGpaFor(cls);
      final divs = w.divisionCountsFor(cls);
      return _ChatBubbleItem.assistant(
        _sd(context, '${w.activeTerm} ${w.activeExamType} (${w.activeExamSession.status}):\n$cls NECTA GPA is ${gpa.toStringAsFixed(4)} — Div I: ${divs['I']}, Div II: ${divs['II']}, Div III: ${divs['III']}, Div IV: ${divs['IV']}, Div 0: ${divs['0']}.', '${w.activeTerm} ${w.activeExamType} (${w.activeExamSession.status}):\nGPA ya NECTA ya $cls ni ${gpa.toStringAsFixed(4)} — Daraja I: ${divs['I']}, II: ${divs['II']}, III: ${divs['III']}, IV: ${divs['IV']}, 0: ${divs['0']}.'),
        meta: _sd(context, 'Live Matokeo Snapshot', 'Picha ya Matokeo Moja kwa Moja'),
        actionLabel: _sd(context, 'Open Academics', 'Fungua Masomo'),
        onAction: () => widget.onOpenSchoolDay?.call(SchoolDayTab.academics),
      );
    }

    // 14. Publish exam results (Admin only)
    if (lower.contains('publish') && (lower.contains('exam') || lower.contains('result') || lower.contains('matokeo'))) {
      if (!w.isActualAdmin && !access.canManageStaff) {
        return _ChatBubbleItem.assistant(
          _sd(context, 'Only the School Administrator can publish exam results.', 'Msimamizi wa Shule pekee anaweza kuchapisha matokeo ya mtihani.'),
          meta: _sd(context, 'RBAC Guard', 'Mlinzi wa Ruhusa'),
        );
      }
      w.publishActiveExamSession();
      return _ChatBubbleItem.assistant(
        _sd(context, 'Published ${w.activeTerm} ${w.activeExamType} ${w.activeAcademicYear} results across Web & Mobile.', 'Matokeo ya ${w.activeTerm} ${w.activeExamType} ${w.activeAcademicYear} yamechapishwa kwenye Wavuti na Simu.'),
        meta: _sd(context, 'Live School Command · Executed', 'Amri ya Shule · Imetekelezwa'),
        actionLabel: _sd(context, 'View Matokeo', 'Ona Matokeo'),
        onAction: () => widget.onOpenSchoolDay?.call(SchoolDayTab.academics),
      );
    }

    // 15. Open Maktaba / Past papers
    if ((lower.contains('open') || lower.contains('fungua')) &&
        (lower.contains('maktaba') || lower.contains('paper') || lower.contains('library'))) {
      return _ChatBubbleItem.assistant(
        _sd(context, 'Maktaba ya Shule holds ${w.libraryItems.length} digital files (Cloudinary) and ${w.physicalBooks.length} physical TIE textbook titles (${w.activeBookLoansCount} currently borrowed).', 'Maktaba ya Shule ina faili ${w.libraryItems.length} za kidijitali (Cloudinary) na vitabu ${w.physicalBooks.length} vya TIE (${w.activeBookLoansCount} vimeazimwa sasa).'),
        meta: _sd(context, 'Live Maktaba Command', 'Amri ya Maktaba Moja kwa Moja'),
        actionLabel: _sd(context, 'Open Maktaba', 'Fungua Maktaba'),
        onAction: () => widget.onOpenSchoolDay?.call(SchoolDayTab.library),
      );
    }

    // 16. Open Teacher Duties / Clubs / TOD
    if ((lower.contains('open') || lower.contains('fungua')) &&
        (lower.contains('dut') || lower.contains('club') || lower.contains('tod'))) {
      return _ChatBubbleItem.assistant(
        _sd(context, 'Teacher Duties desk has ${w.clubs.length} active clubs and ${w.todLogs.length} Teacher on Duty (TOD) log entries.', 'Kitengo cha Wajibu wa Walimu kina vilabu ${w.clubs.length} hai na kumbukumbu ${w.todLogs.length} za Mwalimu Kumshughulikia (TOD).'),
        meta: _sd(context, 'Live School Command', 'Amri ya Shule Moja kwa Moja'),
        actionLabel: _sd(context, 'Open Duties & Clubs', 'Fungua Wajibu na Vilabu'),
        onAction: () => widget.onOpenSchoolDay?.call(SchoolDayTab.duties),
      );
    }

    // 17. Fee balances summary (strictly Finance / Admin roles)
    if ((lower.contains('balance') || lower.contains('ada') || lower.contains('fee') || lower.contains('deni')) &&
        (lower.contains('show') || lower.contains('summary') || lower.contains('owe') || lower.contains('open') || lower.contains('kiasi'))) {
      if (!access.canViewFinance) {
        return _ChatBubbleItem.assistant(
          _sd(context, 'Tuition balances and ClickPesa ledgers are restricted to Bursar and Admin desks.', 'Salio la ada na daftari la ClickPesa vinazuiwa kwa Mhunzi na Utawala.'),
          meta: _sd(context, 'RBAC Guard', 'Mlinzi wa Ruhusa'),
        );
      }
      final top = w.topFollowUpQueue.take(3).map((l) => '${l.name} (${formatTzs(l.balance)})').join(', ');
      return _ChatBubbleItem.assistant(
        _sd(context, 'Fee collection stands at ${w.feeCollectionRate.toStringAsFixed(1)}% (${formatTzs(w.totalCollectedFees)} collected, ${formatTzs(w.totalOutstandingFees)} outstanding across ${w.learnersWithBalanceCount} learners).\nTop balances: $top.', 'Ukusanyaji wa ada umefika ${w.feeCollectionRate.toStringAsFixed(1)}% (${formatTzs(w.totalCollectedFees)} yamekusanywa, ${formatTzs(w.totalOutstandingFees)} inadaiwa kwa wanafunzi ${w.learnersWithBalanceCount}).\nSalio kubwa: $top.'),
        meta: _sd(context, 'Live Finance Snapshot', 'Picha ya Fedha Moja kwa Moja'),
        actionLabel: _sd(context, 'Open Finance', 'Fungua Fedha'),
        onAction: () => widget.onOpenSchoolDay?.call(SchoolDayTab.finance),
      );
    }

    // 18. Open Role-Scoped Analytics
    if ((lower.contains('open') || lower.contains('fungua')) && lower.contains('analytics')) {
      return _ChatBubbleItem.assistant(
        _sd(context, 'Opening live analytics scoped specifically to ${w.activeStaff.label}.', 'Kufungua uchambuzi wa moja kwa moja kwa ${w.activeStaff.label}.'),
        meta: _sd(context, 'Live School Command', 'Amri ya Shule Moja kwa Moja'),
        actionLabel: _sd(context, 'Open Analytics', 'Fungua Uchambuzi'),
        onAction: widget.onOpenAnalytics,
      );
    }

    return null;
  }

  Future<void> _send(String rawText) async {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty || _sending) return;

    ShuleHaptics.light();

    final localCommand = _tryExecuteCommand(trimmed);
    if (localCommand != null) {
      setState(() {
        _lastError = null;
        _lastFailedPrompt = null;
        _items.add(_ChatBubbleItem.user(trimmed));
        _items.add(localCommand);
      });
      _scrollToBottom();
      return;
    }

    setState(() {
      _lastError = null;
      _lastFailedPrompt = null;
      _items.add(_ChatBubbleItem.user(trimmed));
      _sending = true;
      _barState = VoiceBarState.thinking;
    });
    _scrollToBottom();

    final history = _items
        .where((item) => !item.blocked)
        .take(_items.length - 1)
        .map((item) => AiChatTurn(
              role: item.isUser ? 'user' : 'assistant',
              content: item.text,
            ))
        .toList(growable: false);

    final activePaper = widget.workspace.aiPaperContext;
    final paperSummary = activePaper == null
        ? null
        : '${activePaper.title} (${activePaper.examLevel} · ${activePaper.subject} · ${activePaper.year})'
            '${activePaper.summaryText.isNotEmpty ? ' — ${activePaper.summaryText}' : ''}';

    final reply = await _service.sendChat(
      message: trimmed,
      role: '${widget.workspace.activeStaff.role} · ${widget.workspace.activeSubjectSpecialty}',
      actor: '${widget.workspace.activeStaff.fullName} (${widget.workspace.activeSubjectSpecialty})',
      history: history,
      studyLevel: _studyLevel,
      paperContext: paperSummary,
      schoolContext: widget.workspace.buildAiSchoolContext(),
    );

    if (!mounted) return;
    setState(() {
      _sending = false;
      _barState = VoiceBarState.idle;
      if (reply.blocked) {
        _items.add(
          _ChatBubbleItem.blocked(
            reply.error.isNotEmpty
                ? reply.error
                : _sd(context, 'Blocked by Shule Altra AI security policy.', 'Imezuiwa na sera ya usalama ya Shule Altra AI.'),
            category: reply.category,
          ),
        );
      } else if (!reply.success) {
        _lastError = reply.error;
        _lastFailedPrompt = trimmed;
      } else {
        _items.add(
          _ChatBubbleItem.assistant(
            reply.content,
            meta: '${reply.model} · ${reply.provider}',
          ),
        );
      }
    });
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 240),
        curve: Curves2.standard,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);

    return ListenableBuilder(
      listenable: widget.workspace,
      builder: (context, _) {
        final role = widget.workspace.activeStaff.role;
        final specialty = widget.workspace.activeSubjectSpecialty;
        final activePaper = widget.workspace.aiPaperContext;
        final starters = _starterPrompts(role, specialty, activePaper);
        final headline = _headlineFor(context, role, specialty);

        return Scaffold(
          backgroundColor: tokens.canvas,
          body: ShuleBackdrop(
            child: SafeArea(
              bottom: !widget.embedded,
              child: Column(
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      widget.embedded ? Space.lg : Space.sm,
                      Space.sm,
                      Space.lg,
                      Space.xs,
                    ),
                    child: Row(
                      children: [
                        if (!widget.embedded)
                          IconButton(
                            tooltip: _sd(context, 'Back', 'Rudi'),
                            onPressed: () => Navigator.of(context).pop(),
                            icon: Icon(Icons.arrow_back_rounded, color: tokens.ink),
                          ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _sd(context, 'Shule Altra AI', 'Shule Altra AI'),
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              Text(
                                '${widget.workspace.activeStaff.label} · $specialty',
                                style: Theme.of(context).textTheme.bodySmall,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        if (_items.isNotEmpty)
                          IconButton(
                            tooltip: _sd(context, 'Clear chat', 'Futa mazungumzo'),
                            onPressed: () {
                              ShuleHaptics.selection();
                              setState(() {
                                _items.clear();
                                _lastError = null;
                                _lastFailedPrompt = null;
                              });
                            },
                            icon: Icon(Icons.delete_sweep_outlined, color: tokens.inkMuted),
                          ),
                        StatusPill(
                          label: _sd(context, 'Protected · n8n EC2', 'Imelindwa · n8n EC2'),
                          icon: Icons.verified_user_outlined,
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.xs),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final lvl in _studyLevels) ...[
                            ChoicePill(
                              label: lvl,
                              compact: true,
                              selected: _studyLevel == lvl,
                              onSelected: () => setState(() => _studyLevel = lvl),
                            ),
                            const SizedBox(width: Space.xs),
                          ],
                          if (role == 'ADMIN' || role == 'TEACHER') ...[
                            const SizedBox(width: Space.xs),
                            for (final sp in _teacherSpecialties) ...[
                              ChoicePill(
                                label: _sd(context, sp == 'School Administration' ? 'Admin Desk' : '$sp Teacher', sp == 'School Administration' ? 'Kitengo cha Utawala' : '$sp Mwalimu'),
                                compact: true,
                                selected: specialty == sp,
                                onSelected: () => widget.workspace.setAiSubjectSpecialty(sp),
                              ),
                              const SizedBox(width: Space.xs),
                            ],
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (activePaper != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.xs),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Space.md,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.blueWash,
                          borderRadius: BorderRadius.circular(Corners.field),
                          border: Border.all(
                            color: tokens.primary.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.menu_book_rounded,
                              size: 16,
                              color: tokens.blueInk,
                            ),
                            const SizedBox(width: Space.xs),
                            Expanded(
                              child: Text(
                                'Regarding: ${activePaper.title}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                                      color: tokens.blueInk,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ),
                            InkWell(
                              onTap: () => widget.workspace.setAiPaperContext(null),
                              borderRadius: BorderRadius.circular(Corners.pill),
                              child: Padding(
                                padding: const EdgeInsets.all(4),
                                child: Icon(
                                  Icons.close_rounded,
                                  size: 16,
                                  color: tokens.blueInk,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  Divider(height: 1, color: tokens.border),
              Expanded(
                child: _items.isEmpty
                    ? ListView(
                        padding: const EdgeInsets.all(Space.lg),
                        children: [
                          Rise(
                            child: ShuleArtSurface(
                              motif: CardArtMotif.sparkles,
                              child: ShuleGlassCard(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        const ShuleGlyph(
                                          icon: Icons.auto_awesome_rounded,
                                          size: 40,
                                        ),
                                        const SizedBox(width: Space.md),
                                        Expanded(
                                          child: Text(
                                            headline,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleMedium,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: Space.sm),
                                    Text(
                                      'Tailored for $specialty at ${widget.workspace.identity.shortName}. Ask in English or Kiswahili — inspect timetables, add lessons, check truancy (Mkwepa), borrowed TIE books, top Form 4 scholars, kitchen rations, open maintenance faults, or Sick Bay & Gate Pass.',
                                      style:
                                          Theme.of(context).textTheme.bodySmall,
                                    ),
                                    const SizedBox(height: Space.sm),
                                    Wrap(
                                      spacing: Space.xs,
                                      runSpacing: Space.xs,
                                      children: [
                                        ActionChip(
                                          label: Text(_sd(context, 'Absent Today', 'Waliokuwepo Leo')),  // kept EN payload
                                          onPressed: () => _send('Who is absent today?'),
                                        ),
                                        ActionChip(
                                          label: const Text('Mkwepa (Truants)'),
                                          onPressed: () => _send('Show truants mkwepa vipindi'),
                                        ),
                                        if (widget.workspace.access.canViewAcademics) ...[
                                          ActionChip(
                                            label: Text(_sd(context, 'Monday Timetable', 'Ratiba ya Jumatatu')),
                                            onPressed: () => _send('Show Monday timetable'),
                                          ),
                                          ActionChip(
                                            label: Text(_sd(context, 'Top Form 4', 'Bora Darasa 4')),
                                            onPressed: () => _send('Top students Form 4'),
                                          ),
                                          ActionChip(
                                            label: Text(_sd(context, 'Borrowed Books', 'Vitabu Vilivyotolewa')),
                                            onPressed: () => _send('Who owes physical books?'),
                                          ),
                                          ActionChip(
                                            label: Text(_sd(context, 'Show Form 4 GPA', 'Ona GPA ya Darasa 4')),
                                            onPressed: () => _send('Show Form 4 NECTA GPA'),
                                          ),
                                        ],
                                        if (widget.workspace.access.canViewCanteen ||
                                            widget.workspace.access.canViewFinance)
                                          ActionChip(
                                            label: Text(_sd(context, 'Kitchen Stock', 'Hifadhi ya Jiko')),
                                            onPressed: () => _send('Food and kitchen stock status'),
                                          ),
                                        if (widget.workspace.access.canViewInventory)
                                          ActionChip(
                                            label: Text(_sd(context, 'Open Faults', 'Hitilafu Zilizo Wazi')),
                                            onPressed: () => _send('Open maintenance faults'),
                                          ),
                                        if (widget.workspace.access.canViewHostels ||
                                            widget.workspace.access.canViewAcademics)
                                          ActionChip(
                                            label: Text(_sd(context, 'Sick Bay & Gate', 'Zahanati na Geti')),
                                            onPressed: () => _send('Show sick bay and gate pass'),
                                          ),
                                        if (widget.workspace.access.canViewFinance)
                                          ActionChip(
                                            label: Text(_sd(context, 'Fee Balances', 'Salio la Ada')),
                                            onPressed: () => _send('Show fee balances summary'),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: Space.lg),
                          Text(
                            _sd(context, 'Suggested for your desk', 'Inapendekezwa kwa kitengo chako'),
                            style: Theme.of(context).textTheme.labelLarge,
                          ),
                          const SizedBox(height: Space.sm),
                          for (var i = 0; i < starters.length; i++) ...[
                            Rise(
                              delay: Duration(milliseconds: 50 * (i + 1)),
                              child: ShuleInnerTile(
                                onTap: () => _send(starters[i]),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.subdirectory_arrow_right_rounded,
                                      size: 18,
                                      color: tokens.primary,
                                    ),
                                    const SizedBox(width: Space.sm),
                                    Expanded(
                                      child: Text(
                                        starters[i],
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyMedium,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: Space.sm),
                          ],
                        ],
                      )
                    // Eager, not a lazy sliver. The empty state above builds its
                    // children directly, and that is why the welcome card is
                    // always findable while a reply in a lazy list was not: a
                    // sliver builds only what its viewport reaches, so on a short
                    // window the newest answer could exist nowhere — the reader
                    // saw their question and no reply. A conversation is a short,
                    // finite list of sentences; laying it all out is both cheap
                    // and the only way its text can be found or read aloud the
                    // moment it arrives.
                    : ListView(
                        controller: _scrollController,
                        padding: const EdgeInsets.all(Space.lg),
                        children: [
                          for (final item in _items)
                            Padding(
                              padding: const EdgeInsets.only(bottom: Space.md),
                              child: Rise(
                                child: _ChatBubbleCard(item: item),
                              ),
                            ),
                          if (_sending)
                            Padding(
                              padding: const EdgeInsets.only(bottom: Space.md),
                              child: ShuleGlassCard(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: Space.md,
                                  vertical: Space.md,
                                ),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: tokens.primary,
                                      ),
                                    ),
                                    const SizedBox(width: Space.md),
                                    Text(
                                      'Checking policy & thinking…',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          if (_lastError != null)
                            ShuleGlassCard(
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.error_outline_rounded,
                                    color: tokens.danger,
                                  ),
                                  const SizedBox(width: Space.sm),
                                  Expanded(
                                    child: Text(
                                      _lastError ?? _sd(context, 'Request failed.', 'Ombi limefungwa.'),
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(color: tokens.danger),
                                    ),
                                  ),
                                  if (_lastFailedPrompt != null)
                                    TextButton(
                                      onPressed: () {
                                        final prompt = _lastFailedPrompt!;
                                        setState(() {
                                          _lastError = null;
                                          _lastFailedPrompt = null;
                                        });
                                        _send(prompt);
                                      },
                                      child: Text(_sd(context, 'Retry', 'Jaribu tena')),
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  Space.lg,
                  Space.sm,
                  Space.lg,
                  widget.embedded ? Space.dockClearance : Space.md,
                ),
                child: VoiceBar(
                  onSubmit: _send,
                  state: _barState,
                  onStateChange: (next) => setState(() => _barState = next),
                  onVoiceStart: _startListening,
                  onCancel: _stopListening,
                  muted: _micMuted,
                  onMutedChange: (next) => setState(() => _micMuted = next),
                  placeholder: 'Ask Shule Altra AI…',
                  maxLength: 600,
                  // The wave follows the actual room: the platform reports its
                  // own loudness, and the recogniser's partial guesses land in
                  // the field as they arrive.
                  getLevel: () => _micMuted ? 0 : _dictation.level,
                  transcript: _dictatedPhrase,
                  value: _composerText,
                  onChanged: (next) {
                    _composerText = next;
                    if (next.isEmpty) _dictatedPhrase = '';
                  },
                  voiceHint: _voiceHint,
                ),
              ),
            ],
          ),
        ),
      ),
    );
      },
    );
  }
}

class _ChatBubbleItem {
  const _ChatBubbleItem._({
    required this.isUser,
    required this.blocked,
    required this.text,
    this.meta = '',
    this.category = '',
    this.actionLabel,
    this.onAction,
  });

  factory _ChatBubbleItem.user(String text) =>
      _ChatBubbleItem._(isUser: true, blocked: false, text: text);

  factory _ChatBubbleItem.assistant(
    String text, {
    String meta = '',
    String? actionLabel,
    VoidCallback? onAction,
  }) =>
      _ChatBubbleItem._(
        isUser: false,
        blocked: false,
        text: text,
        meta: meta,
        actionLabel: actionLabel,
        onAction: onAction,
      );

  factory _ChatBubbleItem.blocked(String text, {String category = ''}) =>
      _ChatBubbleItem._(
        isUser: false,
        blocked: true,
        text: text,
        category: category,
      );

  final bool isUser;
  final bool blocked;
  final String text;
  final String meta;
  final String category;
  final String? actionLabel;
  final VoidCallback? onAction;
}

class _ChatBubbleCard extends StatelessWidget {
  const _ChatBubbleCard({required this.item});

  final _ChatBubbleItem item;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    if (item.blocked) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: tokens.danger.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(Corners.card),
          border: Border.all(color: tokens.danger.withValues(alpha: 0.35)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(Space.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.shield_outlined, color: tokens.danger, size: 20),
              const SizedBox(width: Space.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _sd(context, 'Blocked by AI Security Guard', 'Imezuiwa na Mlinzi wa Usalama wa AI'),
                      style: Theme.of(context)
                          .textTheme
                          .labelLarge
                          ?.copyWith(color: tokens.danger),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.text,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (item.isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: tokens.primary,
              borderRadius: BorderRadius.circular(Corners.card),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Space.md,
                vertical: Space.md,
              ),
              child: Text(
                item.text,
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: tokens.onPrimary),
              ),
            ),
          ),
        ),
      );
    }

    return ShuleGlassCard(
      padding: const EdgeInsets.all(Space.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Text, not SelectableText. A reply is a sentence in a conversation:
          // it must be findable and copyable the way every other string in the
          // app is (and `find.text` in a test can see it, which is how the
          // command paths above are pinned).
          Text(
            item.text,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          if (item.actionLabel != null && item.onAction != null) ...[
            const SizedBox(height: Space.sm),
            FilledButton.tonalIcon(
              onPressed: item.onAction,
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
              icon: const Icon(Icons.bolt_rounded, size: 16),
              label: Text(item.actionLabel!),
            ),
          ],
          if (item.meta.isNotEmpty) ...[
            const SizedBox(height: Space.xs),
            Text(
              item.meta,
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ],
        ],
      ),
    );
  }
}
