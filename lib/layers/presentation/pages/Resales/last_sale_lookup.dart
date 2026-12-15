import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:nilesoft_erp/layers/data/local/data_source_local.dart';
import 'package:nilesoft_erp/layers/data/local/database_constants.dart';
import 'package:nilesoft_erp/main.dart';

/// Where the answer came from: the ERP (all sales) or only this phone's invoices.
enum LastSaleSource { server, device }

class LastSaleInfo {
  final bool found;
  final String? date;
  final String? invoiceNo;
  final LastSaleSource source;

  const LastSaleInfo(
      {required this.found, this.date, this.invoiceNo, required this.source});

  /// Text shown to the rep (request: زر على كل سطر في مردودات المبيعات).
  String get message => found
      ? "تم بيع بتاريخ ${date ?? '-'} وفاتورة رقم ${invoiceNo ?? '-'}"
      : "لم يتم بيع هذا الصنف سابقا";
}

/// Last sale of an item to a customer, for the sales-returns line button.
///
/// Asks the ERP first (`POST nsbase/getlastitemsale`, see the backend report);
/// when that endpoint is missing or the phone is offline, falls back to sales
/// invoices stored on this phone.
class LastSaleLookup {
  LastSaleLookup._();

  static const String endpoint = "nsbase/getlastitemsale";

  static Future<LastSaleInfo> find({
    required String? customerId,
    required String? itemId,
  }) async {
    final String acc = customerId?.trim() ?? '';
    final String item = itemId?.trim() ?? '';
    final LastSaleInfo? remote = await _fromServer(acc, item);
    if (remote != null) return remote;
    return _fromDevice(acc, item);
  }

  static Future<LastSaleInfo?> _fromServer(String acc, String item) async {
    if (acc.isEmpty || item.isEmpty) return null;
    try {
      final response = await http
          .post(
            Uri.parse("${MyApp.baseurl}$endpoint"),
            headers: {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
              'Authorization': 'Bearer ${MyApp.token}',
            },
            body: jsonEncode({"accid": acc, "itemid": item}),
          )
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return null;
      return parseServerResponse(response.body);
    } catch (_) {
      return null;
    }
  }

  /// Accepts `{found, docdate, docno}` at the root or under `data`, as a map or
  /// a one-row list; an empty list / null data / found:false means "not sold".
  static LastSaleInfo? parseServerResponse(String body) {
    final dynamic decoded = jsonDecode(body);
    dynamic row = decoded is Map<String, dynamic> && decoded.containsKey('data')
        ? decoded['data']
        : decoded;
    if (row is List) row = row.isEmpty ? null : row.first;
    if (row == null) {
      return const LastSaleInfo(found: false, source: LastSaleSource.server);
    }
    if (row is! Map<String, dynamic>) return null;

    String? pick(List<String> keys) {
      for (final k in keys) {
        final v = row[k];
        if (v != null && v.toString().trim().isNotEmpty) {
          return v.toString().trim();
        }
      }
      return null;
    }

    final String? date = pick(['docdate', 'DocDate', 'date']);
    final String? docNo = pick(['docno', 'DocNo', 'invoiceno']);
    final dynamic foundRaw = row['found'] ?? row['Found'];
    // Unknown shape (e.g. an error object): fall back to the device.
    if (foundRaw == null && date == null && docNo == null) return null;
    final bool found = foundRaw == null
        ? (date != null || docNo != null)
        : (foundRaw == true || foundRaw.toString() == '1' ||
            foundRaw.toString().toLowerCase() == 'true');
    return LastSaleInfo(
      found: found,
      date: found ? _shortDate(date) : null,
      invoiceNo: found ? docNo : null,
      source: LastSaleSource.server,
    );
  }

  static String? _shortDate(String? d) =>
      d == null ? null : (d.length >= 10 ? d.substring(0, 10) : d);

  static Future<LastSaleInfo> _fromDevice(String acc, String item) async {
    const notFound =
        LastSaleInfo(found: false, source: LastSaleSource.device);
    if (acc.isEmpty || item.isEmpty) return notFound;
    try {
      final DatabaseHelper helper = DatabaseHelper();
      await DatabaseConstants.startDB(helper);
      final rows = await helper.db.rawQuery(
        """
        SELECT h.docdate AS docdate,
               COALESCE(NULLIF(TRIM(h.docno), ''), h.invoiceno) AS docno
        FROM ${DatabaseConstants.salesInvoiceHeadTable} h
        INNER JOIN ${DatabaseConstants.salesInvoiceDtlTable} dtl
          ON TRIM(CAST(h.id AS TEXT)) = TRIM(CAST(IFNULL(dtl.id, '') AS TEXT))
        WHERE TRIM(IFNULL(h.accid, '')) = ?
          AND TRIM(IFNULL(dtl.itemId, '')) = ?
        ORDER BY h.docdate DESC, h.id DESC
        LIMIT 1
        """,
        [acc, item],
      );
      if (rows.isEmpty) return notFound;
      return LastSaleInfo(
        found: true,
        date: _shortDate(rows.first['docdate']?.toString()),
        invoiceNo: rows.first['docno']?.toString(),
        source: LastSaleSource.device,
      );
    } catch (_) {
      return notFound;
    }
  }
}
