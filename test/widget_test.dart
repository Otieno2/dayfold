import 'package:dayfold/app/dayfold_app.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'renders the Dayfold foundation screen',
    (WidgetTester tester) async {
      await tester.pumpWidget(const DayfoldApp());

      expect(find.text('Dayfold'), findsOneWidget);
      expect(find.text('A quiet place for your thoughts.'), findsOneWidget);
      expect(find.text('Your thoughts belong to you.'), findsOneWidget);
    },
  );
}
