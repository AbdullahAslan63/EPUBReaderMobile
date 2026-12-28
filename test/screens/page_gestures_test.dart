import 'package:epub_kutuphanesi/screens/reader/page_gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<String> events;
  late bool onLink;

  setUp(() {
    events = [];
    onLink = false;
  });

  Future<void> pump(WidgetTester tester, {bool turnsPages = true}) =>
      tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: PageGestures(
            page: const EdgeInsets.all(20),
            fontSize: 20,
            turnsPages: turnsPages,
            touchesLink: (_, _) async => onLink,
            onTurn: (forward) => events.add(forward ? 'ileri' : 'geri'),
            onToggleChrome: () => events.add('denetim'),
            onPinch: (_) {},
            onPinchEnd: (size) => events.add('boyut ${size.round()}'),
            child: const SizedBox.expand(),
          ),
        ),
      );

  testWidgets('kenarlar çevirir, orta denetimleri açar', (tester) async {
    await pump(tester);
    for (final x in [40.0, 400.0, 760.0]) {
      await tester.tapAt(Offset(x, 300));
      await tester.pump();
    }
    expect(events, ['geri', 'denetim', 'ileri']);
  });

  testWidgets('kaydırma modunda kenar sayfa çevirmez', (tester) async {
    await pump(tester, turnsPages: false);
    await tester.tapAt(const Offset(760, 300));
    await tester.pump();
    expect(events, ['denetim']);
  });

  testWidgets('bağlantıya dokunmak sayfayı çevirmez', (tester) async {
    onLink = true;
    await pump(tester);
    await tester.tapAt(const Offset(760, 300));
    await tester.pump();
    expect(events, isEmpty);
  });

  testWidgets('sürükleme dokunuş sayılmaz', (tester) async {
    await pump(tester);
    await tester.dragFrom(const Offset(700, 300), const Offset(-200, 0));
    await tester.pump();
    expect(events, isEmpty);
  });

  testWidgets('iki parmak yazıyı büyütür', (tester) async {
    await pump(tester);
    final a = await tester.startGesture(const Offset(350, 300));
    final b = await tester.startGesture(const Offset(450, 300), pointer: 9);
    await b.moveTo(const Offset(500, 300));
    await a.up();
    await b.up();
    await tester.pump();
    expect(events, ['boyut 30']);
  });
}
