import 'package:flutter_test/flutter_test.dart';
import 'package:attendance_app/main.dart';

void main() {
  testWidgets('App renders', (WidgetTester tester) async {
    await tester.pumpWidget(const AttendanceApp());
    expect(find.text('출석 체크'), findsOneWidget);
  });
}
