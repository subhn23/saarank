import 'package:flutter_test/flutter_test.dart';
import 'package:saarank/main.dart';

void main() {
  testWidgets('start screen shows the app name', (tester) async {
    await tester.pumpWidget(const SaarankApp());
    expect(find.text('Saarank'), findsOneWidget);
    expect(find.text("Your data's essence, offline."), findsOneWidget);
  });
}
