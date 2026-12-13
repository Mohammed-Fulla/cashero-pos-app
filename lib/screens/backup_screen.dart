import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:file_picker/file_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:excel/excel.dart';
import 'dart:io';
import 'dart:convert';

class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key});

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  bool _isLoading = false;
  Database? _db; // نخزنها عشان نقفلها

  bool _exportProducts = true;
  bool _exportDebts = false;
  bool _exportSales = false;

  Future<Database> _getDb() async {
    _db??= await openDatabase(p.join(await getDatabasesPath(), 'store.db'));
    return _db!;
  }

  Future<List<Map<String, dynamic>>> _safeQuery(Database db, String table) async {
    try {
      return await db.query(table);
    } catch (e) {
      return [];
    }
  }

  Future<bool> _requestStoragePermission() async {
    if (Platform.isAndroid) {
      return await Permission.storage.request().isGranted;
    }
    return true;
  }

  Future<Directory> _getDownloadDir() async {
    if (Platform.isAndroid) {
      Directory? dir = await getExternalStorageDirectory();
      return dir?? await getApplicationDocumentsDirectory();
    } else {
      return await getApplicationDocumentsDirectory();
    }
  }

  // 1. نسخ الداتا بيس الحقيقية.db
  Future<void> _backupDatabase() async {
    setState(() => _isLoading = true);
    try {
      if (!await _requestStoragePermission()) throw "يلزم اذن التخزين";

      await _db?.close(); // اقفلها اول
      _db = null;

      String dbPath = await getDatabasesPath();
      String path = p.join(dbPath, 'store.db');

      if (!File(path).existsSync()) {
        throw "ملف قاعدة البيانات غير موجود: $path";
      }

      Directory dir = await _getDownloadDir();
      String backupPath = p.join(dir.path, 'backup_${DateTime.now().millisecondsSinceEpoch}.db');
      await File(path).copy(backupPath);

      await Share.shareXFiles([XFile(backupPath)], text: 'نسخة احتياطية كاملة');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم الحفظ في: ${dir.path.split('/').last}/backup_....db ✅')),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('خطأ: $e')));
    } finally {
      await _getDb(); // افتحها تاني
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // 2. تصدير json جزئي للكاشير - خليتو
  Future<void> _exportPartial() async {
    if (!_exportProducts &&!_exportDebts &&!_exportSales) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اختار حاجة واحدة على الأقل')),
      );
      return;
    }

    setState(() => _isLoading = true);
    try {
      final db = await _getDb();
      Map<String, dynamic> exportData = {
        'type': 'partial_export',
        'date': DateTime.now().toIso8601String(),
      };

      if (_exportProducts) exportData['products'] = await _safeQuery(db, 'products');
      if (_exportDebts) exportData['debts'] = await _safeQuery(db, 'debts');
      if (_exportSales) exportData['sales'] = await _safeQuery(db, 'sales');

      final jsonString = const JsonEncoder.withIndent(' ').convert(exportData);
      final directory = await getTemporaryDirectory();
      final fileName = 'export_${DateTime.now().millisecondsSinceEpoch}.json';
      final file = File('${directory.path}/$fileName');
      await file.writeAsString(jsonString);

      await Share.shareXFiles([XFile(file.path)], text: 'بيانات للكاشير');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم تصدير البيانات المحددة ✅')),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('خطأ: $e')));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // 3. استيراد: db + xlsx + json
  Future<void> _importData() async {
    try {
      if (!await _requestStoragePermission()) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('يلزم اذن التخزين')));
        return;
      }

      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['db', 'xlsx', 'xls', 'json'],
      );
      if (result == null || result.files.single.path == null) return;

      final confirm = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('تحذير'),
          content: const Text('استيراد البيانات حيحذف البيانات الحالية. متأكد؟'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('إلغاء')),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              child: const Text('نعم'),
            ),
          ],
        ),
      );

      if (confirm!= true) return;
      setState(() => _isLoading = true);

      File file = File(result.files.single.path!);
      String ext = result.files.single.extension!;

      if (ext == 'db') {
        await _restoreDatabase(file);
      }
      else if (ext == 'xlsx' || ext == 'xls') {
        await _importProductsFromExcel(file);
      }
      else if (ext == 'json') {
        await _importJson(file);
      }

      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم الاستيراد بنجاح ✅ اعد تشغيل التطبيق')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('خطأ: $e')));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // استعادة db
  Future<void> _restoreDatabase(File backupFile) async {
    await _db?.close();
    _db = null;
    await Future.delayed(const Duration(milliseconds: 500)); // مهم عشان تقفل

    String dbPath = await getDatabasesPath();
    String path = p.join(dbPath, 'store.db');
    await databaseFactory.deleteDatabase(path);
    await backupFile.copy(path);

    await _getDb(); // افتح الجديدة
  }

  // استيراد xlsx
  Future<void> _importProductsFromExcel(File file) async {
    var bytes = await file.readAsBytes();
    var excel = Excel.decodeBytes(bytes);
    var db = await _getDb();

    await db.transaction((txn) async {
      for (var table in excel.tables.keys) {
        var sheet = excel.tables[table]!;
        if (table.toLowerCase().contains('product')) {
          await txn.delete('products');
          for (var i = 1; i < sheet.rows.length; i++) {
            var row = sheet.rows[i];
            if(row.isEmpty) continue;
            await txn.insert('products', {
              'name': row[0]?.value.toString()?? '',
              'price': double.tryParse(row[1]?.value.toString()?? '0')?? 0,
              'barcode': row[2]?.value.toString()?? '',
              'qty': int.tryParse(row[3]?.value.toString()?? '0')?? 0,
            }, conflictAlgorithm: ConflictAlgorithm.replace);
          }
        }
      }
    });
  }

  // استيراد json
  Future<void> _importJson(File file) async {
    String content = await file.readAsString();
    Map<String, dynamic> backupData = jsonDecode(content);
    final db = await _getDb();

    await db.transaction((txn) async {
      for (var table in backupData.keys) {
        if (['products', 'sales', 'debts', 'sale_items', 'users', 'settings'].contains(table)) {
          await txn.delete(table);
          for (var item in backupData[table]) {
            await txn.insert(table, Map<String, dynamic>.from(item));
          }
        }
      }
    });
  }

  @override
  void dispose() {
    _db?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('النسخ الاحتياطي والاستيراد'), backgroundColor: Colors.blue),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 1. نسخ db
          ElevatedButton.icon(
            onPressed: _backupDatabase,
            icon: const Icon(Icons.backup),
            label: const Text('1. نسخ الداتا بيس كاملة.db'),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.orange, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 16)),
          ),

          const SizedBox(height: 20),
          const Divider(),

          // 2. تصدير جزئي json
          const Text('2. تصدير للكاشير الجديد', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          CheckboxListTile(title: const Text('المنتجات'), value: _exportProducts, onChanged: (val) => setState(() => _exportProducts = val!)),
          CheckboxListTile(title: const Text('الديون'), value: _exportDebts, onChanged: (val) => setState(() => _exportDebts = val!)),
          CheckboxListTile(title: const Text('المبيعات'), value: _exportSales, onChanged: (val) => setState(() => _exportSales = val!)),
          ElevatedButton.icon(
            onPressed: _exportPartial,
            icon: const Icon(Icons.send),
            label: const Text('تصدير json للكاشير'),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
          ),

          const SizedBox(height: 20),
          const Divider(),

          // 3. الاستيراد
          const Text('3. استيراد البيانات', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const Text('يقبل:.db.xlsx.json', style: TextStyle(color: Colors.grey)),
          const SizedBox(height: 8),
          ElevatedButton.icon(
            onPressed: _importData,
            icon: const Icon(Icons.upload_file),
            label: const Text('استيراد ملف'),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.blue, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 16)),
          ),
        ],
      ),
    );
  }
}