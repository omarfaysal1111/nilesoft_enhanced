import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:nilesoft_erp/layers/presentation/pages/AddCustomer/bloc/add_customer_bloc.dart';

void main() {
  test('server rejection shows its real reason', () {
    expect(
        AddCustomerBloc.rejectionMessage([
          {'errCode': 'myNameIsRepeated', 'moreData': ''}
        ]),
        "اسم العميل مكرر");
    expect(
        AddCustomerBloc.rejectionMessage([
          {'errCode': 'رقم التليفون مكرر', 'moreData': ''}
        ]),
        "رقم التليفون مكرر");
    expect(AddCustomerBloc.rejectionMessage([]), contains("لم يتم حفظ العميل"));
    expect(
        AddCustomerBloc.rejectionMessage(null), contains("لم يتم حفظ العميل"));
  });

  test('offline, dropped connection and expired session differ', () {
    expect(
        AddCustomerBloc.exceptionMessage(const SocketException("no network")),
        "لا يوجد اتصال، لم يتم حفظ العميل");
    expect(AddCustomerBloc.exceptionMessage(http.ClientException("closed")),
        contains("انقطع الاتصال"));
    expect(
        AddCustomerBloc.exceptionMessage(
            Exception("Error posting data: 401")),
        contains("تسجيل الدخول"));
  });

  test('real http call without a server is reported as offline', () async {
    Object? error;
    try {
      await http.post(Uri.parse("http://127.0.0.1:9/"));
    } catch (e) {
      error = e;
    }
    expect(AddCustomerBloc.exceptionMessage(error!),
        "لا يوجد اتصال، لم يتم حفظ العميل");
  });
}
