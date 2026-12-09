import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../l10n/app_localizations.dart';
import '../models/assistant_message.dart';
import '../state/assistant_provider.dart';
import '../state/auth_provider.dart';
import '../theme/app_motion.dart';
import '../theme/app_theme.dart';
import '../widgets/app_card.dart';
import '../widgets/audio_read_aloud_button.dart';
import '../widgets/voice_hold_to_speak_button.dart';

/// Voice-and-text construction site assistant with plain-language confirmation
/// cards, editable prefill retry, and an admin Team Activity feed.
class AssistantScreen extends ConsumerStatefulWidget {
  const AssistantScreen({super.key});

  @override
  ConsumerState<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends ConsumerState<AssistantScreen>
    with SingleTickerProviderStateMixin {
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  late final TabController _tabController;

  String _supervisionRange = 'today';
  String _supervisionStatus = 'all';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(assistantProvider.notifier).loadMyMessages();
      final user = ref.read(authProvider).currentUser;
      if (user != null && user.role.isAdmin) {
        ref.read(assistantProvider.notifier).loadSupervisionFeed();
      }
    });
  }

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _sendMessage([String? presetText]) async {
    final text = (presetText ?? _inputController.text).trim();
    if (text.isEmpty) return;

    if (presetText == null) _inputController.clear();
    final msg = await ref.read(assistantProvider.notifier).sendMessage(text);
    if (msg != null && mounted && _scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  void _refreshSupervision() {
    ref.read(assistantProvider.notifier).loadSupervisionFeed(
          range: _supervisionRange,
          status: _supervisionStatus,
        );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final state = ref.watch(assistantProvider);
    final isAdmin = ref.watch(authProvider).currentUser?.role.isAdmin ?? false;

    return Scaffold(
      appBar: AppBar(
        title: Text(l.assistantTitle),
        actions: [
          IconButton(
            tooltip: l.refresh,
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () {
              ref.read(assistantProvider.notifier).loadMyMessages();
              if (isAdmin) _refreshSupervision();
            },
          ),
        ],
        bottom: isAdmin
            ? TabBar(
                controller: _tabController,
                tabs: [
                  Tab(text: l.chatTab),
                  Tab(text: l.teamActivityTab),
                ],
              )
            : null,
      ),
      body: isAdmin
          ? TabBarView(
              controller: _tabController,
              children: [
                _buildChatTab(state),
                _buildSupervisionTab(state),
              ],
            )
          : _buildChatTab(state),
    );
  }

  Widget _buildChatTab(AssistantState state) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 840),
        child: Column(
          children: [
            Expanded(
              child: SmoothTabSwitcher(
                child: state.isLoading && state.myMessages.isEmpty
                    ? const Center(
                        key: ValueKey('loading'),
                        child: CircularProgressIndicator(),
                      )
                    : state.myMessages.isEmpty
                        ? KeyedSubtree(
                            key: const ValueKey('empty'),
                            child: _buildEmptyState(l, cs),
                          )
                        : ListView.separated(
                            key: const ValueKey('messages'),
                            controller: _scrollController,
                            reverse: true,
                            padding: const EdgeInsets.all(16),
                            itemCount: state.myMessages.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 12),
                            itemBuilder: (_, idx) =>
                                _buildMessageTurn(state.myMessages[idx]),
                          ),
              ),
            ),
            if (state.isSending)
              const LinearProgressIndicator(minHeight: 2),
            if (state.error != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                color: cs.errorContainer.withValues(alpha: 0.4),
                child: Row(
                  children: [
                    Icon(Icons.error_outline_rounded, size: 18, color: cs.error),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        state.error!,
                        style: TextStyle(fontSize: 13, color: cs.error),
                      ),
                    ),
                  ],
                ),
              ),
            _buildComposer(l, cs, state.isSending),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(AppLocalizations l, ColorScheme cs) {
    final examples = [
      l.examplePromptCrew,
      l.examplePromptMaterial,
      l.examplePromptTask,
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const SizedBox(height: 24),
          Icon(
            Icons.mic_none_rounded,
            size: 52,
            color: cs.primary,
          ),
          const SizedBox(height: 14),
          Text(
            l.emptyAssistantTitle,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            l.emptyAssistantSubtitle,
            textAlign: TextAlign.center,
            style: TextStyle(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 20),
          ...examples.map(
            (prompt) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AppCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                onTap: () => _sendMessage(prompt),
                child: Row(
                  children: [
                    Icon(
                      Icons.chat_bubble_outline_rounded,
                      size: 18,
                      color: cs.primary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        prompt,
                        style: const TextStyle(fontWeight: FontWeight.w500),
                      ),
                    ),
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 18,
                      color: cs.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageTurn(AssistantMessage msg) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final timeStr = DateFormat('h:mm a').format(msg.createdAt.toLocal());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // User message bubble
        if (msg.rawInput.trim().isNotEmpty)
          Align(
            alignment: Alignment.centerRight,
            child: Container(
              constraints: const BoxConstraints(maxWidth: 520),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: cs.primary,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                msg.rawInput,
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ),
        const SizedBox(height: 8),
        // Assistant response card
        Align(
          alignment: Alignment.centerLeft,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 580),
            padding: const EdgeInsets.all(14),
            decoration: AppTheme.cardDecoration(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        msg.assistantReply,
                        style: const TextStyle(fontSize: 14, height: 1.4),
                      ),
                    ),
                    AudioReadAloudButton(
                      text: msg.assistantReply,
                      iconSize: 18,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  timeStr,
                  style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                ),
                if (msg.isPending || msg.isExecuted || msg.isCancelled) ...[
                  const SizedBox(height: 10),
                  _buildActionFooter(msg, l, cs, allowEditPrefill: true),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildActionFooter(
    AssistantMessage msg,
    AppLocalizations l,
    ColorScheme cs, {
    required bool allowEditPrefill,
  }) {
    if (msg.isExecuted) {
      final okColor = AppTheme.statusSuccess(context);
      return Row(
        children: [
          Icon(Icons.check_circle_outline_rounded, size: 16, color: okColor),
          const SizedBox(width: 6),
          Text(
            l.savedActionBadge,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: okColor,
            ),
          ),
        ],
      );
    }

    if (msg.isCancelled) {
      return Text(
        l.cancelledActionBadge,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: cs.onSurfaceVariant,
        ),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
          onPressed: () =>
              ref.read(assistantProvider.notifier).executeAction(msg.id),
          icon: const Icon(Icons.check_rounded, size: 18),
          label: Text(l.confirmSaveBtn),
        ),
        if (allowEditPrefill && msg.rawInput.trim().isNotEmpty)
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () async {
              final draftText = msg.rawInput;
              await ref.read(assistantProvider.notifier).cancelAction(msg.id);
              if (mounted) {
                _inputController.text = draftText;
                _inputController.selection = TextSelection.fromPosition(
                  TextPosition(offset: draftText.length),
                );
              }
            },
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: Text(l.adjustActionBtn),
          ),
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
          onPressed: () =>
              ref.read(assistantProvider.notifier).cancelAction(msg.id),
          child: Text(l.cancel),
        ),
      ],
    );
  }

  Widget _buildComposer(AppLocalizations l, ColorScheme cs, bool isSending) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        color: cs.surface,
        border: Border(
          top: BorderSide(color: AppTheme.outlineColor(context)),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _inputController,
                enabled: !isSending,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _sendMessage(),
                decoration: InputDecoration(
                  hintText: l.typeOrSpeakHint,
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 8),
            VoiceHoldToSpeakButton(
              size: 48,
              onRecordingComplete: (path) async {
                await ref
                    .read(assistantProvider.notifier)
                    .sendVoiceMessage(path);
              },
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              onPressed: isSending ? null : () => _sendMessage(),
              icon: const Icon(Icons.send_rounded),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSupervisionTab(AssistantState state) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 920),
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              decoration: BoxDecoration(
                color: cs.surface,
                border: Border(
                  bottom: BorderSide(color: AppTheme.outlineColor(context)),
                ),
              ),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: Text(l.rollupPeriodToday),
                    selected: _supervisionRange == 'today',
                    onSelected: (sel) {
                      if (sel) {
                        setState(() => _supervisionRange = 'today');
                        _refreshSupervision();
                      }
                    },
                  ),
                  ChoiceChip(
                    label: Text(l.rollupPeriodWeek),
                    selected: _supervisionRange == 'week',
                    onSelected: (sel) {
                      if (sel) {
                        setState(() => _supervisionRange = 'week');
                        _refreshSupervision();
                      }
                    },
                  ),
                  ChoiceChip(
                    label: Text(l.filterAll),
                    selected: _supervisionStatus == 'all',
                    onSelected: (sel) {
                      if (sel) {
                        setState(() => _supervisionStatus = 'all');
                        _refreshSupervision();
                      }
                    },
                  ),
                  ChoiceChip(
                    label: Text(l.pendingStatus),
                    selected: _supervisionStatus == 'pending',
                    onSelected: (sel) {
                      if (sel) {
                        setState(() => _supervisionStatus = 'pending');
                        _refreshSupervision();
                      }
                    },
                  ),
                ],
              ),
            ),
            Expanded(
              child: state.supervisionMessages.isEmpty
                  ? Center(
                      child: Text(
                        l.supervisionEmpty,
                        style: TextStyle(color: cs.onSurfaceVariant),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: () async => _refreshSupervision(),
                      child: ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: state.supervisionMessages.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (_, idx) {
                          final msg = state.supervisionMessages[idx];
                          final timeStr = DateFormat('dd MMM · h:mm a')
                              .format(msg.createdAt.toLocal());
                          return AppCard(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        msg.userName,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      timeStr,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: cs.onSurfaceVariant,
                                      ),
                                    ),
                                    AudioReadAloudButton(
                                      text: msg.assistantReply,
                                      iconSize: 18,
                                    ),
                                  ],
                                ),
                                if (msg.rawInput.trim().isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    '"${msg.rawInput}"',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 6),
                                Text(msg.assistantReply),
                                const SizedBox(height: 10),
                                _buildActionFooter(
                                  msg,
                                  l,
                                  cs,
                                  allowEditPrefill: false,
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
