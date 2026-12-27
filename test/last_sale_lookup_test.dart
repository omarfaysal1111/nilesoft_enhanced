import 'package:flutter_test/flutter_test.dart';
import 'package:nilesoft_erp/layers/presentation/pages/Resales/last_sale_lookup.dart';

void main() {
  test('found sale under data', () {
    final info = LastSaleLookup.parseServerResponse(
        '{"data":{"found":true,"docdate":"2026-11-02T00:00:00","docno":"S-1520"}}')!;
    expect(info.found, isTrue);
    expect(info.message, 'تم بيع بتاريخ 2026-11-02 وفاتورة رقم S-1520');
    expect(info.source, LastSaleSource.server);
  });
  test('explicit not found', () {
    final info = LastSaleLookup.parseServerResponse('{"found":false}')!;
    expect(info.message, 'لم يتم بيع هذا الصنف سابقا');
  });
  test('empty list means not sold', () {
    expect(LastSaleLookup.parseServerResponse('{"data":[]}')!.found, isFalse);
  });
  test('one-row list without found flag', () {
    final info = LastSaleLookup.parseServerResponse(
        '[{"DocDate":"2026-10-01","DocNo":"77"}]')!;
    expect(info.found, isTrue);
    expect(info.invoiceNo, '77');
  });
  test('unknown shape falls back to device', () {
    expect(LastSaleLookup.parseServerResponse('{"message":"error"}'), isNull);
  });
  test('live API answers (2026-12-27)', () {
    final found = LastSaleLookup.parseServerResponse(
        '{"found":true,"docdate":"2026-06-01","docno":"2000361"}')!;
    expect(found.message, 'تم بيع بتاريخ 2026-06-01 وفاتورة رقم 2000361');
    expect(LastSaleLookup.parseServerResponse('{"found":false}')!.message,
        'لم يتم بيع هذا الصنف سابقا');
  });
}
