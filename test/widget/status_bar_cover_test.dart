import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medibook/features/home/presentation/widgets/status_bar_cover.dart';

double _coverOpacity(WidgetTester tester) => tester
    .widget<AnimatedOpacity>(find.byKey(const ValueKey('status_bar_cover')))
    .opacity;

void main() {
  testWidgets('cuộn xuống thì che thanh trạng thái, cuộn về đầu thì bỏ che', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(padding: EdgeInsets.only(top: 24)),
          child: Scaffold(
            body: StatusBarCover(
              child: ListView(
                children: [
                  for (var i = 0; i < 40; i++)
                    SizedBox(height: 60, child: Text('$i')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    expect(_coverOpacity(tester), 0);

    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(_coverOpacity(tester), 1);

    await tester.drag(find.byType(ListView), const Offset(0, 600));
    await tester.pumpAndSettle();
    expect(_coverOpacity(tester), 0);
  });
}
