import 'package:intl/intl.dart' as intl;
import 'package:nilesoft_erp/layers/data/local/data_source_local.dart';
import 'package:nilesoft_erp/layers/data/local/database_constants.dart';
import 'package:nilesoft_erp/layers/data/repositories/remote_repositories/remote_ledger_repo_impl.dart';
import 'package:nilesoft_erp/layers/domain/models/customers_model.dart';
import 'package:nilesoft_erp/layers/domain/models/ledger_first_res.dart';
import 'package:nilesoft_erp/layers/domain/models/ledger_parameter_model.dart';

/// Where the "before" balance came from.
enum CustomerBalanceSource { live, cached }

class CustomerBalance {
  /// Balance before the current invoice, including documents saved on this
  /// device that have not been sent yet.
  final double before;
  final CustomerBalanceSource source;

  const CustomerBalance(this.before, this.source);

  /// Balance after the invoice. A credit invoice (اجل, invType "1") adds its net
  /// to the customer's balance; a cash invoice (نقدي) is settled immediately and
  /// leaves the balance unchanged.
  double after({required double net, required String invType}) =>
      invType == '1' ? before + net : before;
}

/// Ticket 6519: customer balance before / after the sales invoice.
class CustomerBalanceService {
  CustomerBalanceService._();

  /// Returns null when neither a live nor a cached balance is available.
  ///
  /// [excludeSalesInvoiceId] is the local id of the invoice being edited, so its
  /// old net is not counted twice.
  static Future<CustomerBalance?> load(
    CustomersModel customer, {
    int? excludeSalesInvoiceId,
  }) async {
    double? base;
    CustomerBalanceSource source = CustomerBalanceSource.live;

    try {
      // Same endpoint as the ledger screen (كشف حساب); `balance` is the closing
      // balance up to [todate].
      final LedgerFirstRes res = await RemoteLedgerRepoImpl()
          .getLedger(
            param: LedgerParametersModel(
              accid: customer.id,
              firstrow: 0,
              fromdate: '2000-01-01',
              todate: intl.DateFormat('yyyy-MM-dd').format(DateTime.now()),
              openbal: 0,
              type: "3",
            ),
          )
          .timeout(const Duration(seconds: 8));
      base = res.currentBalance;
    } catch (_) {
      base = null;
    }

    if (base == null && customer.balance != null) {
      base = customer.balance;
      source = CustomerBalanceSource.cached;
    }
    if (base == null) return null;

    final double pending = await _pendingLocalMovements(
        customer.id, excludeSalesInvoiceId);
    return CustomerBalance(base + pending, source);
  }

  /// Net effect on the customer's account of documents saved on the device but not
  /// yet sent (the server balance does not include them yet):
  /// + credit sales invoices, − credit sales returns, − cash-in receipts.
  static Future<double> _pendingLocalMovements(
      String? customerId, int? excludeSalesInvoiceId) async {
    if (customerId == null || customerId.isEmpty) return 0;
    try {
      final DatabaseHelper helper = DatabaseHelper();
      await DatabaseConstants.startDB(helper);

      Future<double> sum(String sql, List<Object?> args) async {
        final rows = await helper.db.rawQuery(sql, args);
        if (rows.isEmpty) return 0;
        return double.tryParse(rows.first['s']?.toString() ?? '') ?? 0;
      }

      final double sales = await sum(
        "SELECT SUM(net) AS s FROM ${DatabaseConstants.salesInvoiceHeadTable} "
        "WHERE trim(accid) = ? AND COALESCE(sent, 0) = 0 AND invtype = '1' "
        "AND id <> ?",
        [customerId.trim(), excludeSalesInvoiceId ?? -1],
      );
      final double returns = await sum(
        "SELECT SUM(net) AS s FROM ${DatabaseConstants.reSaleInvoiceHeadTable} "
        "WHERE trim(accid) = ? AND COALESCE(sent, 0) = 0 AND invtype = '1'",
        [customerId.trim()],
      );
      final double cashIn = await sum(
        "SELECT SUM(total) AS s FROM ${DatabaseConstants.cashinHeadTable} "
        "WHERE trim(accid) = ? AND COALESCE(sent, 0) = 0",
        [customerId.trim()],
      );
      return sales - returns - cashIn;
    } catch (_) {
      return 0;
    }
  }
}
