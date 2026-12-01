/// Hardened Shule Altra AI Assistant screen backed by the EC2 n8n hub.
library;

import 'package:flutter/material.dart';

import '../data/demo_school_store.dart';
import '../design/card_art.dart';
import '../design/glass.dart';
import '../design/motion.dart';
import '../design/tokens.dart';
import '../design/widgets.dart';
import '../services/n8n_ai_service.dart';

class AiAssistantScreen extends StatefulWidget {
  const AiAssistantScreen({
    super.key,
    required this.workspace,
    this.embedded = false,
    N8nAiService? service,
  }) : _service = service;

  final SchoolWorkspace workspace;
  final bool embedded;
  final N8nAiService? _service;

  @override
  State<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

class _AiAssistantScreenState extends State<AiAssistantScreen> {
  late final N8nAiService _service = widget._service ?? N8nAiService();
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  final List<_ChatBubbleItem> _items = [];
  bool _sending = false;
  String? _lastError;
  String? _lastFailedPrompt;
  String _studyLevel = 'Form 1–4';

  static const _studyLevels = <String>['Form 1–4', 'Form 5–6', 'General'];

  List<String> _starterPrompts(String role, LibraryItem? paper) {
    if (paper != null) {
      return <String>[
        'Explain the key NECTA concepts tested in ${paper.title} in clear steps.',
        'Summarize how students can score an A in ${paper.subject} (${paper.examLevel}).',
        'Create 3 practice questions with solutions based on ${paper.title}.',
      ];
    }
    return switch (role) {
      'BURSAR' => const [
          'Draft a polite fee balance reminder for Form 4 parents in Kiswahili.',
          'Summarize daily mobile money reconciliation checklist for bursar.',
          'Suggest a clear payment plan structure for partial fee payers.',
        ],
      'HOSTEL' => const [
          'Prepare an evening hostel roll-call and dorm inspection checklist.',
          'Draft a short matron/warden notice about dorm hygiene and lights-out.',
          'Summarize weekend leave-out parent verification steps.',
        ],
      'TRANSPORT' => const [
          'Write a safety briefing for morning school bus drivers in Kiswahili.',
          'Draft a parent SMS update for a 15-minute bus delay due to rain.',
          'List daily pre-trip vehicle checks before departure.',
        ],
      _ => const [
          'Summarize 3 practical ways to boost Form 4 NECTA Division I passes.',
          'Draft a concise English & Kiswahili notice for Friday parent meeting.',
          'Create a 40-minute Form 3 lesson starter on quadratic equations.',
        ],
    };
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _send(String rawText) async {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty || _sending) return;

    ShuleHaptics.light();
    _controller.clear();
    setState(() {
      _lastError = null;
      _lastFailedPrompt = null;
      _items.add(_ChatBubbleItem.user(trimmed));
      _sending = true;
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
      role: widget.workspace.activeStaff.role,
      actor: widget.workspace.activeStaff.label,
      history: history,
      studyLevel: _studyLevel,
      paperContext: paperSummary,
    );

    if (!mounted) return;
    setState(() {
      _sending = false;
      if (reply.blocked) {
        _items.add(
          _ChatBubbleItem.blocked(
            reply.error.isNotEmpty
                ? reply.error
                : 'Blocked by Shule Altra AI security policy.',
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
        final activePaper = widget.workspace.aiPaperContext;
        final starters = _starterPrompts(role, activePaper);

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
                            tooltip: 'Back',
                            onPressed: () => Navigator.of(context).pop(),
                            icon: Icon(Icons.arrow_back_rounded, color: tokens.ink),
                          ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Shule Altra AI',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              Text(
                                '${widget.workspace.activeStaff.label} · ${widget.workspace.activeStaff.department}',
                                style: Theme.of(context).textTheme.bodySmall,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        if (_items.isNotEmpty)
                          IconButton(
                            tooltip: 'Clear chat',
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
                        const StatusPill(
                          label: 'Protected · n8n EC2',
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
                                            'NECTA & School Operations Assistant',
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleMedium,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: Space.sm),
                                    Text(
                                      'Protected against prompt injection and jailbreaking. Ask in English or Kiswahili for parent notices, attendance follow-ups, lesson outlines, or school reports.',
                                      style:
                                          Theme.of(context).textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: Space.lg),
                          Text(
                            'Suggested for your desk',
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
                    : ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.all(Space.lg),
                        itemCount: _items.length + (_sending ? 1 : 0) + (_lastError != null ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index < _items.length) {
                            final item = _items[index];
                            return Padding(
                              padding: const EdgeInsets.only(bottom: Space.md),
                              child: Rise(
                                child: _ChatBubbleCard(item: item),
                              ),
                            );
                          }
                          if (_sending && index == _items.length) {
                            return Padding(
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
                            );
                          }
                          return ShuleGlassCard(
                            child: Row(
                              children: [
                                Icon(
                                  Icons.error_outline_rounded,
                                  color: tokens.danger,
                                ),
                                const SizedBox(width: Space.sm),
                                Expanded(
                                  child: Text(
                                    _lastError ?? 'Request failed.',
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
                                    child: const Text('Retry'),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
              Container(
                padding: EdgeInsets.fromLTRB(
                  Space.lg,
                  Space.sm,
                  Space.lg,
                  widget.embedded ? Space.dockClearance : Space.md,
                ),
                decoration: BoxDecoration(
                  color: tokens.surface,
                  border: Border(top: BorderSide(color: tokens.border)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        minLines: 1,
                        maxLines: 4,
                        textInputAction: TextInputAction.send,
                        onSubmitted: _send,
                        decoration: InputDecoration(
                          hintText: 'Ask Shule Altra AI…',
                          filled: true,
                          fillColor: tokens.innerSurface,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: Space.md,
                            vertical: Space.md,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(Corners.field),
                            borderSide: BorderSide(color: tokens.border),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(Corners.field),
                            borderSide: BorderSide(color: tokens.border),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: Space.sm),
                    SizedBox(
                      width: kMinTapTarget,
                      height: kMinTapTarget,
                      child: FilledButton(
                        onPressed:
                            _sending ? null : () => _send(_controller.text),
                        style: FilledButton.styleFrom(
                          padding: EdgeInsets.zero,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(Corners.button),
                          ),
                        ),
                        child: const Icon(Icons.send_rounded, size: 20),
                      ),
                    ),
                  ],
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
  });

  factory _ChatBubbleItem.user(String text) =>
      _ChatBubbleItem._(isUser: true, blocked: false, text: text);

  factory _ChatBubbleItem.assistant(String text, {String meta = ''}) =>
      _ChatBubbleItem._(
        isUser: false,
        blocked: false,
        text: text,
        meta: meta,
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
                      'Blocked by AI Security Guard',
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
          SelectableText(
            item.text,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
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
