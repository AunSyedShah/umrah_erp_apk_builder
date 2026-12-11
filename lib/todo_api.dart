import 'dart:convert';

import 'package:http/http.dart' as http;

class Todo {
  const Todo({
    required this.id,
    required this.description,
    required this.priority,
    required this.deadline,
    required this.isCompleted,
  });

  factory Todo.fromJson(Map<String, dynamic> json) => Todo(
    id: json['id'] as String,
    description: json['description'] as String,
    priority: json['priority'] as String,
    deadline: DateTime.fromMillisecondsSinceEpoch(
      (json['deadline'] as int) * 1000,
    ),
    isCompleted: json['is_completed'] as bool,
  );

  final String id;
  final String description;
  final String priority;
  final DateTime deadline;
  final bool isCompleted;
}

class TodoApi {
  TodoApi(this._client);

  static final _endpoint = Uri.https(
    '6b1b868211ecea21e8b71b73.mockapi.io',
    '/todos',
  );
  static const _jsonHeaders = {'Content-Type': 'application/json'};
  static const _timeout = Duration(seconds: 15);

  final http.Client _client;

  Future<List<Todo>> list() async {
    final response = await _client.get(_endpoint).timeout(_timeout);
    _checkStatus(response);
    final records = jsonDecode(utf8.decode(response.bodyBytes)) as List;
    return [
      for (final record in records)
        Todo.fromJson(record as Map<String, dynamic>),
    ];
  }

  Future<Todo> save({
    required String description,
    required String priority,
    required DateTime deadline,
    required bool isCompleted,
    String? id,
  }) async {
    final body = jsonEncode({
      'description': description,
      'priority': priority,
      'deadline': deadline.millisecondsSinceEpoch ~/ 1000,
      'is_completed': isCompleted,
    });
    final request = id == null
        ? _client.post(_endpoint, headers: _jsonHeaders, body: body)
        : _client.put(_item(id), headers: _jsonHeaders, body: body);
    final response = await request.timeout(_timeout);
    _checkStatus(response);
    return Todo.fromJson(
      jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>,
    );
  }

  Future<void> delete(String id) async {
    final response = await _client.delete(_item(id)).timeout(_timeout);
    _checkStatus(response);
  }

  Uri _item(String id) => _endpoint.replace(pathSegments: ['todos', id]);

  void _checkStatus(http.Response response) {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw http.ClientException(
        'Todo API returned HTTP ${response.statusCode}',
        response.request?.url,
      );
    }
  }
}
