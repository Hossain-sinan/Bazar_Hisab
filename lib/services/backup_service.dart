import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import 'database_service.dart';

class BackupService {
  BackupService._();

  static Future<String> backupDatabase() async {
    await DatabaseService().closeDatabase();
    final databasePath = join(await getDatabasesPath(), 'bazar_hisab.db');
    final databaseFile = File(databasePath);
    if (!await databaseFile.exists()) {
      throw Exception('Database file was not found');
    }

    final bytes = await databaseFile.readAsBytes();
    final now = DateTime.now();
    final timestamp = '${now.year}${now.month.toString().padLeft(2, '0')}'
        '${now.day.toString().padLeft(2, '0')}_'
        '${now.hour.toString().padLeft(2, '0')}'
        '${now.minute.toString().padLeft(2, '0')}';
    final fileName = 'bazar_hisab_$timestamp.db';

    final result = await FilePicker.saveFile(
      dialogTitle: 'Save app backup',
      fileName: fileName,
      bytes: Uint8List.fromList(bytes),
    );

    if (result == null) {
      throw Exception('Backup cancelled');
    }
    return result.toString();
  }

  static Future<void> restoreDatabase() async {
    final file = await FilePicker.pickFile(
      dialogTitle: 'Select app backup',
      type: FileType.custom,
      allowedExtensions: const ['db', 'sqlite', 'sqlite3', 'bkp'],
    );
    if (file == null) {
      throw Exception('Restore cancelled');
    }

    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      throw Exception('The selected backup file is empty');
    }

    await DatabaseService().closeDatabase();
    final databasePath = join(await getDatabasesPath(), 'bazar_hisab.db');
    final databaseFile = File(databasePath);
    await databaseFile.parent.create(recursive: true);
    await databaseFile.writeAsBytes(bytes, flush: true);

    await DatabaseService().database;
  }
}
