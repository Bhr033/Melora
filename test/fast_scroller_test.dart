import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotifin/features/common/fast_scroller.dart';

void main() {
  testWidgets('dragging the handle reaches the bottom and the top', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FastScroller(
            child: ListView.builder(
              itemCount: 300,
              itemBuilder: (context, index) =>
                  SizedBox(height: 60, child: Text('Song $index')),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -200));
    await tester.pump();

    await tester.drag(
      find.byKey(FastScroller.handleKey),
      const Offset(0, 2000),
    );
    await tester.pump();
    expect(find.text('Song 299'), findsOneWidget);

    await tester.drag(
      find.byKey(FastScroller.handleKey),
      const Offset(0, -2000),
    );
    await tester.pump();
    expect(find.text('Song 0'), findsOneWidget);

    await tester.pump(const Duration(seconds: 4));
    expect(find.byKey(FastScroller.handleKey), findsNothing);
  });
}
