
import 'dart:io';
import 'package:path_provider/path_provider.dart';

class StorageService {
  static Future<void> saveData(String data) async {
    final directory = await getApplicationDocumentsDirectory();

    final file = File('${directory.path}/user_data.txt');

    await file.writeAsString(data, flush: true);

    print('FILE SAVED AT: ${file.path}');
    print('SAVED DATA: ${await file.readAsString()}');
  }

  static Future<String> readData() async {
    final directory = await getApplicationDocumentsDirectory();
    final file = File('${directory.path}/user_data.txt');

    if (await file.exists()) {
      return await file.readAsString();
    }

    return 'File does not exist.';
  }
}
