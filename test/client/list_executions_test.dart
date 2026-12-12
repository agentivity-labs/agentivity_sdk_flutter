import 'dart:convert';
import 'dart:typed_data';

import 'package:agentivity_sdk/agentivity_sdk.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _Recording implements HttpClientAdapter {
  _Recording(this.body);
  final Object body;
  Uri? asked;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    asked = options.uri;
    return ResponseBody.fromString(
      jsonEncode(body),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('lists the executions of one user of a key, by state and date, a page at a time, and reads who started each', () async {
    final adapter = _Recording({
      'total': 3,
      'skip': 1,
      'take': 1,
      'executions': [
        {
          'executionId': 'e2',
          'entityId': 'trip-team',
          'state': 'paused',
          'startedByKind': 'appUser',
          'startedById': 'app:k1:lea482913',
          'keyId': 'k1',
          'userId': 'lea482913',
          'channels': {'chat': 't2'},
          'questions': 1,
        },
      ],
    });
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.com/'))..httpClientAdapter = adapter;
    final page = await RunsApi(
      AgentivityHttpCore(dio: dio, baseUrl: 'https://api.example.com'),
    ).listExecutions(states: ['active', 'paused'], entityId: 'trip-team', userId: 'lea482913', keyId: 'k1', from: DateTime.utc(2026, 12, 1), skip: 1, take: 1);

    final asked = adapter.asked!;
    expect(asked.path, endsWith('/api/v1/executions'));
    expect(asked.queryParametersAll['state'], ['active', 'paused']);
    expect(asked.queryParameters['entity'], 'trip-team');
    expect(asked.queryParameters['userId'], 'lea482913');
    expect(asked.queryParameters['keyId'], 'k1');
    expect(asked.queryParameters['from'], '2026-12-01T00:00:00.000Z');
    expect(asked.queryParameters['skip'], '1');
    expect(asked.queryParameters['take'], '1');

    expect(page.total, 3);
    expect(page.skip, 1);
    expect(page.take, 1);
    final lea = page.executions.single;
    expect(lea.startedByKind, ExecutionStarterKind.appUser);
    expect(lea.userId, 'lea482913');
    expect(lea.keyId, 'k1');
    expect(lea.channels['chat'], 't2');
    expect(lea.questions, 1);
  });
}
