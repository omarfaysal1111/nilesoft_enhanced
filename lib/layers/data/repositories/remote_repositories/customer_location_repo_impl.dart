import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:nilesoft_erp/main.dart';

class CustomerLocationRepoImpl {
  Future<void> updateCustomerLocation({
    required String customerId,
    required double latitude,
    required double longitude,
  }) async {
    final response = await http.post(
      Uri.parse("${MyApp.baseurl}fastcustomers/updatelocation"),
      headers: {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        'Authorization': 'Bearer ${MyApp.token}'
      },
      body: jsonEncode({
        "id": customerId.trim(),
        // The API binds these as strings: a JSON number is rejected with 400.
        "latitude": latitude.toString(),
        "longitude": longitude.toString(),
      }),
    );

    if (response.statusCode != 200) {
      throw Exception(
          "Failed to update customer location: ${response.statusCode}");
    }

    // HTTP 200 only means the server answered; `message` 0 means it was saved.
    final dynamic body = jsonDecode(response.body);
    if (body is! Map<String, dynamic> || body['message'] != 0) {
      throw Exception("Customer location was not saved by the server");
    }
  }
}
