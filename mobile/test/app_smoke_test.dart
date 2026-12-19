import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:origyn_studio/app.dart';
import 'package:origyn_studio/data/mock/mock_store.dart';
import 'package:origyn_studio/state/settings_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('boots into the mock workspace and visits every tab', (tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = SettingsProvider(prefs, MockStore(prefs));

    await tester.pumpWidget(OrigynApp(settings: settings));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Overview'), findsWidgets);

    await tester.tap(find.text('Projects').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);

    final continueButton = find.text('Continue');
    await tester.ensureVisible(continueButton.first);
    await tester.pump();
    await tester.tap(continueButton.first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining(RegExp(r'Step 0\d', caseSensitive: false)), findsWidgets);

    await tester.tap(find.byIcon(Icons.arrow_back_rounded).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    // Let any in-flight scene production settle after leaving the studio.
    await tester.pump(const Duration(seconds: 3));

    await tester.tap(find.text('Characters').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining(RegExp('ready-made characters')), findsOneWidget);

    await tester.tap(find.text('System').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining(RegExp('engine registry', caseSensitive: false)), findsWidgets);

    expect(tester.takeException(), isNull);
  });
}
