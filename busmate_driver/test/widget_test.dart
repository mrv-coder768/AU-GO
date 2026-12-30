import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:busmate_driver/main.dart';

void main() {
  testWidgets('AU GO driver login screen renders', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: DriverLoginScreen()));

    expect(find.text('AU GO DRIVER'), findsOneWidget);
    expect(find.text('Driver Login'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
    expect(find.text('LOGIN'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Driver rejects invalid bus number', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: DriverLoginScreen()));

    await tester.enterText(find.byType(TextField).first, '999');
    await tester.tap(find.text('LOGIN'));
    await tester.pump();

    expect(find.text('Enter a valid assigned bus number.'), findsOneWidget);
  });

  testWidgets('Driver rejects empty password', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: DriverLoginScreen()));

    await tester.enterText(find.byType(TextField).first, '18');
    await tester.tap(find.text('LOGIN'));
    await tester.pump();

    expect(find.text('Enter your password.'), findsOneWidget);
  });

  test('Bus email mapping is correct', () {
    expect(emailForBus('18'), 'bus18@augo.app');
  });

  test('Bus assignment validation is correct', () {
    expect(validBuses.contains('18'), isTrue);
    expect(validBuses.contains('999'), isFalse);
  });
}
