import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/ui/core/resume_listener.dart';

void main() {
  Widget listener({required VoidCallback onResume, bool shown = true}) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: TickerMode(
        enabled: shown,
        child: ResumeListener(onResume: onResume, child: const Text('Écran')),
      ),
    );
  }

  void returnToApp(WidgetTester tester) {
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  }

  testWidgets('shows its screen', (tester) async {
    await tester.pumpWidget(listener(onResume: () {}));

    expect(find.text('Écran'), findsOneWidget);
  });

  testWidgets('a screen shown for the first time is no return', (
    tester,
  ) async {
    var resumed = 0;

    await tester.pumpWidget(listener(onResume: () => resumed++));

    expect(resumed, 0);
  });

  testWidgets('a screen that opens hidden is no return either', (
    tester,
  ) async {
    var resumed = 0;

    await tester.pumpWidget(listener(onResume: () => resumed++, shown: false));

    expect(resumed, 0);
  });

  testWidgets('calls back each time its screen shows again', (tester) async {
    var resumed = 0;
    Future<void> show({required bool shown}) => tester.pumpWidget(
      listener(onResume: () => resumed++, shown: shown),
    );

    await show(shown: true);
    await show(shown: false);
    expect(resumed, 0);

    await show(shown: true);
    expect(resumed, 1);

    await show(shown: false);
    await show(shown: true);
    expect(resumed, 2);
  });

  testWidgets('a screen hidden from the start calls back once it shows', (
    tester,
  ) async {
    var resumed = 0;

    await tester.pumpWidget(listener(onResume: () => resumed++, shown: false));
    await tester.pumpWidget(listener(onResume: () => resumed++));

    expect(resumed, 1);
  });

  testWidgets('calls back when the app returns', (tester) async {
    var resumed = 0;
    await tester.pumpWidget(listener(onResume: () => resumed++));

    returnToApp(tester);

    expect(resumed, 1);
  });

  testWidgets('stops listening with the screen', (tester) async {
    var resumed = 0;
    await tester.pumpWidget(listener(onResume: () => resumed++));
    await tester.pumpWidget(const SizedBox());

    returnToApp(tester);

    expect(resumed, 0);
  });

  testWidgets('starts and ends its life with the framework', (tester) async {
    final seen = <ObjectEvent>[];
    void track(ObjectEvent event) {
      if (event.object is State<ResumeListener>) seen.add(event);
    }

    FlutterMemoryAllocations.instance.addListener(track);
    addTearDown(() => FlutterMemoryAllocations.instance.removeListener(track));

    await tester.pumpWidget(listener(onResume: () {}));
    await tester.pumpWidget(const SizedBox());

    expect(seen.map((event) => event.runtimeType), [
      ObjectCreated,
      ObjectDisposed,
    ]);
  });
}
