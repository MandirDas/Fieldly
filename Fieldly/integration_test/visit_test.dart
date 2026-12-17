import 'package:fieldly/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('offline save and automatic recovery', (tester) async {
    Future<void> wait(int ms) async {
      await Future<void>.delayed(Duration(milliseconds: ms));
      await tester.pumpAndSettle();
    }

    Future<void> tap(String label) async {
      await tester.tap(find.text(label).first);
      await wait(650);
    }

    await tester.pumpWidget(const Fieldly());
    await wait(1400);
    debugPrint('FIELDLY_CAPTURE');
    await wait(1800);
    if (find.text('Demo offline').evaluate().isEmpty) {
      await tap('Online');
      await tap('Simulate offline');
    }
    await tap('Log a visit');
    await tester.enterText(find.byType(TextField).first, 'Cedar Grocers');
    await wait(650);
    await tap('Follow-up');
    await tester.enterText(find.byType(TextField).last, 'Call back on Friday.');
    await wait(900);
    await tap('Save visit');
    await wait(2300);
    expect(find.text('Cedar Grocers'), findsWidgets);
    expect(find.text('Pending'), findsAtLeastNWidgets(2));
    await tap('Demo offline');
    await tap('Simulate offline');
    await wait(2000);
    expect(find.text('Synced'), findsAtLeastNWidgets(2));
    expect(find.text('Pending'), findsOneWidget);
    debugPrint('FIELDLY_DONE');
    await wait(1800);
  });
}
