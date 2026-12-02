import 'package:flutter_test/flutter_test.dart';
import 'package:guidepath/app.dart';

void main() {
  testWidgets('shows login screen after splash', (WidgetTester tester) async {
    await tester.pumpWidget(const GuidePathApp());
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Login'), findsWidgets);
  });
}
