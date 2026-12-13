// ignore_for_file: file_names
import 'package:nilesoft_erp/layers/domain/models/base_model.dart';

class ItemsModel implements BaseModel {
  String? itemid;
  String? name;
  double? price;
  double? qty;
  String? barcode;
  double? hasSerial;
  String? unitid;
  String? unitname;
  double? factor;
  double? discountcatid;
  /// Manufacturer part number (رقم القطعة). Sent by `nsbase/getinvenitembal`.
  String? partno;
  ItemsModel(this.itemid, this.name, this.price, this.qty, this.barcode,
      this.hasSerial, this.unitid, this.unitname, this.factor,
      {this.discountcatid, this.partno});
  ItemsModel.fromMap(Map<String, dynamic> res) {
    itemid = res['id'] ?? res["itemid"];
    name = res['name'];
    price = double.parse(res['price'].toString());
    qty = double.parse(res['qty'].toString());
    hasSerial = double.tryParse(res['hasserialno'].toString()) ??
        double.parse(res['hasSerial'].toString());
    barcode = res['barcode'];
    unitid = res['unitid'];
    unitname = res['unitname'];
    factor = res['factor'] != null ? double.tryParse(res['factor'].toString()) : null;
    discountcatid = res['discountcatid'] != null
        ? double.tryParse(res['discountcatid'].toString())
        : null;
    final dynamic partRaw = res['partno'] ??
        res['PartNo'] ??
        res['partNo'] ??
        res['part_no'] ??
        res['partnumber'] ??
        res['PartNumber'];
    final String partText = partRaw?.toString().trim() ?? '';
    partno = partText.isEmpty || partText == 'null' ? null : partText;
  }
  @override
  Map<String, Object?> toMap() {
    return {
      "itemid": itemid,
      "name": name,
      "price": price,
      "qty": qty,
      "hasSerial": hasSerial,
      "barcode": barcode,
      "unitid": unitid,
      "unitname": unitname,
      "factor": factor,
      "discountcatid": discountcatid,
      "partno": partno,
    };
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ItemsModel &&
          runtimeType == other.runtimeType &&
          name == other.name;

  @override
  int get hashCode => name.hashCode;
}
