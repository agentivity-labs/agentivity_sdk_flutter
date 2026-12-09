import '../../../artifacts/interaction/ag_unknown_ask.dart';
import '../../../artifacts/interaction/ag_unknown_choices.dart';
import 'dart:typed_data';

import '../../../client/app_client/domain/typed_value.dart';
import 'package:flutter/material.dart';

import '../../../client/app_client/agentivity_client.dart';
import '../../../client/app_client/api/uploads_api.dart';
import '../../theme/ag_theme_data.dart';
import '../../tools/ag_ui_widget_registry.dart';
import '../../widgets/ag_ui_markdown_body.dart';
import 'ag_ui_chat_input.dart';
import 'ag_ui_chat_team_progress.dart';
import 'chat_controller.dart';
import 'conversation_end.dart';
import 'chat_models.dart';
import 'member_avatar.dart';
import 'chat_activity.dart';
import 'run_error.dart';
import 'team_progress.dart';
import 'team_views.dart';
import 'connection_notice.dart';
import '../../../client/core/connection_monitor.dart';

/// A complete chat discussion — message list + composer, orchestrated as one
/// widget — backed by a [ChatController].
///
/// ## Pull-based (REST) usage
///
/// ```dart
/// AgUiChatDiscussion(
///   controller: ChatController(provider: myProvider, contextId: runId),
///   threadId: threadId,
/// )
/// ```
///
/// ## Push-based (AG-UI events) — zero boilerplate
///
/// Pass `null` for [threadId] to let the panel auto-select the first available
/// thread (populated by `CHAT_THREAD_CREATED` events). Provide [onHilResponse]
/// so the panel can send the user's reply to the backend when a HIL gate is
/// active.
///
/// ```dart
/// AgUiChatDiscussion(
///   controller: ChatController.fromStream(
///     events: sseChannel.stream,
///     contextId: runId,
///   ),
///   threadId: null,          // auto-selects default thread from events
///   onHilResponse: (gate, text, source) async {
///     await api.postInteraction(
///       runId: runId,
///       threadId: gate.threadId,
///       requestId: gate.requestId,
///       text: text,
///     );
///   },
/// )
/// ```
///
/// Styling: add [AgThemeData] to your [ThemeData.extensions], or pass
/// [style] for a one-off override. Override individual parts with builders.
class AgUiChatDiscussion extends StatefulWidget {
  const AgUiChatDiscussion({
    super.key,
    required this.controller,
    this.threadId,
    this.style,
    this.widgetRegistry,
    this.messageBuilder,
    this.inputBuilder,
    this.emptyBuilder,
    this.loadingBuilder,
    this.inputHint = 'Type a message…',
    this.hilInputHint = 'Type your response…',
    this.initialInputText,
    this.autoLoad = true,
    this.onAttach,
    this.onHilResponse,
    this.onUploadFile,
    this.onStop,
    this.running,
    this.connection,
    this.showActiveMemberIndicator = false,
    this.activityLabel,
    this.activityStyle = const AgUiChatActivityStyle(),
    this.activityBuilder,
    this.showTeamProgress = true,
    required this.client,
    this.teamProgressSource,
    this.onNewConversation,
    this.conversationEndTexts = const AgUiConversationEndTexts(),
    this.executionId,
    this.teamMembers,
    this.teamProgressTexts = const AgUiTeamProgressTexts(),
    this.showSpeakerLabels = false,
    this.resolveMemberAvatar,
    // AgUiChatInput passthrough
    this.enableVoice = true,
    this.onTranscribeAudio,
    this.voiceProblemTexts = const AgUiVoiceProblemTexts(),
    this.enableAttachments = true,
    this.acceptedAttachmentExtensions,
    this.inputActionBar,
    this.inputLeadingActions,
    this.inputTrailingActions,
  });

  final ChatController controller;

  /// The thread to display.
  ///
  /// - Pass a specific `threadId` string to pin the panel to that thread.
  /// - Pass `null` to let the panel auto-select the default thread from
  ///   [ChatController.threads] (the first thread marked `isDefault`, or
  ///   else the first available thread). The panel stays empty until a thread
  ///   arrives via a `CHAT_THREAD_CREATED` event or [ChatController.loadThreads].
  final String? threadId;

  /// Visual overrides on top of [AgThemeData].
  final AgThemeData? style;

  /// Widget registry for rendering agent-produced artifact widgets
  /// (e.g. BarChart, StatusCard) inline in the conversation.
  /// When null, artifact messages fall back to rendering their metadata as text.
  final AgUiWidgetRegistry? widgetRegistry;

  /// Replace the default message bubble entirely.
  final Widget Function(ChatMessage message)? messageBuilder;

  /// Replace the default text input row.
  final Widget Function(void Function(String text) onSend)? inputBuilder;

  final WidgetBuilder? emptyBuilder;
  final WidgetBuilder? loadingBuilder;
  final String inputHint;

  /// Hint text shown in the input field when a HIL gate is active.
  final String hilInputHint;

  /// Text put in the input when the chat opens, for the person to send as it is or to complete (a request the app
  /// prepared from what they were looking at). Read once: changing it later does not overwrite what they typed.
  final String? initialInputText;

  /// Call [ChatController.loadThreads] on first build.
  final bool autoLoad;

  /// Called when the user taps the attachment button. Should return a list of
  /// attachments chosen by the user, or `null` if the picker was cancelled.
  final Future<List<ChatAttachment>?> Function(BuildContext context)? onAttach;

  /// Called when the user submits a response to a pending HIL gate.
  ///
  /// [gate] contains `requestId`, `threadId`, `question`, and `title`.
  /// [text] is the user's response text.
  ///
  /// Post this to the backend interaction endpoint, then the run resumes and
  /// subsequent SSE events will clear [ChatController.pendingHilGate]
  /// automatically via a `CHAT_HIL_RESOLVED` event (or you can call
  /// [ChatController.clearHilGate] after a successful POST).
  ///
  /// When `null`, the HIL gate banner is shown as read-only (no input).
  /// [source] is `'text'` when the user typed the response in the input box, or
  /// `'widget'` when it was submitted through an interaction widget (ChoiceCard,
  /// QuestionForm…). Forward it to the backend so widget-sourced responses are stored
  /// for history but not rendered as a redundant user bubble.
  /// [values] are the values of an answer given by a widget, each with its type (a photo, a number…): pass them on to
  /// `client.runs.submitHilResponse(values: …)`, which gives them to the step that asked as they are.
  final Future<void> Function(ChatHilGate gate, String text, String source, [TypedValues? values])? onHilResponse;

  /// Lets an interactive widget hand a file to the platform — a `SourceInput` upload. Left out, the [client]'s own uploads are
  /// used, so any app shows a card and takes a file with nothing to wire: give this only to upload somewhere else.
  final Future<UploadedFile> Function(String fileName, Uint8List bytes)? onUploadFile;

  /// How a widget uploads a file here: what the app gave, or the platform's client. Null only when there is neither.
  Future<UploadedFile> Function(String fileName, Uint8List bytes) get _upload => onUploadFile ?? (name, bytes) => client.uploads.upload(bytes, name);

  /// Called when the user presses the stop button in the input box — the interrupt every chat app offers while a model is
  /// working. Providing it turns the send button into a stop button for as long as a run is in progress; the app cancels
  /// the run (e.g. `client.runs.cancelExecution`). Off by default: without it the input behaves as before.
  final Future<void> Function()? onStop;

  /// Whether the app knows a run is in progress (drives the stop button), e.g. from [ExecutionStatusesController], which is
  /// right on a reopened execution too. Combined with what the stream reports ([ChatController.isAwaitingResponse]): either
  /// one is enough, since an execution's status API does not always report a resumed team as running yet.
  final bool? running;

  /// Shows a "member at work" indicator (avatar + name + animated dots) above the input
  /// while a Team member is taking its turn (driven by [ChatController.activeMember]).
  /// Off by default; has no effect for a standalone Agent, which never sets [ChatController.activeMember].
  final bool showActiveMemberIndicator;

  /// What the app says is going on ("Reading your files"), shown instead of the default text. Null leaves the default:
  /// the member at work when there is one, otherwise [AgUiChatActivityStyle.thinkingLabel].
  final String? activityLabel;

  /// The look of the activity indicator: animation, mark, colour, text style, delay, wording.
  final AgUiChatActivityStyle activityStyle;

  /// Draws the activity indicator instead of the default one.
  final Widget Function(BuildContext context, AgUiChatActivity activity)? activityBuilder;

  /// Shows the team at work in the thread ([AgUiChatTeamProgress]): one line per agent while an execution goes on, collapsed to one
  /// line when it ends. On by default; it appears once a team really works together, never for a standalone Agent or a manager
  /// answering alone. While it shows, it stands in for the two indicators above. Mirrors the React SDK's `showTeamProgress`.
  final bool showTeamProgress;

  /// The platform's client. Given, [showTeamProgress] reads the execution: every member, each one's result. Without it, it goes by
  /// the stream alone: the names and statuses of the agents that took a turn.
  final AgentivityClient client;

  /// Reads the execution from somewhere else than [client].
  final AgUiTeamProgressSource? teamProgressSource;

  /// The person starts another conversation, from zero: the app forgets its execution, so that the next message starts a new one, and
  /// clears the controller. Providing it is what offers the choice, once a job is finished or a conversation has ended.
  final VoidCallback? onNewConversation;

  /// Other words, or another language, for what is offered at the end of a job or of a conversation.
  final AgUiConversationEndTexts conversationEndTexts;

  /// The execution [showTeamProgress] follows. Left out, the one the stream tells about; give it for an execution reopened from its history.
  final String? executionId;

  /// The team's members, for a key that cannot read the team (a key for a web page). Left out, they are read from the execution's team.
  final List<AgUiTeamMember>? teamMembers;

  /// Other words, or another language, for [showTeamProgress].
  final AgUiTeamProgressTexts teamProgressTexts;

  /// The client's connection monitor (`client.connection`). When given, the conversation says on its own when the server cannot be
  /// reached — with a countdown to the next attempt and a "Retry now" button.
  final ConnectionMonitor? connection;

  /// Shows an avatar+name header above each assistant bubble, identifying which Team
  /// member sent it. Off by default; has no effect for a standalone Agent's messages
  /// (they carry no author identity).
  final bool showSpeakerLabels;

  /// Maps a member's identity ([AgUiChatMember]) to an avatar (image/emoji/color).
  /// Shared by both [showActiveMemberIndicator] and [showSpeakerLabels]. Falls back to a
  /// deterministic initials+color avatar when omitted or returning `null`.
  final AgUiMemberAvatar? Function(AgUiChatMember member)? resolveMemberAvatar;

  // ── AgUiChatInput passthrough ──────────────────────────────────────────────

  /// Shows a microphone button in [AgUiChatInput]. Forwarded to [AgUiChatInput.enableVoice].
  final bool enableVoice;

  /// Uploads recorded audio for transcription. Forwarded to
  /// [AgUiChatInput.onTranscribeAudio] — `null` shows the mic disabled with a
  /// tooltip (e.g. no speech-to-text credential configured).
  final Future<String?> Function(Uint8List audioBytes, String mimeType)? onTranscribeAudio;

  /// [AgUiChatInput.voiceProblemTexts]: what the field says when dictation fails.
  final AgUiVoiceProblemTexts voiceProblemTexts;

  /// Shows the file attachment button in [AgUiChatInput]. Forwarded to [AgUiChatInput.enableAttachments].
  final bool enableAttachments;

  /// File extensions accepted by the input picker. Forwarded to [AgUiChatInput.acceptedExtensions].
  final List<String>? acceptedAttachmentExtensions;

  /// Full-width widget above the text field row. Forwarded to [AgUiChatInput.actionBar].
  final Widget? inputActionBar;

  /// Leading icon buttons in [AgUiChatInput]. Forwarded to [AgUiChatInput.leadingActions].
  final List<Widget>? inputLeadingActions;

  /// Trailing widgets after the send button. Forwarded to [AgUiChatInput.trailingActions].
  final List<Widget>? inputTrailingActions;

  @override
  State<AgUiChatDiscussion> createState() => _AgUiChatDiscussionState();
}

class _AgUiChatDiscussionState extends State<AgUiChatDiscussion> {
  final _inputController = TextEditingController();
  final _scrollController = ScrollController();
  List<ChatMessage> _messages = const [];
  bool _loadingMessages = false;
  // The question whose answer is on its way: the answer box waits for it only while that question is the one open. The answer
  // can take the whole next turn to come back (the Studio's Assistant: minutes), and a new question asked meanwhile must be
  // answerable at once, not shown over a box that types nothing.
  String? _submittingGate;

  bool get _submittingHil => _submittingGate != null && _submittingGate == widget.controller.pendingHilGate?.requestId;
  bool _stopping = false;
  AgUiTeamProgressController? _teamProgress;
  bool _teamWasAtWork = false;

  void _startTeamProgress() {
    final client = widget.client;
    _teamProgress = widget.showTeamProgress ? (AgUiTeamProgressController(chat: widget.controller, source: widget.teamProgressSource ?? (client != null ? AgUiTeamProgressSource.of(client) : null), executionId: widget.executionId, members: widget.teamMembers)..addListener(_onTeamProgress)) : null;
  }

  void _onTeamProgress() {
    if (!mounted) return;
    final progress = _teamProgress?.progress;
    final atWork = progress != null && progress.visible && progress.isLive;
    // The team's list is new at the bottom of the thread: the person sees it come.
    if (atWork && !_teamWasAtWork) _scrollToBottom();
    _teamWasAtWork = atWork;
    setState(() {});
  }

  Future<void> _stop() async {
    final onStop = widget.onStop;
    if (onStop == null || _stopping) return;
    setState(() => _stopping = true);
    try {
      await onStop();
    } finally {
      if (mounted) setState(() => _stopping = false);
    }
  }

  /// Resolved thread: [widget.threadId] if set, otherwise auto-selected.
  String? get _activeThreadId {
    if (widget.threadId != null) return widget.threadId;
    final threads = widget.controller.threads;
    if (threads.isEmpty) return null;
    return (threads.firstWhere((t) => t.isDefault, orElse: () => threads.first)).threadId;
  }

  @override
  void initState() {
    super.initState();
    if (widget.initialInputText case final text? when text.isNotEmpty) {
      _inputController.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
    }
    widget.controller.addListener(_onControllerChange);
    _startTeamProgress();
    if (widget.autoLoad) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _loadMessages();
      });
    }
  }

  @override
  void didUpdateWidget(AgUiChatDiscussion old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_onControllerChange);
      widget.controller.addListener(_onControllerChange);
      // What is on screen belongs to the chat that is going: a page that builds a chat, then swaps it for the one it has read
      // the conversation into, kept showing the empty one until something new was announced — and on a conversation that has
      // ended, nothing ever is, so it stayed empty for good.
      _messages = const [];
      _loadMessages();
    }
    if (old.threadId != widget.threadId) _loadMessages();
    if (old.controller != widget.controller || old.showTeamProgress != widget.showTeamProgress || old.client != widget.client || old.teamProgressSource != widget.teamProgressSource || old.executionId != widget.executionId || old.teamMembers != widget.teamMembers) {
      _teamProgress?.dispose();
      _startTeamProgress();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChange);
    _teamProgress?.dispose();
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onControllerChange() {
    // When a new thread is discovered via events, load its messages.
    final threadId = _activeThreadId;
    if (threadId != null && _messages.isEmpty && !_loadingMessages) {
      _loadMessages();
    }
    // Merge locally-cached messages from push events. Reassign on ANY real
    // change, not just a length change — an in-place upsert (e.g.
    // ChatController replacing an existing message by id, same list length)
    // used to be skipped by the old `local.length != _messages.length`
    // check, so updated content/metadata on an existing message (like an
    // "answered" flag on an interactive widget) could silently fail to
    // reach this panel's own _messages snapshot. Only auto-scroll when the
    // list actually grew (a genuinely new message) — an in-place update to
    // an existing message shouldn't yank the view if the user has scrolled
    // up to read history.
    if (threadId != null) {
      final local = widget.controller.localMessages(threadId);
      if (local.isNotEmpty && !_sameMessages(local, _messages)) {
        final grew = local.length > _messages.length;
        setState(() => _messages = local);
        if (grew) _scrollToBottom();
        return;
      }
    }
    setState(() {});
  }

  /// Cheap, id/updatedAt/text-based comparison — enough to detect both a
  /// newly-appended message (length differs) and an in-place upsert of an
  /// existing one (same length, some entry's fields differ), without a full
  /// deep-equality check on every controller notification.
  static bool _sameMessages(List<ChatMessage> a, List<ChatMessage> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      final x = a[i], y = b[i];
      if (x.id != y.id || x.updatedAt != y.updatedAt || x.text != y.text) return false;
    }
    return true;
  }

  Future<void> _loadMessages() async {
    final threadId = _activeThreadId;
    if (threadId == null) return;
    // Use locally-cached messages first (push-based).
    final cached = widget.controller.localMessages(threadId);
    if (cached.isNotEmpty) {
      setState(() => _messages = cached);
      _scrollToBottom();
      return;
    }
    setState(() => _loadingMessages = true);
    try {
      final detail = await widget.controller.openThread(threadId: threadId);
      if (mounted) {
        // After the async gap, prefer push-injected messages that may have
        // arrived while the REST call was in flight — never overwrite them.
        final local = widget.controller.localMessages(threadId);
        setState(() => _messages = local.isNotEmpty ? local : detail.messages);
      }
    } finally {
      if (mounted) setState(() => _loadingMessages = false);
    }
    _scrollToBottom();
  }

  /// True when [message] carries at least one interactive widget block (a multi-block
  /// widget, or a standalone artifact message) — used to find the single most recent
  /// widget message that may still accept a response.
  /// A display component (a chart, a cover image) is skipped: arriving after the question, it
  /// must not take the question's place and leave the real one read-only.
  bool _hasInteractiveWidget(ChatMessage message) {
    bool asks(Object? type, Object? props) => type is String && !(widget.widgetRegistry?.isDisplay(type, props is Map ? Map<String, dynamic>.from(props) : null) ?? false);
    final blocks = message.blocks;
    if (blocks != null && blocks.any((b) => b.type != 'text' && asks(b.type, b.widgetProps))) return true;
    return asks(message.metadata?['widgetType'], message.metadata?['widgetProps']);
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(_scrollController.position.maxScrollExtent, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
      }
    });
  }

  // [attachments]: the files of this message (the photos a person adds later in a conversation go with it, as the first ones).
  Future<void> _send(String text, [List<ChatAttachment>? attachments]) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    _inputController.clear();
    _offerAnswered = true;
    try {
      await widget.controller.sendMessage(threadId: _activeThreadId, text: trimmed, attachments: attachments == null || attachments.isEmpty ? null : attachments);
    } catch (error) {
      // Refused, not failed: the text is not lost, and a conversation that has ended says what comes next.
      if (!widget.controller.noteSendRefused(error)) rethrow;
      _inputController.text = trimmed;
      return;
    }
    await _loadMessages();
  }

  // The offer read from the platform when a chat reopens goes when the person answers it, as the one the stream brought.
  bool _offerAnswered = false;

  Future<void> _closeConversation() async {
    final id = widget.executionId ?? widget.controller.executionId;
    if (id != null) await widget.client.runs.closeExecution(id);
    widget.controller.markConversationEnded();
  }

  void _goOn() {
    setState(() => _offerAnswered = true);
    widget.controller.dismissConversationEnd();
  }

  Future<void> _submitHilResponse(String text, {String source = 'text', TypedValues? values}) async {
    final trimmed = text.trim();
    final gate = widget.controller.pendingHilGate;
    if ((trimmed.isEmpty && (values == null || values.isEmpty)) || gate == null || _submittingGate == gate.requestId) return;
    _inputController.clear();
    setState(() => _submittingGate = gate.requestId);
    try {
      // The server adds the user's response to the thread and echoes it back
      // via CHAT_MESSAGE_RECEIVED(role=user) SSE — no local optimistic add needed.
      // (Widget-sourced responses are flagged so the echo is not rendered.)
      await widget.onHilResponse?.call(gate, trimmed, source, values);
      // Only the gate that was just answered: the response can return after the run has already reached its NEXT
      // gate (the reply request resolves once the run suspends again), and clearing unconditionally wiped that new question.
      if (widget.controller.pendingHilGate?.requestId == gate.requestId) {
        widget.controller.clearHilGate();
        // It is working again from here: what it answers to said it had finished when it stopped to ask.
        widget.controller.noteWorkingAgain();
      }
    } finally {
      if (mounted && _submittingGate == gate.requestId) setState(() => _submittingGate = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.style;
    final theme = AgThemeData.of(context).copyWith(bubbleUserColor: s?.bubbleUserColor, bubbleAgentColor: s?.bubbleAgentColor, bubbleSystemColor: s?.bubbleSystemColor, bubbleUserTextStyle: s?.bubbleUserTextStyle, bubbleAgentTextStyle: s?.bubbleAgentTextStyle, bubbleRadius: s?.bubbleRadius, inputDecoration: s?.inputDecoration, sendIconColor: s?.sendIconColor);

    final hilGate = widget.controller.pendingHilGate;
    final isHilActive = hilGate != null;
    final progress = _teamProgress?.progress;
    final teamShown = progress != null && progress.visible;
    final teamAtWork = teamShown && progress.isLive;

    // ── Messages area ──────────────────────────────────────────────────────
    // Always build the Column so the input is always visible at the bottom.
    // The messages area shows the appropriate state (empty, loading, list).
    final Widget messagesArea;
    if (_loadingMessages || (widget.controller.isLoading && _activeThreadId == null && _messages.isEmpty)) {
      messagesArea = widget.loadingBuilder?.call(context) ?? const Center(child: CircularProgressIndicator());
    } else if (_activeThreadId == null && _messages.isEmpty && !isHilActive && !teamShown) {
      messagesArea = widget.emptyBuilder?.call(context) ?? const SizedBox.shrink();
    } else {
      // Only the most recent message carrying an interactive widget may still be answered —
      // every earlier widget (already resolved, or superseded by a later gate) renders read-only.
      // Keying off "last widget-bearing message" rather than "last message in the list" keeps
      // trailing plain-text messages (which are not answers) from wrongly re-enabling an old widget.
      final lastWidgetIndex = _messages.lastIndexWhere(_hasInteractiveWidget);
      // At the bottom while the team works; once it has ended, between the request and what came of it, as a line of steps.
      final request = _messages.lastIndexWhere((m) => m.role == ChatMessageRole.user);
      final teamAt = !teamShown ? -1 : (teamAtWork || request < 0 ? _messages.length : request + 1);
      messagesArea = ListView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.all(12),
        itemCount: _messages.length + (teamShown ? 1 : 0),
        itemBuilder: (context, index) {
          if (index == teamAt) return Align(alignment: AlignmentDirectional.centerStart, child: AgUiChatTeamProgress(key: const ValueKey('team-progress'), progress: progress!, resolveMemberAvatar: widget.resolveMemberAvatar, texts: widget.teamProgressTexts));
          final i = teamAt >= 0 && index > teamAt ? index - 1 : index;
          final msg = _messages[i];
          if (widget.messageBuilder != null) return widget.messageBuilder!(msg);
          final isActiveWidget = isHilActive && i == lastWidgetIndex;
          return _MessageBubble(
            key: ValueKey(msg.id),
            message: msg,
            theme: theme,
            widgetRegistry: widget.widgetRegistry,
            enabled: isActiveWidget,
            onUploadFile: widget._upload,
            onWidgetSubmit: isActiveWidget && widget.onHilResponse != null
                ? (response, [values]) {
                    final gate = widget.controller.pendingHilGate;
                    if (gate != null) _submitHilResponse(response, source: 'widget', values: values);
                  }
                : null,
            showSpeakerLabel: widget.showSpeakerLabels,
            resolveMemberAvatar: widget.resolveMemberAvatar,
          );
        },
      );
    }

    final activeMember = widget.controller.activeMember;
    final runError = widget.controller.runError;
    final teamProgress = _teamProgress?.progress;
    final conversationEnded = widget.controller.conversationEnded || teamProgress?.closed == true;
    final offered = !conversationEnded && widget.controller.pendingHilGate == null && !widget.controller.isAwaitingResponse && widget.running != true && (widget.controller.jobFinished || (teamProgress?.jobFinished == true && !_offerAnswered));
    return Column(
      children: [
        Expanded(child: messagesArea),

        if (widget.connection != null) AgUiConnectionNotice(monitor: widget.connection!),

        if (runError != null) AgUiChatRunError(error: runError, onDismiss: widget.controller.dismissRunError),

        if (conversationEnded || offered)
          AgUiChatConversationEnd(
            ended: conversationEnded,
            onContinue: _goOn,
            onClose: (widget.executionId ?? widget.controller.executionId) != null ? _closeConversation : null,
            onStartNew: widget.onNewConversation,
            texts: widget.conversationEndTexts,
          ),

        if (widget.showActiveMemberIndicator && activeMember != null && !teamAtWork)
          _ActiveMemberIndicator(member: AgUiChatMember(memberEntityId: activeMember.memberEntityId, displayName: activeMember.displayName), resolver: widget.resolveMemberAvatar),

        // The line that says a run is at work, at the end of the conversation: always there, for an agent, a workflow and a
        // team alike, so a long wait never looks like nothing happening. A small turning mark, "In progress…" or the team member
        // at work, and the time it has been working; gone the moment the run answers, ends, fails, is stopped or asks
        // something. It follows the same signal as the stop button, and shows only after [AgUiChatActivityStyle.delay], so a
        // quick answer shows none. Always in the tree, so that it keeps its own delay; it draws nothing when idle.
        Align(
            alignment: AlignmentDirectional.centerStart,
            child: AgUiChatActivityIndicator(
              // Busy is what the stop button goes by. A question waiting for its answer is not work in progress; one
              // whose answer is on its way is.
              activity: (!isHilActive || _submittingHil) && ((widget.running ?? false) || widget.controller.isAwaitingResponse)
                  ? AgUiChatActivity(label: widget.activityLabel, stepName: widget.controller.currentStep, memberEntityId: activeMember?.memberEntityId, memberName: activeMember?.displayName)
                  : null,
              style: widget.activityStyle,
              builder: widget.activityBuilder,
            ),
          ),

        // No HIL gate banner: the agent's question (with questions_to_ask) is already
        // published as a chat message, so the thread itself is the source of truth.
        // We only switch the input field to HIL mode so the response is routed correctly.

        // Input: HIL response field OR normal send input (always visible).
        if (isHilActive && widget.onHilResponse != null)
          Padding(padding: const EdgeInsets.all(8), child: AgUiChatInput(controller: _inputController, hint: widget.hilInputHint, hilHint: widget.hilInputHint, isHil: true, loading: _submittingHil, running: _submittingHil && ((widget.running ?? false) || widget.controller.isAwaitingResponse), onStop: widget.onStop == null ? null : _stop, stopping: _stopping, enableAttachments: false, onSend: (text, _) => _submitHilResponse(text)))
        else
          Padding(
            padding: const EdgeInsets.all(8),
            child:
                widget.inputBuilder?.call(_send) ??
                AgUiChatInput(
                  controller: _inputController,
                  hint: widget.inputHint,
                  hilHint: widget.hilInputHint,
                  enableVoice: widget.enableVoice,
                  onTranscribeAudio: widget.onTranscribeAudio,
                  voiceProblemTexts: widget.voiceProblemTexts,
                  enableAttachments: widget.enableAttachments,
                  acceptedExtensions: widget.acceptedAttachmentExtensions,
                  actionBar: widget.inputActionBar,
                  leadingActions: widget.inputLeadingActions,
                  trailingActions: widget.inputTrailingActions,
                  running: (widget.running ?? false) || widget.controller.isAwaitingResponse,
                  onStop: widget.onStop == null ? null : _stop,
                  stopping: _stopping,
                  onSend: (text, attachments) => _send(text, [
                    for (final a in attachments)
                      if (a is AgUiImageBytesAttachment)
                        ImageBytesAttachment(bytes: a.bytes, name: a.name, mimeType: a.mimeType)
                      else if (a is AgUiFileBytesAttachment)
                        FileBytesAttachment(bytes: a.bytes, name: a.name, mimeType: a.mimeType),
                  ]),
                ),
          ),
      ],
    );
  }
}

/// "Team member at work" indicator (Option A) — an avatar, the active member's name, and an
/// animated ellipsis. Optional, opt-in via [AgUiChatDiscussion.showActiveMemberIndicator].
/// Rendered only while [ChatController.activeMember] is set — i.e. only during a Team
/// conversation where the backend reports which member is currently taking its turn; a
/// standalone Agent run never sets this, so the indicator never appears for it.
class _ActiveMemberIndicator extends StatelessWidget {
  const _ActiveMemberIndicator({required this.member, this.resolver});

  final AgUiChatMember member;
  final AgUiMemberAvatar? Function(AgUiChatMember member)? resolver;

  @override
  Widget build(BuildContext context) {
    final textStyle = Theme.of(context).textTheme.bodySmall?.copyWith(fontStyle: FontStyle.italic, color: Theme.of(context).colorScheme.onSurfaceVariant);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          MemberAvatarWidget(member: member, resolver: resolver, size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text('${member.displayName ?? member.memberEntityId} is working on it…', style: textStyle, overflow: TextOverflow.ellipsis)),
        ],
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({super.key, required this.message, required this.theme, this.widgetRegistry, this.onWidgetSubmit, this.onUploadFile, this.enabled = false, this.showSpeakerLabel = false, this.resolveMemberAvatar});

  final ChatMessage message;
  final AgThemeData theme;
  final AgUiWidgetRegistry? widgetRegistry;
  final void Function(String response, [TypedValues? values])? onWidgetSubmit;

  /// Lets an interactive widget hand a file to the platform (a `SourceInput` upload); injected as `__upload`.
  final Future<UploadedFile> Function(String fileName, Uint8List bytes)? onUploadFile;
  final bool showSpeakerLabel;
  final AgUiMemberAvatar? Function(AgUiChatMember member)? resolveMemberAvatar;

  /// Whether this message's widget (if any) is still awaiting a response.
  /// When `false`, a widget that asked something is rendered read-only (dimmed,
  /// inputs ignored) — it belongs to a resolved or superseded HIL gate. A display
  /// component is never dimmed: it is a result, not a question.
  final bool enabled;

  /// Wraps an already-resolved/superseded widget so it reads as inert history:
  /// dimmed and unclickable, without needing each widget implementation to know
  /// about gates or track "was I the one that got answered".
  ///
  /// Always wraps with the SAME widget shape regardless of [enabled], only
  /// varying the ignoring/opacity values — conditionally including/excluding
  /// the wrapper (`enabled ? built : IgnorePointer(...)`) changes the widget
  /// type at this Element slot the instant a HIL gate resolves, which forces
  /// Flutter to dispose the old Element (and its State — the typed answer's
  /// TextEditingControllers) and mount a fresh one, so the answer text
  /// silently disappeared right when the form flipped to read-only.
  // A widget this app does not have, on the question waiting for an answer: what it says and a field to answer, never nothing.
  Widget? _unknownAsk(String type, Map<String, dynamic> props) => enabled && props['__onSubmit'] != null ? AgUnknownAsk(type: type, props: props) : null;

  Widget _dimIfDisabled(Widget built, String component, [Map<String, dynamic>? props]) {
    final live = enabled || (widgetRegistry?.isDisplay(component, props) ?? false);
    return IgnorePointer(
      ignoring: !live,
      child: Opacity(opacity: live ? 1.0 : 0.55, child: built),
    );
  }

  /// Avatar+name header shown above this bubble when [showSpeakerLabel] is on and the
  /// message carries author identity ([ChatMessage.authorId]/`.authorName` — populated
  /// for a Team member's turn, left unset for a standalone Agent).
  Widget? _speakerLabel(BuildContext context) {
    final name = message.authorName ?? message.authorId;
    if (!showSpeakerLabel || name == null) return null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          MemberAvatarWidget(member: AgUiChatMember(memberEntityId: message.authorId, displayName: message.authorName), resolver: resolveMemberAvatar, size: 18),
          const SizedBox(width: 6),
          Text(name, style: Theme.of(context).textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Widget-sourced HIL responses are persisted for history but not rendered:
    // the interaction widget itself already displays the user's answer.
    if (message.metadata?['interaction.source'] == 'widget') {
      return const SizedBox.shrink();
    }

    final isUser = message.role == ChatMessageRole.user;
    final isSystem = message.role == ChatMessageRole.system;

    // User messages: right-aligned bubble with background, compact spacing.
    if (isUser) {
      final colorScheme = Theme.of(context).colorScheme;
      final bg = theme.bubbleUserColor ?? colorScheme.primaryContainer;
      final textStyle = theme.bubbleUserTextStyle;
      return Align(
        alignment: Alignment.centerRight,
        child: Container(margin: const EdgeInsets.symmetric(vertical: 2), padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.72), decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(theme.bubbleRadius)), child: Text(message.text, style: textStyle)),
      );
    }

    // System messages: subtle italicised label, no background.
    if (isSystem) {
      return Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Text(message.text, style: Theme.of(context).textTheme.bodySmall?.copyWith(fontStyle: FontStyle.italic, color: Theme.of(context).colorScheme.onSurfaceVariant)));
    }

    // Multi-block messages (e.g. interact_with_human: intro text + a widget in one call).
    // Rendered front-to-back in a single bubble — text blocks as markdown, widget blocks
    // through the same registry/submit wiring as standalone widget messages below.
    final blocks = message.blocks;
    if (blocks != null && blocks.isNotEmpty) {
      final textStyle = theme.bubbleAgentTextStyle;
      final textColor = textStyle?.color ?? Theme.of(context).colorScheme.onSurface;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_speakerLabel(context) case final label?) label,
            for (final block in blocks)
              if (block.type == 'text')
                if ((block.text ?? '').isNotEmpty)
                  Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: AgUiMarkdownBody(data: block.text!, textColor: textColor, textStyle: textStyle))
                else
                  const SizedBox.shrink()
              else if (widgetRegistry != null)
                Builder(
                  builder: (context) {
                    final props = {
                      ...?block.widgetProps,
                      if (onWidgetSubmit != null) '__onSubmit': onWidgetSubmit,
                      if (onUploadFile != null) '__upload': onUploadFile,
                    };
                    final built = widgetRegistry!.build(context, block.type, props) ?? AgUnknownChoices.fromProps(props) ?? _unknownAsk(block.type, props);
                    if (built == null) return const SizedBox.shrink();
                    return Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: _dimIfDisabled(built, block.type, block.widgetProps));
                  },
                ),
          ],
        ),
      );
    }

    // Widget messages: agent produced an artifact (e.g. BarChart, StatusCard).
    // The widgetType and widgetProps are stored in message.metadata by ChatController.
    final widgetType = message.metadata?['widgetType'] as String?;
    if (widgetType != null && widgetRegistry != null) {
      final rawProps = message.metadata?['widgetProps'];
      final baseProps = rawProps is Map<String, dynamic>
          ? rawProps
          : rawProps is Map
              ? Map<String, dynamic>.from(rawProps)
              : <String, dynamic>{};
      // Inject the submit callback so interactive widgets (QuestionForm, ChoiceCard,
      // ConfirmCard) can send their response back via onHilResponse.
      final props = {
        ...baseProps,
        if (onWidgetSubmit != null) '__onSubmit': onWidgetSubmit,
        if (onUploadFile != null) '__upload': onUploadFile,
      };
      final built = widgetRegistry!.build(context, widgetType, props) ?? AgUnknownChoices.fromProps(props) ?? _unknownAsk(widgetType, props);
      if (built != null) {
        final label = _speakerLabel(context);
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: label == null ? _dimIfDisabled(built, widgetType, baseProps) : Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [label, _dimIfDisabled(built, widgetType, baseProps)]),
        );
      }
    }

    // Assistant messages: plain text / markdown, no box, left-aligned.
    final textStyle = theme.bubbleAgentTextStyle;
    final textColor = textStyle?.color ?? Theme.of(context).colorScheme.onSurface;
    final body = message.text.isNotEmpty ? AgUiMarkdownBody(data: message.text, textColor: textColor, textStyle: textStyle) : const SizedBox.shrink();
    final label = _speakerLabel(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: label == null ? body : Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [label, body]),
    );
  }
}

