import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../core/connection_monitor.dart';
import '../core/http_core.dart';
import 'api/entities_api.dart';
import 'api/runs_api.dart';
import 'api/conversations_api.dart';
import 'api/agentic_folders_api.dart';
import 'api/data_tables_api.dart';
import 'api/icons_api.dart';
import 'api/uploads_api.dart';
import 'api/files_api.dart';
import '../extras/api/chat_context_api.dart';
import '../extras/api/ag_ui_bundles_api.dart';
import '../extras/api/svg_icons_api.dart';
import 'api/voice_api.dart';
import 'api/account_api.dart';
import 'api/helpdesk_api.dart';
import 'api/support_api.dart';
import 'api/spaces_api.dart';
import 'api/workspace_sleep_api.dart';
import 'api/keys_api.dart';
import '../core/user_tokens.dart';

export '../core/connection_monitor.dart';
export '../core/http_core.dart';
export 'api/entities_api.dart';
export 'api/runs_api.dart';
export 'api/conversations_api.dart';
export 'api/agentic_folders_api.dart';
export 'api/data_tables_api.dart';
export 'api/icons_api.dart';
export 'api/workspace_sleep_api.dart';
export 'workspace_sleep_follower.dart';

/// Lightweight Agentivity client intended for publication on pub.dev.
///
/// Covers discovery, run lifecycle, HIL, and conversation history — everything
/// needed to build an agentive application on top of an Agentivity backend
/// without depending on Studio-only management features.
///
/// ## Usage
/// ```dart
/// final client = AgentivityClient(baseUrl: 'https://my-backend.example.com');
/// // An instance that asks to sign in: the key a person made for this program, in the Studio (Settings, API keys).
/// final signedIn = AgentivityClient(baseUrl: 'https://my-instance.example.com', apiKey: const String.fromEnvironment('AGENTIVITY_API_KEY'));
/// final entities = await client.entities.fetchEntities(kind: 'agent');
/// final run = await client.runs.startRun(entityId: entities.first.id, input: 'Hello');
/// ```
class AgentivityClient {
  /// [apiKey]: on an instance that asks to sign in, the key a person made for this program (`agv_…`). Never put a key in an app
  /// that runs on people's devices or in a web page: anyone could read it there.
  /// [workspaceStartWait]: how long a read waits for a hosted workspace that wakes up (two minutes unless said).
  AgentivityClient({Dio? dio, required String baseUrl, String? apiKey, Duration workspaceStartWait = const Duration(minutes: 2)})
      : this._(dio, baseUrl, apiKey, ConnectionMonitor(), workspaceStartWait);

  AgentivityClient._(Dio? dio, String baseUrl, String? apiKey, this.connection, Duration workspaceStartWait)
      : _http = AgentivityHttpCore(dio: dio, baseUrl: baseUrl, apiKey: apiKey, monitor: connection, workspaceStartWait: workspaceStartWait) {
    connection.probe = _http.probe;
    entities = EntitiesApi(_http);
    runs = RunsApi(_http);
    conversations = ConversationsApi(_http);
    agenticFolders = AgenticFoldersApi(_http);
    dataTables = DataTablesApi(_http);
    icons = IconsApi(_http);
    sleep = WorkspaceSleepApi(_http);
    keys = KeysApi(_http);
    uploads = UploadsApi(_http);
    files = FilesApi(_http);
    chat = ChatContextApi(_http);
    agUiBundles = AgUiBundlesApi(_http);
    svgIcons = SvgIconsApi(_http);
    voice = VoiceApi(_http);
    account = AccountApi(_http);
    support = SupportApi(_http);
    helpdesk = HelpdeskApi(_http);
    spaces = SpacesApi(_http);
  }

  /// Speaks for a user of an API key: each of them has their own conversations. Your server gets their token (with the key,
  /// never from an app on people's devices); [renew] asks it for the next one, which the client does a minute before the end and
  /// when one is refused. Without a token yet, [renew] is asked for one at the first request. `null` and no [renew]: no user.
  void setUserToken(UserToken? token, {RenewUserToken? renew}) => _http.userTokens.set(token, renew);

  final AgentivityHttpCore _http;

  /// Whether the server can be reached, and when the next attempt is — what [AgUiConnectionNotice] shows.
  final ConnectionMonitor connection;

  /// Since when a call waits for its answer, or null — what [AgUiWaitNotice] shows: a hosted workspace that wakes up takes most of
  /// a minute to answer its first calls.
  ValueListenable<DateTime?> get waiting => _http.slow;

  /// Exposes the underlying HTTP core for Studio sub-classes to initialize
  /// their additional [*Api] components using the same transport.
  AgentivityHttpCore get http => _http;

  /// Entity discovery: list and browse agents, teams, and workflows.
  late final EntitiesApi entities;

  /// The catalog of icons a user can choose from (any icon picker reads it).
  late final IconsApi icons;

  /// Run lifecycle: start runs, manage HIL, send interactions, open SSE streams.
  late final RunsApi runs;

  /// Conversation history: execution threads and messages.
  late final ConversationsApi conversations;

  /// Agentic folder management: create, rename, move, and delete folders.
  late final AgenticFoldersApi agenticFolders;

  /// Shared Data Table rows — read what a Team's workflow wrote, or write back
  /// where the app owns the data. Schema/folders/versions are Studio-only.
  late final DataTablesApi dataTables;

  /// The users of an API key: people of the workspace sign in through it, a demo keeps its visitor (see also [setUserToken]).
  late final KeysApi keys;

  /// File uploads: hand a run a document (a CV, a contract…) it can read later by id. Every app has it, so an interaction that
  /// asks for a file (a `SourceInput`) takes one with nothing to wire.
  late final UploadsApi uploads;

  /// The files of the workspace: upload several at once, read one back, a link that opens one for a time.
  late final FilesApi files;

  /// AG-UI chat channel: open a streaming run against a chat context/thread.
  late final ChatContextApi chat;

  /// AG-UI widget bundle discovery — for apps that render generative UI.
  late final AgUiBundlesApi agUiBundles;

  /// Icon assets (node icons, brand icons, embedded icons) as SVG.
  late final SvgIconsApi svgIcons;

  /// Server-side voice transcription for chat dictation.
  late final VoiceApi voice;

  /// Signing in as a person: who is signed in, signing in and out, an invitation, a new password, a new address.
  late final AccountApi account;

  /// The support of Agentivity, for the person signed in on a hosted workspace.
  late final SupportApi support;

  /// The help desk of the workspace: what the people of the Desk ask, and how its agents answer.
  late final HelpdeskApi helpdesk;

  /// The spaces the person is in, and the one they work in (the same choice for the Studio and the Desk).
  late final SpacesApi spaces;

  /// The sleep of a hosted workspace: when it sleeps, keep it awake, wake it (with [WorkspaceSleepGate]).
  late final WorkspaceSleepApi sleep;
}
