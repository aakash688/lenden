// LenDen App Widget Tests

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:lenden_mobile/main.dart';

void main() {
  testWidgets('App initializes and shows auth gate', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const ProviderScope(child: LenDenApp()));

    // Verify that the app loads
    expect(find.byType(MaterialApp), findsOneWidget);
  });

  testWidgets('Auth gate shows loading initially', (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: LenDenApp()));

    // Should show loading or login screen
    // Note: Without Supabase setup, this will show phone input screen or loading
    expect(find.byType(CircularProgressIndicator), findsWidgets);
  });
}
