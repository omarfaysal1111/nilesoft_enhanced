import 'package:flutter_test/flutter_test.dart';
import 'package:nilesoft_erp/layers/presentation/pages/Resales/Resales_popup/resales_popup.dart';

/// Ticket 7079: item 1001453, box (علبة) price 100, carton (كرتونة) = 6 boxes.
void main() {
  group('carton is the factor-1 unit (carton 1, box 1/6)', () {
    const box = 1 / 6;
    test('box keeps the item price', () {
      expect(
          unitPriceFromItemPrice(
              itemPrice: 100, itemUnitFactor: box, unitFactor: box),
          closeTo(100, 1e-9));
    });
    test('carton is 6 boxes', () {
      expect(
          unitPriceFromItemPrice(
              itemPrice: 100, itemUnitFactor: box, unitFactor: 1),
          closeTo(600, 1e-9));
    });
  });

  group('box is the factor-1 unit (box 1, carton 6)', () {
    test('box keeps the item price', () {
      expect(
          unitPriceFromItemPrice(itemPrice: 100, itemUnitFactor: 1, unitFactor: 1),
          100);
    });
    test('carton is 6 boxes', () {
      expect(
          unitPriceFromItemPrice(itemPrice: 100, itemUnitFactor: 1, unitFactor: 6),
          600);
    });
  });

  test('missing item factor is treated as 1', () {
    expect(
        unitPriceFromItemPrice(itemPrice: 100, itemUnitFactor: 0, unitFactor: 6),
        600);
  });
}
