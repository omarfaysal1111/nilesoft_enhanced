import 'package:flutter_test/flutter_test.dart';
import 'package:nilesoft_erp/layers/domain/models/customers_model.dart';
import 'package:nilesoft_erp/layers/domain/models/invoice_model.dart';
import 'package:nilesoft_erp/layers/domain/models/items_model.dart';
import 'package:nilesoft_erp/layers/domain/models/settings_model.dart';
import 'package:nilesoft_erp/layers/presentation/pages/invoice/customer_balance.dart';
import 'package:nilesoft_erp/layers/presentation/pages/invoice/sales_discount_limit.dart';

void main() {
  group('5263 discount limited to customer sales discount', () {
    final customer = CustomersModel('1', 'محمد حسن', '1', discountRatio: 5);

    test('ratio above customer discount is rejected', () {
      expect(
          SalesDiscountLimit.checkRatio(
              ratio: 10, customer: customer, itemName: 'شوز رجالي'),
          isNotNull);
    });
    test('ratio equal to customer discount is allowed', () {
      expect(SalesDiscountLimit.checkRatio(ratio: 5, customer: customer),
          isNull);
    });
    test('discount-list ratio raises the cap for that line', () {
      expect(
          SalesDiscountLimit.checkRatio(
              ratio: 10, customer: customer, listRatio: 10, itemName: 'x'),
          isNull);
    });
    test('customer without sales discount allows no discount', () {
      expect(
          SalesDiscountLimit.checkRatio(
              ratio: 1, customer: CustomersModel('2', 'a', '1')),
          isNotNull);
    });
    test('line ratio derived from amount when ratio field is stale', () {
      final line = SalesDtlModel(price: 200, disam: 20, disratio: 0);
      expect(SalesDiscountLimit.lineRatio(line), closeTo(10, 1e-9));
    });
    test('settings flag parsing', () {
      expect(SettingsModel.parseSettingFlag(true), 1);
      expect(SettingsModel.parseSettingFlag('1'), 1);
      expect(SettingsModel.parseSettingFlag('false'), 0);
      expect(SettingsModel.parseSettingFlag(null), isNull);
    });
  });

  group('6519 balance after invoice', () {
    const b = CustomerBalance(1000, CustomerBalanceSource.live);
    test('credit invoice adds net', () {
      expect(b.after(net: 250, invType: '1'), 1250);
    });
    test('cash invoice leaves balance unchanged', () {
      expect(b.after(net: 250, invType: '0'), 1000);
    });
  });

  group('6518 part number parsing', () {
    Map<String, dynamic> row(Map<String, dynamic> extra) => {
          'itemid': '1',
          'name': 'فلتر زيت',
          'price': 10,
          'qty': 3,
          'hasSerial': 0,
          ...extra,
        };
    test('reads partno and aliases', () {
      expect(ItemsModel.fromMap(row({'partno': 'AB-12'})).partno, 'AB-12');
      expect(ItemsModel.fromMap(row({'PartNo': 'X9'})).partno, 'X9');
      expect(ItemsModel.fromMap(row({})).partno, isNull);
      expect(ItemsModel.fromMap(row({'partno': ''})).partno, isNull);
    });
  });
}
