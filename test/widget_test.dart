import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:umrah_erp/main.dart';

void main() {
  testWidgets(
    'Loads, creates, edits, completes and deletes tasks through HTTP',
    (tester) async {
      final records = {
        '1': <String, Object>{
          'id': '1',
          'description': 'From the server',
          'priority': 'High',
          'deadline': 1796966064,
          'is_completed': false,
        },
      };
      final requests = <String>[];
      final client = MockClient((request) async {
        expect(request.url.host, '6b1b868211ecea21e8b71b73.mockapi.io');
        requests.add('${request.method} ${request.url.path}');
        switch (request.method) {
          case 'GET':
            return _json(records.values.toList());
          case 'POST':
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            expect(body['deadline'], isA<int>());
            expect(
              body.keys,
              unorderedEquals([
                'description',
                'priority',
                'deadline',
                'is_completed',
              ]),
            );
            expect(body['description'], 'Buy groceries');
            expect(body['priority'], 'Medium');
            expect(body['is_completed'], isFalse);
            records['2'] = {...body.cast<String, Object>(), 'id': '2'};
            return _json(records['2'], statusCode: 201);
          case 'PUT':
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            expect(body['deadline'], records['2']!['deadline']);
            records['2'] = {...body.cast<String, Object>(), 'id': '2'};
            return _json(records['2']);
          case 'DELETE':
            records.remove('2');
            return http.Response('', 204);
        }
        fail('Unexpected method ${request.method}');
      });
      addTearDown(client.close);
      await tester.pumpWidget(TodoApp(client: client));
      await tester.pumpAndSettle();
      expect(find.text('From the server'), findsOneWidget);

      await tester.tap(find.text('Add task'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField).at(0),
        '  Buy groceries  ',
      );
      await _choosePriority(tester, 'Medium');
      await tester.tap(find.text('Save task'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Task actions for Buy groceries'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField).at(0),
        'Buy vegetables',
      );
      await _choosePriority(tester, 'High');
      await tester.tap(find.text('Save task'));
      await tester.pumpAndSettle();
      expect(records['2']!['description'], 'Buy vegetables');
      expect(records['2']!['priority'], 'High');

      await tester.tap(find.text('Buy vegetables'));
      await tester.pumpAndSettle();
      expect(records['2']!['is_completed'], isTrue);
      expect(find.text('1 of 2 tasks done'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilterChip, 'Completed'));
      await tester.pumpAndSettle();
      expect(find.text('From the server'), findsNothing);

      await tester.tap(find.byTooltip('Task actions for Buy vegetables'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(find.text('No completed tasks yet.'), findsOneWidget);

      await tester.tap(find.byTooltip('Refresh tasks'));
      await tester.pumpAndSettle();
      expect(requests, [
        'GET /todos',
        'POST /todos',
        'PUT /todos/2',
        'PUT /todos/2',
        'DELETE /todos/2',
        'GET /todos',
      ]);
    },
  );

  testWidgets('Retries loading and keeps the form after a failed save', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    var loadAttempts = 0;
    final client = MockClient((request) async {
      if (request.method == 'GET' && ++loadAttempts == 2) return _json([]);
      return http.Response('Service unavailable', 503);
    });
    addTearDown(client.close);
    await tester.pumpWidget(TodoApp(client: client));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Retry loading tasks'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add task'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save task'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a description'), findsOneWidget);

    await tester.enterText(
      find.byType(TextFormField).at(0),
      'Pick up a parcel',
    );
    await _choosePriority(tester, 'Low');
    await tester.tap(find.text('Save task'));
    await tester.pumpAndSettle();

    expect(find.text('Could not save this task. Try again.'), findsOneWidget);
    expect(find.text('Pick up a parcel'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _choosePriority(WidgetTester tester, String label) async {
  await tester.tap(
    find.byWidgetPredicate((widget) => widget is DropdownButtonFormField),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

http.Response _json(Object? value, {int statusCode = 200}) => http.Response(
  jsonEncode(value),
  statusCode,
  headers: {'content-type': 'application/json; charset=utf-8'},
);
