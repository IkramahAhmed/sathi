import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:saathi/features/models/presentation/models_screen.dart';
import 'package:saathi/features/news/data/offline_news.dart';
import 'package:saathi/features/news/presentation/news_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/harness.dart';

Map<String, Object?> _model(String name, double score, {double? before, String? verdict}) => {
  'name': name,
  'score': score,
  'released': '2026-12-21',
  'company': 'Anthropic',
  'previous': before == null ? null : {'name': '$name old', 'score': before, 'released': '2026-09-22'},
  'verdict': verdict,
};

final _body = jsonEncode({
  'items': [
    _model('Opus', 174.7, before: 168.29, verdict: 'better'),
    _model('Astra', 174.66, before: 171.04, verdict: 'same'),
    _model('Drop', 150, before: 160.5, verdict: 'worse'),
    _model('Helium', 166.72),
  ],
});

void main() {
  setUpAll(Harness.setUpAll);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<List<Uri>> pump(WidgetTester tester, MockClientHandler handler) async {
    final opened = <Uri>[];
    await Harness.pump(
      tester,
      home: const ModelsScreen(),
      now: DateTime.utc(2026, 12, 26, 5),
      overrides: [
        newsClientProvider.overrideWithValue(MockClient(handler)),
        openStoryProvider.overrideWithValue((url) async {
          opened.add(url);
          return true;
        }),
      ],
    );
    await Harness.settle(tester);
    return opened;
  }

  testWidgets('shows each model next to the version before it', (tester) async {
    late http.Request seen;
    final opened = await pump(tester, (request) async {
      seen = request;
      return http.Response(_body, 200);
    });
    expect(seen.url, newsServer.replace(path: '/v1/models'));
    expect(find.text('Opus'), findsOneWidget);
    expect(find.text('174.7'), findsNWidgets(2));
    expect(find.text('6.4 better'), findsOneWidget);
    expect(find.text('Before: Opus old, 168.3'), findsOneWidget);
    expect(find.text('About the same'), findsOneWidget);
    expect(find.text('10.5 lower'), findsOneWidget);

    final credit = find.text('Scores by Epoch AI (CC BY 4.0)');
    await tester.scrollUntilVisible(credit, 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('New'), findsOneWidget);
    await tester.tap(credit);
    await tester.pump();
    expect(opened, [scoresSource]);
  });

  testWidgets('offers to try again when offline', (tester) async {
    var online = false;
    await pump(tester, (_) async => online ? http.Response(_body, 200) : throw http.ClientException('offline'));
    expect(find.text('Could not get the scores. Check your internet and try again.'), findsOneWidget);
    online = true;
    await tester.tap(find.text('Try again'));
    await Harness.settle(tester);
    expect(find.text('Opus'), findsOneWidget);
  });

  testWidgets('an unreadable reply is a failure, not a crash', (tester) async {
    await pump(tester, (_) async => http.Response('{"items":[{"name":null}]}', 200));
    expect(find.text('Try again'), findsOneWidget);
  });
}
