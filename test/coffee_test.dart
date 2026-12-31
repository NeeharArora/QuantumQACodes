import 'package:color_qr/src/services/coffee.dart';
import 'package:color_qr/src/services/shop.dart';
import 'package:color_qr/src/ui/coffee_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const silent = Offer(
  problem: OfferProblem.noAnswer,
  detail: 'no_answer: The Internet connection appears offline.',
);
const notYet = Offer(
  problem: OfferProblem.notOffered,
  detail: 'Not offered yet: color_qr_coffee',
);
const buy = r'Buy a coffee for $4.99';

/// A store that answers as the test wants.
class TestShop extends SimulatedShop {
  /// The answers about the price, in turn, and then the last one.
  List<Offer> offers = const [Offer(price: r'$4.99')];
  int asked = 0;

  /// What the next purchase leads to.
  BuyOutcome outcome = BuyOutcome.bought;
  int bought = 0;

  /// Thrown by the next thing the person tries.
  ShopException? failure;

  @override
  Future<Offer> offer() async =>
      offers[asked < offers.length ? asked++ : offers.length - 1];

  @override
  Future<BuyOutcome> buy() async {
    if (failure case final failure?) throw failure;
    if (outcome == BuyOutcome.bought) bought++;
    return outcome;
  }
}

/// Opens the coffee screen from a page that has the tile and the button.
Future<void> show(
  WidgetTester tester,
  Shop shop, {
  Size size = const Size(393, 852),
  double textScale = 1,
  Brightness brightness = Brightness.light,
  Type from = CoffeeTile,
}) async {
  tester.view.physicalSize = size * 2;
  tester.view.devicePixelRatio = 2;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final coffee = Coffee(shop)..start();
  await tester.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      theme: ThemeData(brightness: brightness),
      home: Scaffold(
        body: ListView(
          children: [
            const Text('Home'),
            CoffeeTile(coffee: coffee),
            Center(child: CoffeeButton(coffee: coffee)),
          ],
        ),
      ),
    ),
  );
  expect(tester.takeException(), isNull);
  await tester.tap(find.byType(from));
  await tester.pumpAndSettle();
}

Future<void> press(WidgetTester tester, String label) async {
  await tester.ensureVisible(find.text(label));
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a coffee is bought, and another one', (tester) async {
    final store = TestShop();
    await show(tester, store);
    expect(find.textContaining('doesn’t unlock anything'), findsOne);
    await press(tester, buy);
    expect(store.bought, 1);
    expect(find.text('Thank you!'), findsOne);
    await press(tester, r'Buy another for $4.99');
    expect(store.bought, 2);
    await press(tester, 'Back to the app');
    expect(find.text('Home'), findsOne);
  });

  testWidgets('a purchase that does not happen says no thanks', (tester) async {
    final store = TestShop()..outcome = BuyOutcome.cancelled;
    await show(tester, store);
    await press(tester, buy);
    expect(find.text(buy), findsOne);
    expect(find.byType(SnackBar), findsNothing);

    store.failure = const ShopException('The App Store could not finish.');
    await press(tester, buy);
    expect(find.text('The App Store could not finish.'), findsOne);
    expect(find.text('Thank you!'), findsNothing);

    store
      ..failure = null
      ..outcome = BuyOutcome.pending;
    await press(tester, buy);
    expect(find.textContaining('needs approval first'), findsOne);
    expect(find.text(buy), findsOne);
  });

  testWidgets('the price is asked for until it arrives', (tester) async {
    final store = TestShop()
      ..offers = const [silent, silent, notYet, Offer(price: '4,99 €')];
    await show(tester, store);
    expect(find.textContaining('needs internet'), findsOne);
    expect(find.textContaining('Everything else works offline'), findsOne);
    expect(find.textContaining('Buy a coffee for'), findsNothing);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.textContaining('does not offer the coffee'), findsOne);
    await press(tester, 'Try again');
    expect(find.text('Buy a coffee for 4,99 €'), findsOne);
  });

  testWidgets('the store is not asked before someone looks', (tester) async {
    final store = TestShop();
    Coffee(store).start();
    await tester.pump(const Duration(minutes: 2));
    expect(store.asked, 0);
  });

  testWidgets('the small button opens the coffee', (tester) async {
    await show(tester, TestShop(), from: CoffeeButton);
    expect(find.byType(CoffeeScreen), findsOne);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byType(CoffeeButton)).height,
      greaterThanOrEqualTo(44),
    );
    expect(find.bySemanticsLabel('Buy me a coffee'), findsWidgets);
  });

  group('the App Store channel', () {
    final asked = <MethodCall>[];
    Object? Function(MethodCall)? answer;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    setUp(() {
      asked.clear();
      messenger.setMockMethodCallHandler(AppStoreShop.channel, (call) async {
        asked.add(call);
        return answer!(call);
      });
    });
    tearDown(
      () => messenger.setMockMethodCallHandler(AppStoreShop.channel, null),
    );

    test('asks for the right products', () async {
      answer = (call) => switch (call.method) {
        'offer' => {'canPay': true, 'price': r'$4.99'},
        'buy' => 'bought',
        _ => null,
      };
      final shop = AppStoreShop();
      final offer = await shop.offer();
      expect((offer.price, offer.isComplete), (r'$4.99', true));
      expect(await shop.buy(), BuyOutcome.bought);
      expect(
        [for (final call in asked) (call.method, call.arguments)],
        [('offer', 'color_qr_coffee'), ('buy', 'color_qr_coffee')],
      );
    });

    test('explains what went wrong', () async {
      final shop = AppStoreShop();
      answer = (_) => {'canPay': true};
      expect((await shop.offer()).problem, OfferProblem.notOffered);
      answer = (_) => {'canPay': false, 'price': r'$4.99'};
      expect((await shop.offer()).problem, OfferProblem.notAllowed);
      answer = (_) => throw PlatformException(code: 'no_answer');
      expect((await shop.offer()).problem, OfferProblem.noAnswer);
      await expectLater(shop.buy(), throwsA(isA<ShopException>()));
      answer = (_) => throw PlatformException(code: 'cancelled');
      expect(await shop.buy(), BuyOutcome.cancelled);
      answer = (_) => 'pending';
      expect(await shop.buy(), BuyOutcome.pending);
    });

    test('has a calm answer where there is no App Store', () async {
      messenger.setMockMethodCallHandler(AppStoreShop.channel, null);
      final shop = AppStoreShop();
      expect((await shop.offer()).problem, OfferProblem.noAnswer);
      await expectLater(shop.buy(), throwsA(isA<ShopException>()));
    });
  });

  for (final brightness in Brightness.values) {
    testWidgets('the largest text fits the smallest phone, $brightness', (
      tester,
    ) async {
      const small = Size(375, 667);
      Future<void> open(TestShop store) => show(
        tester,
        store,
        size: small,
        textScale: 3.1,
        brightness: brightness,
      );
      await open(TestShop());
      expect(tester.takeException(), isNull);
      await press(tester, buy);
      expect(tester.takeException(), isNull);
      expect(find.text('Thank you!'), findsOne);
      await open(TestShop()..offers = const [notYet]);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(minutes: 2));
    });
  }
}
