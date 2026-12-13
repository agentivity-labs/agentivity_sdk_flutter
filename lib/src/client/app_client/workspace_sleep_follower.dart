import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../core/workspace_sleep.dart';
import 'agentivity_client.dart';

/// Follows when a hosted workspace falls asleep, for an app that stays open on it (the Studio, the Desk). It asks every 30
/// seconds, every 10 in the last minutes, and again just after anything the person does ([noteActivity]); asking is not activity,
/// so an open app never keeps the workspace awake. When the time comes it closes [WorkspaceSleepGate] (nothing the app sends by
/// itself then reaches the workspace, which stays asleep) and says it [asleep], until the person wakes it ([wake]).
///
/// A workspace that never stops itself (installed by its owner) is not followed: [sleep] says so, and nothing more is asked.
class WorkspaceSleepFollower extends ChangeNotifier {
  WorkspaceSleepFollower(this._client, {this.onWoken, this.wakeByReload, this.freshFor = const Duration(seconds: 20)}) {
    _client.http.dio.interceptors.add(_activity);
    Future.microtask(_read);
  }

  final AgentivityClient _client;
  late final _activity = SleepActivityInterceptor(noteActivity);

  /// Woken: what the app shows is read again now, and its live streams opened afresh, rather than at their own next turn.
  final void Function()? onWoken;

  /// Where the app is a page: loads it again when the call that wakes the workspace fails (as it sometimes does while the machine
  /// starts); the gateway then waits for the workspace and opens the app.
  final void Function()? wakeByReload;

  static const _every = Duration(seconds: 30);
  static const _everyNearTheEnd = Duration(seconds: 10);
  static const _nearTheEnd = Duration(minutes: 3);

  /// Past the time, a little more before saying it sleeps: the server stops on its own clock, a moment after.
  static const _grace = Duration(seconds: 3);

  /// An answer older than this is not trusted to say it sleeps: asked once more first (a tab in the background, whose timers the
  /// browser slows, or answers that failed, would otherwise show it asleep while an execution holds it).
  final Duration freshFor;

  WorkspaceSleep _sleep = WorkspaceSleep.never;
  bool _asleep = false;
  bool _waking = false;
  bool _wakeFailed = false;

  Timer? _next;
  Timer? _fallsAsleep;
  Timer? _afterActivity;
  DateTime? _answeredAt;
  bool _following = true;
  bool _closed = false;

  /// What the workspace said last of its sleep.
  WorkspaceSleep get sleep => _sleep;

  /// Whether it sleeps now: the app then sends it nothing, any call would wake it.
  bool get asleep => _asleep;

  /// Whether the person is waking it.
  bool get waking => _waking;

  /// Whether the last waking failed.
  bool get wakeFailed => _wakeFailed;

  /// When it falls asleep, if nothing happens till then; null when it never does, or something holds it.
  DateTime? get sleepsAt => _asleep ? null : _sleep.sleepsAt;

  /// The person did something: the time moves; asked again in a moment.
  void noteActivity() {
    if (!_following || _asleep || _closed) return;
    _afterActivity?.cancel();
    _afterActivity = Timer(const Duration(seconds: 1), () => unawaited(_read()));
  }

  /// "Stay awake": the delay starts again from now.
  Future<void> stayAwake() async {
    try {
      _follow(await _client.sleep.stayAwake());
    } on Object {
      unawaited(_read());
    }
  }

  /// "Wake it up": the call wakes the workspace (the gateway starts it), then everything the app sends goes again and the live
  /// streams connect at once; the app stays as it was.
  Future<void> wake() async {
    if (_waking) return;
    _set(waking: true, wakeFailed: false);
    try {
      final sleep = await _client.sleep.wake();
      _sleep = sleep;
      _set(asleep: false, waking: false, wakeFailed: false);
      _client.connection.retryNow();
      onWoken?.call();
      _follow(sleep);
    } on Object {
      final reload = wakeByReload;
      if (reload != null) {
        reload();
        return;
      }
      _set(waking: false, wakeFailed: true);
    }
  }

  Future<void> _read() async {
    _next?.cancel();
    if (!_following || _asleep || _closed) return;
    try {
      _follow(await _client.sleep.read());
    } on Object {
      // Not answered (the network, a restart): what was said last holds, asked again later.
      if (!_closed) _next = Timer(_every, () => unawaited(_read()));
    }
  }

  void _follow(WorkspaceSleep sleep) {
    if (_closed) return;
    _answeredAt = DateTime.now();
    _next?.cancel();
    _fallsAsleep?.cancel();
    _sleep = sleep;
    notifyListeners();
    // A workspace that never stops itself (installed by its owner): nothing to follow.
    if (!sleep.sleeps) {
      _following = false;
      return;
    }
    final at = sleep.sleepsAt;
    final left = at?.difference(DateTime.now());
    _next = Timer(left != null && left <= _nearTheEnd ? _everyNearTheEnd : _every, () => unawaited(_read()));
    if (at != null && left != null) {
      _fallsAsleep = Timer(left.isNegative ? _grace : left + _grace, () => unawaited(_fallAsleep()));
    }
  }

  Future<void> _fallAsleep() async {
    _next?.cancel();
    final answeredAt = _answeredAt;
    if (answeredAt == null || DateTime.now().difference(answeredAt) >= freshFor) {
      // What it said last is old: asked once more. Held or put off since, it is followed again; not answering, it sleeps.
      try {
        final sleep = await _client.sleep.read();
        final at = sleep.sleepsAt;
        if (_closed || _asleep) return;
        if (!sleep.sleeps || at == null || at.isAfter(DateTime.now())) {
          _follow(sleep);
          return;
        }
      } on Object {
        if (_closed || _asleep) return;
      }
    }
    WorkspaceSleepGate.fallAsleep();
    _set(asleep: true, waking: false, wakeFailed: false);
  }

  void _set({bool? asleep, bool? waking, bool? wakeFailed}) {
    _asleep = asleep ?? _asleep;
    _waking = waking ?? _waking;
    _wakeFailed = wakeFailed ?? _wakeFailed;
    if (!_closed) notifyListeners();
  }

  @override
  void dispose() {
    _closed = true;
    _next?.cancel();
    _fallsAsleep?.cancel();
    _afterActivity?.cancel();
    _client.http.dio.interceptors.remove(_activity);
    super.dispose();
  }
}

/// Tells [WorkspaceSleepFollower] of what the person does: any call that is not a read made by the app itself moves the time the
/// workspace falls asleep.
class SleepActivityInterceptor extends Interceptor {
  SleepActivityInterceptor(this.onActivity);

  final void Function() onActivity;

  @override
  void onResponse(Response<dynamic> response, ResponseInterceptorHandler handler) {
    final options = response.requestOptions;
    if (!options.headers.containsKey(WorkspaceSleepGate.backgroundHeader) && !options.path.contains('/hosting/sleep')) onActivity();
    handler.next(response);
  }
}
