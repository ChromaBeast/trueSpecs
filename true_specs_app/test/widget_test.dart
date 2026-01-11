import 'package:flutter_test/flutter_test.dart';
import 'package:true_specs_app/main.dart';

void main() {
  testWidgets('True-Specs app smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const TrueSpecsApp());

    // Verify app title is displayed
    expect(find.text('True-Specs'), findsOneWidget);
  });
}
