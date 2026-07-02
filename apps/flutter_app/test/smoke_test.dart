import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yapping_flutter/main.dart';

void main() {
  testWidgets('app renders home screen with record button', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const YappingApp());
    await tester.pumpAndSettle();

    expect(find.text('Yapping'), findsOneWidget);
    expect(find.byIcon(Icons.mic_none_rounded), findsOneWidget);
    expect(find.byIcon(Icons.tune_rounded), findsOneWidget);
  });

  testWidgets('settings sheet opens', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const YappingApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.tune_rounded));
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Provider'), findsOneWidget);
  });
}
