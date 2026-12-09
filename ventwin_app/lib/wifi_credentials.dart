
import 'dart:convert';
import 'package:http/http.dart' as http;

class WifiCredentials {
  static const String esp32Url = 'http://192.168.4.1';

  static Future<bool> sendCredentials({
    required String ssid,
    required String password,
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse('$esp32Url/configure'),
            headers: {
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'ssid': ssid,
              'password': password,
            }),
          )
          .timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        return true;
      }

      print('ESP32 Error: ${response.body}');
      return false;
    } catch (e) {
      print('WiFi Configuration Error: $e');
      return false;
    }
  }
}
