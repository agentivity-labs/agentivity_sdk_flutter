
import '../domain/typed_value.dart';
import 'package:dio/dio.dart';

import '../../core/api_contract.dart';
import '../../core/http_core.dart';
import '../domain/entity_models.dart';
import '../domain/execution_status_models.dart';
import '../domain/execution_list_models.dart';
import '../../core/streaming_request.dart';

/// Execution lifecycle endpoints: start, questions to a person, and SSE streams.
///
/// Part of the lightweight [AgentivityClient].
class RunsApi {
  RunsApi(this._c);
  final AgentivityHttpCore _c;

  // ---------------------------------------------------------------------------
  // Unified execution start — POST /api/v1/executions
  // ---------------------------------------------------------------------------

  Future<SessionStartedResponse> startExecution({
    required String entityId,
    required String input,
    String? executionId,
    bool enableHil = false,
    int? maxAgentIterations,
    /// Images attached to this turn, sent as they are (`{'base64Data': ..., 'mimeType': ...}`): kept as files of the execution.
    List<Map<String, String>>? images,
    /// Files sent with this turn, by their id (as `client.files.upload` gives them), 20 at most: the photos of a conversation, a
    /// PDF. An agent is given them numbered and named, every member of a team too, a workflow in its file input.
    List<String>? files,
    /// Values sent with this turn, each with its type (a photo, a number…): an agent is given them as they are, every member of a
    /// team too.
    TypedValues? values,
    /// The fields of its VibeApp Context (see [VibeAppContext]): what the application knows and it reads as `{{vibeapp.<field>}}`
    /// (a client id), never written in the conversation. Given again, a field takes its new value. A field it does not read is
    /// refused (`vibeapp_unknown_field`), one of another type too (`vibeapp_wrong_type`).
    TypedValues? vibeApp,
    /// Tried without its application (the Studio, the Desk): each needed field of its VibeApp Context that is not given takes the
    /// demo value its setting says. An application gives its own values and leaves this false.
    bool vibeAppDemo = false,
  }) async {
    final normalizedEntityId = _c.requireNormalizedId(entityId, label: 'Entity id');
    final body = <String, dynamic>{
      'entityId': normalizedEntityId,
      'input': input,
      'executionId': executionId?.trim().isEmpty ?? true ? null : executionId!.trim(),
      'enableHil': enableHil,
      if (maxAgentIterations != null) 'maxAgentIterations': maxAgentIterations,
      if (images != null && images.isNotEmpty) 'images': images,
      if (files != null && files.isNotEmpty) 'files': files,
      if (values != null && values.isNotEmpty) 'values': values.toJson(),
      if (vibeApp != null && vibeApp.isNotEmpty) 'vibeApp': vibeApp.toJson(),
      if (vibeAppDemo) 'vibeAppDemo': true,
    };
    final response = await _c.post<Map<String, dynamic>>(
      AgentivityHttpCore.v1('/executions'),
      data: body,
      options: Options(receiveTimeout: AgentivityHttpCore.wakeWait),
    );
    return SessionStartedResponse.fromJson(response.data ?? const <String, dynamic>{});
  }

  // ---------------------------------------------------------------------------
  // Execution lifecycle — GET/POST /api/v1/executions/{executionId}
  // ---------------------------------------------------------------------------

  Future<void> cancelExecution(String executionId) async {
    await _c.post<void>(AgentivityHttpCore.v1('/executions/$executionId/cancel'));
  }

  /// Closes a conversation, on purpose: from then on a message in it is refused (`execution_ended`).
  Future<void> closeExecution(String executionId) async {
    await _c.post<void>(AgentivityHttpCore.v1('/executions/$executionId/close'));
  }

  /// Gives the execution [executionId] fields of its VibeApp Context, without a message (one known once it goes on: a client
  /// just made). Given again, a field takes its new value. PUT /api/v1/executions/{executionId}/vibeapp.
  Future<void> setVibeApp(String executionId, TypedValues fields) async {
    final normalized = _c.requireNormalizedId(executionId, label: 'Execution id');
    await _c.put<void>(AgentivityHttpCore.v1('/executions/$normalized/vibeapp'), data: fields.toJson());
  }

  Future<void> pauseExecution(String executionId) async {
    await _c.post<void>(AgentivityHttpCore.v1('/executions/$executionId/pause'));
  }

  Future<void> unpauseExecution(String executionId) async {
    await _c.post<void>(AgentivityHttpCore.v1('/executions/$executionId/unpause'));
  }


  // ---------------------------------------------------------------------------
  // Questions of an execution — GET /api/v1/executions/{executionId}/hil/pending
  //                             POST /api/v1/executions/{executionId}/respond
  // ---------------------------------------------------------------------------

  Future<HilPendingResponse> fetchPendingHil(String executionId) async {
    final normalized = _c.requireNormalizedId(executionId, label: 'Execution id');
    final response = await _c.get<Map<String, dynamic>>(
      AgentivityHttpCore.v1('/executions/$normalized/hil/pending'),
    );
    return HilPendingResponse.fromJson(response.data ?? const <String, dynamic>{});
  }

  /// Answers the question [requestId] of the execution [executionId], whatever the channel it was asked through
  /// (chat, form, widget…). Several questions can wait at once: the one answered is named, and the platform takes up
  /// again the run that asked it. The answer is kept in the conversation the question was asked in; [source] is
  /// `'widget'` when a widget gave it (the widget shows the answer itself, so the chat does not show it again).
  /// [values] are the values of the answer, each with its type (a photo, a number…): the step that asked is given them as they
  /// are; [response] then only says them, and may be empty.
  Future<HilRespondResult> submitHilResponse({
    required String executionId,
    required String requestId,
    required String response,
    String? source,
    /// For an approval answered in one click: `approved` or `rejected`.
    String? outcome,
    TypedValues? values,
  }) async {
    final normalizedExecution = _c.requireNormalizedId(executionId, label: 'Execution id');
    final normalizedRequest = _c.requireNormalizedId(requestId, label: 'Request id');
    final result = await _c.post<Map<String, dynamic>>(
      AgentivityHttpCore.v1('/executions/$normalizedExecution/respond'),
      data: <String, dynamic>{
        'requestId': normalizedRequest,
        if (response.trim().isNotEmpty) 'response': response,
        if (source != null) 'source': source,
        if (outcome != null) 'outcome': outcome,
        if (values != null && values.isNotEmpty) 'values': values.toJson(),
      },
    );
    return HilRespondResult.fromJson(result.data ?? const <String, dynamic>{});
  }

  // ---------------------------------------------------------------------------
  // Unified run status — GET /api/v1/runs/{runId}
  // ---------------------------------------------------------------------------
  // Unified run status — GET /api/v1/runs/{runId}
  // ---------------------------------------------------------------------------

  Future<AgentRunStatusResponse> fetchRun(String runId) async {
    final normalizedRunId = _c.requireNormalizedId(runId, label: 'Run id');
    final response = await _c.get<Map<String, dynamic>>(
      AgentivityHttpCore.v1('/runs/$normalizedRunId'),
    );
    return AgentRunStatusResponse.fromJson(response.data ?? const <String, dynamic>{});
  }

  // ---------------------------------------------------------------------------
  // Executions, filtered — GET /api/v1/executions?state=&entity=&userId=&keyId=&from=&to=&skip=&take=
  // ---------------------------------------------------------------------------

  /// The executions the caller may see, newest first, a page at a time: by state, by agent/team/workflow ([entityId]), by the user
  /// of a key who started them ([userId], with [keyId]), by when they were started ([from] included, [to] excluded). Each says who
  /// started it, the question it waits on and its conversations (`channels['chat']`). A user of a key only ever sees their own.
  Future<ExecutionPage> listExecutions({
    List<String>? states,
    String? entityId,
    String? userId,
    String? keyId,
    DateTime? from,
    DateTime? to,
    int? skip,
    int? take,
  }) async {
    String? trimmed(String? v) => v != null && v.trim().isNotEmpty ? v.trim() : null;
    final query = <String, dynamic>{
      if (states != null && states.isNotEmpty) 'state': states,
      if (trimmed(entityId) != null) 'entity': trimmed(entityId),
      if (trimmed(userId) != null) 'userId': trimmed(userId),
      if (trimmed(keyId) != null) 'keyId': trimmed(keyId),
      if (from != null) 'from': from.toUtc().toIso8601String(),
      if (to != null) 'to': to.toUtc().toIso8601String(),
      if (skip != null) 'skip': skip,
      if (take != null) 'take': take,
    };
    final response = await _c.get<Map<String, dynamic>>(
      AgentivityHttpCore.v1('/executions'),
      queryParameters: query,
      options: Options(listFormat: ListFormat.multi),
    );
    return ExecutionPage.fromJson(response.data ?? const <String, dynamic>{});
  }

  // ---------------------------------------------------------------------------
  // Executions by entity — GET /api/v1/executions?entityId={id}
  //
  // For standalone agents, RunId == ExecutionId (EPIC-execution-centric-api,
  // Story 1), so a multiturn conversation collapses into a single entry here.
  // ---------------------------------------------------------------------------

  Future<List<AgentRunStatusResponse>> fetchRunsByEntityId(String entityId) async {
    final normalizedId = _c.requireNormalizedId(entityId, label: 'Entity id');
    final response = await _c.get<Map<String, dynamic>>(
      AgentivityHttpCore.v1('/executions'),
      queryParameters: {'entityId': normalizedId},
    );
    final data = response.data ?? const <String, dynamic>{};
    final items = data['executions'] as List<dynamic>? ?? const [];
    return items.whereType<Object>().map((e) {
      final map = e is Map<String, dynamic> ? e : Map<String, dynamic>.from(e as Map);
      // executionId doubles as runId for the unified AgentRunStatusResponse shape.
      return AgentRunStatusResponse.fromJson({...map, 'runId': map['executionId']});
    }).toList(growable: false);
  }

  // ---------------------------------------------------------------------------
  // Execution record — GET /api/v1/executions/{executionId}
  // Returns channels (channelType → threadId) and execution metadata.
  // ---------------------------------------------------------------------------

  Future<ExecutionRecord?> fetchExecution(String executionId) async {
    final normalized = _c.requireNormalizedId(executionId, label: 'Execution id');
    try {
      final response = await _c.get<Map<String, dynamic>>(
        AgentivityHttpCore.v1('/executions/$normalized'),
      );
      final data = response.data;
      if (data == null) return null;
      return ExecutionRecord.fromJson(data);
    } catch (_) {
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // Live step statuses — GET /api/v1/executions/{executionId}/progress
  // The authoritative per-step state (workflow nodes, team members) of any execution: valid on a fresh run, after a reconnect
  // and when reopening an old execution — unlike stream events, which are not replayed.
  // ---------------------------------------------------------------------------

  Future<ExecutionStatuses?> fetchExecutionStatuses(String executionId) async {
    final normalized = _c.requireNormalizedId(executionId, label: 'Execution id');
    try {
      final response = await _c.get<Map<String, dynamic>>(
        AgentivityHttpCore.v1('/executions/$normalized/progress'),
        dataBody: true,
      );
      final data = response.data;
      if (data == null) return null;
      return ExecutionStatuses.fromJson(data);
    } on ApiException catch (error) {
      final status = error.payload.httpStatus;
      return status == 401 || status == 403 ? const ExecutionStatuses.refused() : null;
    } catch (_) {
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // Unified cancel — POST /api/v1/runs/{runId}/cancel
  // ---------------------------------------------------------------------------

  Future<void> cancelRun(String runId) async {
    final normalizedRunId = _c.requireNormalizedId(runId, label: 'Run id');
    await _c.post<dynamic>(AgentivityHttpCore.v1('/runs/$normalizedRunId/cancel'));
  }

  // ---------------------------------------------------------------------------
  // SSE stream
  // ---------------------------------------------------------------------------

  Future<ResponseBody> openEventStream(
    String path, {
    String? lastEventId,
    CancelToken? cancelToken,
  }) async {
    final headers = <String, dynamic>{
      Headers.acceptHeader: 'text/event-stream',
      'Cache-Control': 'no-cache',
    };
    final normalizedLastEventId = lastEventId?.trim();
    if (normalizedLastEventId != null && normalizedLastEventId.isNotEmpty) {
      headers['Last-Event-ID'] = normalizedLastEventId;
    }

    return openStreamingRequest(_c.dio, 'GET', path, headers: headers, cancelToken: cancelToken);
  }
}
