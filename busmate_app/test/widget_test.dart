import 'package:flutter_test/flutter_test.dart';
import 'package:busmate_app/main.dart';

void main() {
  testWidgets('AU GO student app starts successfully', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const BusMateApp());

    expect(find.text('AU GO'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
