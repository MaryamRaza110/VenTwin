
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
              'Content-Type': 'application/x-www-form-urlencoded',
            },
            body: {
              'ssid': ssid,
              'password': password,
            },
          )
          .timeout(const Duration(seconds: 30));

      print('ESP32 response status: ${response.statusCode}');
      print('ESP32 response body: ${response.body}');

      return response.statusCode == 200;
    } catch (e) {
      print('WiFi Configuration Error: $e');
      return false;
    }
  }
}
