import 'package:nilesoft_erp/layers/data/local/data_source_local.dart';
import 'package:nilesoft_erp/layers/data/local/database_constants.dart';
import 'package:nilesoft_erp/layers/data/repositories/local_repositories/customers_repo_impl.dart';
import 'package:nilesoft_erp/layers/data/repositories/local_repositories/discount_list_repo_impl.dart';
import 'package:nilesoft_erp/layers/data/repositories/local_repositories/settings_repo_impl.dart';
import 'package:nilesoft_erp/layers/domain/models/customers_model.dart';
import 'package:nilesoft_erp/layers/domain/models/discount_list_model.dart';
import 'package:nilesoft_erp/layers/domain/models/invoice_model.dart';
import 'package:nilesoft_erp/layers/domain/models/items_model.dart';
import 'package:nilesoft_erp/layers/domain/models/settings_model.dart';

/// ERP option "لا يمكن وضع نسبة خصم أكبر من خصم البيع" (ticket 5263).
///
/// When the option is on, no discount ratio on a sales invoice (line discount or
/// invoice-level discount) may exceed the customer's sales discount
/// ([CustomersModel.discountRatio], "خصم البيع" on the ERP customers screen).
///
/// A line whose discount comes from the customer's discount list is allowed up to
/// that list ratio, because it is set by the system rather than typed by the rep.
class SalesDiscountLimit {
  SalesDiscountLimit._();

  /// Small tolerance so 10.00 vs 9.999999 rounding never blocks a save.
  static const double _epsilon = 0.005;

  static Future<SettingsModel?> _settings() async {
    final List<SettingsModel> settings = await SettingsRepoImpl()
        .getSettings(tableName: DatabaseConstants.settingsTable);
    return settings.isEmpty ? null : settings.first;
  }

  static Future<bool> isEnabled() async =>
      (await _settings())?.limitDisToCustomerDis == 1;

  /// Latest customer row from SQLite (falls back to [fallback]).
  static Future<CustomersModel?> loadCustomer(String? id,
      {CustomersModel? fallback}) async {
    // The API pads customer ids with spaces ("1000001      ").
    final int? parsed = int.tryParse((id ?? '').trim());
    if (parsed == null) return fallback;
    try {
      return await CustomersRepoImpl().getCustomerById(
          id: parsed, tableName: DatabaseConstants.customersTable);
    } catch (_) {
      return fallback;
    }
  }

  static double customerRatio(CustomersModel? customer) =>
      customer?.discountRatio ?? 0;

  /// Gomla setting: "2" wholesale, "3" half; otherwise consumer.
  static String? discountRatioForGomla(DiscountListModel r, String? gomla) {
    if (gomla == "2") return r.wholedisratio?.toString();
    if (gomla == "3") {
      final h = r.halfdisratio?.trim();
      if (h != null && h.isNotEmpty) return h;
    }
    final c = r.consumerdisratio?.trim();
    if (c != null && c.isNotEmpty) return c;
    if (r.wholedisratio != null) return r.wholedisratio.toString();
    final h2 = r.halfdisratio?.trim();
    if (h2 != null && h2.isNotEmpty) return h2;
    return null;
  }

  /// Discount ratio the customer's discount list gives [discountCatId], or null.
  static Future<double?> listRatio({
    required CustomersModel? customer,
    required double? discountCatId,
  }) async {
    final int? listId = customer?.dislistid;
    if (listId == null || listId <= 0 || discountCatId == null) return null;
    final DiscountListModel? record = await DiscountListRepoImpl()
        .getDiscountListItem(listId: listId.toString(), catId: discountCatId);
    if (record == null) return null;
    final String? gomla = (await _settings())?.salesInvoiceGomlaDefault;
    return double.tryParse(discountRatioForGomla(record, gomla) ?? '');
  }

  static Future<double?> _discountCatIdForItem(String? itemId) async {
    if (itemId == null || itemId.trim().isEmpty) return null;
    final DatabaseHelper helper = DatabaseHelper();
    await DatabaseConstants.startDB(helper);
    final rows = await helper.db.query(DatabaseConstants.itemsTable,
        where: 'trim(itemid) = ?', whereArgs: [itemId.trim()], limit: 1);
    if (rows.isEmpty) return null;
    return ItemsModel.fromMap(rows.first).discountcatid;
  }

  /// Effective discount ratio of a line: the typed ratio, or the amount as a % of price.
  static double lineRatio(SalesDtlModel line) {
    final double ratio = line.disratio ?? 0;
    final double price = line.price ?? 0;
    final double fromAmount =
        price > 0 ? ((line.disam ?? 0) / price) * 100 : 0;
    return ratio > fromAmount ? ratio : fromAmount;
  }

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

  /// Error message when [ratio] exceeds the customer's sales discount (or, for a line,
  /// its discount-list ratio [listRatio]); null when allowed.
  static String? checkRatio({
    required double ratio,
    required CustomersModel? customer,
    double? listRatio,
    String? itemName,
  }) {
    final double custRatio = customerRatio(customer);
    final double allowed =
        (listRatio != null && listRatio > custRatio) ? listRatio : custRatio;
    if (ratio <= allowed + _epsilon) return null;
    final String where = itemName == null ? "علي الفاتورة" : "للصنف $itemName";
    return "نسبة الخصم $where (${_fmt(ratio)}%) أكبر من خصم البيع للعميل (${_fmt(allowed)}%)";
  }

  /// Validates every line and the invoice-level ratio. Returns the first error or null.
  static Future<String?> validateInvoice({
    required String? customerId,
    required List<SalesDtlModel> lines,
    required double headerRatio,
  }) async {
    if (!await isEnabled()) return null;
    final CustomersModel? customer = await loadCustomer(customerId);

    final String? headerErr =
        checkRatio(ratio: headerRatio, customer: customer);
    if (headerErr != null) return headerErr;

    for (final SalesDtlModel line in lines) {
      final double ratio = lineRatio(line);
      if (ratio <= customerRatio(customer) + _epsilon) continue;
      final double? fromList = await listRatio(
          customer: customer,
          discountCatId: await _discountCatIdForItem(line.itemId));
      final String? err = checkRatio(
          ratio: ratio,
          customer: customer,
          listRatio: fromList,
          itemName: line.itemName ?? '');
      if (err != null) return err;
    }
    return null;
  }
}
