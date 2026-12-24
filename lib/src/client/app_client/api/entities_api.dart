import '../../core/http_core.dart';
import '../domain/agent_models.dart';
import '../domain/entity_models.dart';
import '../domain/faces_models.dart';
import '../domain/team_definition_models.dart';
import '../domain/vibeapp_context_models.dart';
import '../domain/team_folder_models.dart';
import '../domain/workflow_graph_models.dart';
import '../domain/workflow_models.dart';

/// Discovery endpoints for agents, teams, and workflows.
///
/// Part of the lightweight [AgentivityClient] — no write operations.
class EntitiesApi {
  EntitiesApi(this._c);
  final AgentivityHttpCore _c;

  // ---------------------------------------------------------------------------
  // Entity catalog
  // GET /api/v1/entities?kind=agent|team|WorkflowEntity
  // ---------------------------------------------------------------------------

  /// Who works in an agent or a team ([entityId]): how many agents, and each one's name in the team, line and portrait, the
  /// one who leads first. GET /api/v1/faces/{entityId}. The portraits are plain images, kept by the browser.
  Future<AgentivityFaces> fetchFaces(String entityId) async {
    final response = await _c.get<Map<String, dynamic>>(AgentivityHttpCore.v1('/faces/${Uri.encodeComponent(entityId)}'));
    final data = response.data;
    return data == null ? AgentivityFaces.none : AgentivityFaces.fromJson(data, baseUrl: _c.dio.options.baseUrl);
  }

  /// The VibeApp Context of an agent, a team or a workflow ([entityId]): the fields its application gives it, beside its messages
  /// (see [VibeAppContext]). GET /api/v1/vibeapp-context/{entityId}.
  Future<VibeAppContext> fetchVibeAppContext(String entityId) async {
    final normalized = _c.requireNormalizedId(entityId, label: 'Entity id');
    final response = await _c.get<Map<String, dynamic>>(AgentivityHttpCore.v1('/vibeapp-context/$normalized'));
    final data = response.data;
    return data == null ? VibeAppContext.none : VibeAppContext.fromJson(data);
  }

  /// [tag]: only those with this tag (`solution` for the Solutions), whatever its case.
  Future<List<EntityUnit>> fetchEntities({String? kind, String? tag}) async {
    final queryParameters = <String, dynamic>{
      if (kind != null && kind.trim().isNotEmpty) 'kind': kind.trim(),
      if (tag != null && tag.trim().isNotEmpty) 'tag': tag.trim(),
    };
    final response = await _c.get<List<dynamic>>(
      AgentivityHttpCore.v1('/entities'),
      queryParameters: queryParameters.isEmpty ? null : queryParameters,
    );
    final data = response.data ?? const <dynamic>[];
    return data.whereType<Object>().map((e) {
      final map = e is Map<String, dynamic> ? e : Map<String, dynamic>.from(e as Map);
      return EntityUnit.fromJson(map);
    }).toList(growable: false);
  }

  // ---------------------------------------------------------------------------
  // Agentic browse (read-only discovery)
  // GET /api/v1/library/browse
  // ---------------------------------------------------------------------------

  Future<AgenticBrowseLevel> fetchAgenticBrowseLevel({String? folderId}) async {
    final normalizedFolderId = _c.normalizeNullableId(folderId);
    final response = await _c.get<Map<String, dynamic>>(
      AgentivityHttpCore.v1('/library/browse'),
      queryParameters: <String, dynamic>{
        if (normalizedFolderId != null) 'folderId': normalizedFolderId,
      },
    );
    final payload = response.data ?? const <String, dynamic>{};
    final currentPayload = payload['current'];
    final foldersPayload = payload['folders'];
    final itemsPayload = payload['items'];

    final current = currentPayload is Map<String, dynamic>
        ? AgenticBrowseCurrent.fromJson(currentPayload)
        : currentPayload is Map
            ? AgenticBrowseCurrent.fromJson(Map<String, dynamic>.from(currentPayload))
            : const AgenticBrowseCurrent(folderId: null, name: null, isRoot: true);

    AgenticFolder folderFromJson(Object? e) {
      final raw = e is Map<String, dynamic> ? e : Map<String, dynamic>.from(e as Map);
      return AgenticFolder.fromJson(raw);
    }

    final folders = (foldersPayload is List ? foldersPayload : const <dynamic>[]).whereType<Object>().map(folderFromJson).toList(growable: false);

    final items = (itemsPayload is List ? itemsPayload : const <dynamic>[])
        .whereType<Object>()
        .map((e) => CatalogBrowseItem.fromJson(
              e is Map<String, dynamic> ? e : Map<String, dynamic>.from(e as Map),
            ))
        .toList(growable: false);

    return AgenticBrowseLevel(current: current, folders: folders, items: items);
  }

  // ---------------------------------------------------------------------------
  // Library search, in every folder
  // GET /api/v1/library/search?q=
  // ---------------------------------------------------------------------------

  /// The agents, teams and workflows whose name, description or id holds [query], wherever they are, each with the
  /// folders it is in (`Showcase / Media Content Creator`; empty at the top).
  Future<List<({CatalogBrowseItem item, String path})>> searchLibrary(String query) async {
    final response = await _c.get<Map<String, dynamic>>(
      AgentivityHttpCore.v1('/library/search'),
      queryParameters: <String, dynamic>{'q': query},
    );
    final itemsPayload = (response.data ?? const <String, dynamic>{})['items'];
    return (itemsPayload is List ? itemsPayload : const <dynamic>[]).whereType<Map>().map((e) {
      final map = Map<String, dynamic>.from(e);
      return (item: CatalogBrowseItem.fromJson(map), path: map['path']?.toString() ?? '');
    }).toList(growable: false);
  }

  // ---------------------------------------------------------------------------
  // Direct listing endpoints
  // ---------------------------------------------------------------------------

  Future<List<AgentSummary>> fetchAgentsList({String? folderId}) async {
    final response = await _c.get<dynamic>(
      AgentivityHttpCore.v1('/agentic/agents'),
      queryParameters: folderId != null ? <String, dynamic>{'folderId': folderId.trim()} : null,
    );
    final raw = response.data;
    final items = raw is List ? raw : (raw is Map ? raw['items'] as List<dynamic>? ?? const <dynamic>[] : const <dynamic>[]);
    return items
        .whereType<Object>()
        .map((e) => AgentSummary.fromJson(
              e is Map<String, dynamic> ? e : Map<String, dynamic>.from(e as Map),
            ))
        .toList(growable: false);
  }

  Future<List<Team>> fetchTeamsList({String? folderId}) async {
    final response = await _c.get<dynamic>(
      AgentivityHttpCore.v1('/agentic/teams'),
      queryParameters: folderId != null ? <String, dynamic>{'folderId': folderId.trim()} : null,
    );
    final raw = response.data;
    final items = raw is List ? raw : (raw is Map ? raw['items'] as List<dynamic>? ?? const <dynamic>[] : const <dynamic>[]);
    return items
        .whereType<Object>()
        .map((e) => Team.fromJson(
              e is Map<String, dynamic> ? e : Map<String, dynamic>.from(e as Map),
            ))
        .toList(growable: false);
  }

  /// A team's saved definition — members (with the icon and group set in the team editor), connections and manager.
  /// GET /api/v1/agentic/teams/{teamId}
  Future<TeamStructure> fetchTeam(String teamId) async {
    final response = await _c.get<Map<String, dynamic>>(
      AgentivityHttpCore.v1('/agentic/teams/${teamId.trim()}'),
    );
    return TeamStructure.fromJson(response.data ?? const <String, dynamic>{}, baseUrl: _c.dio.options.baseUrl);
  }

  Future<List<WorkflowEntity>> fetchWorkflows() async {
    final response = await _c.get<List<dynamic>>(AgentivityHttpCore.v1('/workflows'));
    final data = response.data ?? const <dynamic>[];
    final result = <WorkflowEntity>[];
    for (final item in data) {
      if (item is Map<String, dynamic>) {
        result.add(WorkflowEntity.fromJson(item));
      } else if (item is Map) {
        result.add(WorkflowEntity.fromJson(Map<String, dynamic>.from(item)));
      }
    }
    return result;
  }

  Future<WorkflowEntity> fetchWorkflow(String id) async {
    final response = await _c.get<Map<String, dynamic>>(AgentivityHttpCore.v1('/workflows/$id'));
    final data = response.data ?? const <String, dynamic>{};
    return WorkflowEntity.fromJson(data, fallbackId: id);
  }

  /// The same workflow definition as [fetchWorkflow], narrowed instead to a flow diagram's worth
  /// of structure (nodes + the execution-flow edges between them). Powers [AgUiWorkflowGraph].
  Future<WorkflowGraphStructure> fetchWorkflowGraph(String id) async {
    final response = await _c.get<Map<String, dynamic>>(AgentivityHttpCore.v1('/workflows/$id'));
    return WorkflowGraphStructure.fromJson(response.data ?? const <String, dynamic>{});
  }
}
