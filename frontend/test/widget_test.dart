import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/main.dart';

void main() {
  testWidgets('ResumeAnalyzerApp renders Analyze screen', (tester) async {
    await tester.pumpWidget(const ResumeAnalyzerApp());

    expect(find.text('AI Resume Analyzer'), findsOneWidget);
    expect(find.text('Resume Input'), findsOneWidget);
    expect(find.text('Analyze Resume'), findsOneWidget);
    expect(find.byType(NavigationRail), findsOneWidget);
  });
}
