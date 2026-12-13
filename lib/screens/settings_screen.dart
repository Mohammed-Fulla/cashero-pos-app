import 'package:flutter/material.dart';
import 'package:excel/excel.dart' hide Border;
import 'package:file_picker/file_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path/path.dart' as p;
import 'dart:io';
import '../database_helper.dart';
import 'package:sqflite/sqflite.dart';

class SettingsScreen extends StatefulWidget {
  final int adminId;
  const SettingsScreen({super.key, required this.adminId});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final DatabaseHelper _dbHelper = DatabaseHelper();
  final TextEditingController _storeNameController = TextEditingController();
  final TextEditingController _cashierUsernameController = TextEditingController();
  final TextEditingController _cashierPasswordController = TextEditingController();
  final TextEditingController _adminUsernameController = TextEditingController();
  final TextEditingController _adminPasswordController = TextEditingController();
  List<Map<String, dynamic>> _cashiers = [];
  bool _isLoading = true;
  bool _isBackupLoading = false;
  bool _showAddCashier = false;
  bool _showEditAdmin = false;
  String currentRole = 'cashier';
  String currentUsername = '';
  Map<int, bool> _showPassword = {};

  @override
  void initState() { super.initState(); _loadData(); }

  Future<void> _loadData() async {
    try {
      final name = await _dbHelper.getStoreName();
      _cashiers = await _dbHelper.getCashiers();
      final user = await _dbHelper.getUserById(widget.adminId);
      if (mounted) {
        setState(() {
          _storeNameController.text = name;
          if (user != null) {
            currentRole = user['role'] as String;
            currentUsername = user['username'] as String;
            _adminUsernameController.text = currentUsername;
          }
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) { setState(() => _isLoading = false); _showSnack('خطأ: $e', true); }
    }
  }

  void _showSnack(String msg, bool isError) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: isError ? Colors.red : Colors.green, duration: const Duration(seconds: 4)));
  }

  Future<bool> _requestStoragePermission() async {
    if (Platform.isAndroid) {
      if (await Permission.manageExternalStorage.isGranted) return true;
      if (await Permission.manageExternalStorage.request().isGranted) return true;
      if (await Permission.storage.isGranted) return true;
      return await Permission.storage.request().isGranted;
    }
    return true;
  }

  Future<Directory> _getCasheroDownloadDir() async {
    Directory dir = Directory('/storage/emulated/0/Download/Cashero');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<void> _showBackupOptions() async {
    final result = await showDialog<String>(context: context, builder: (context) => AlertDialog(
      title: const Text('اختر نوع التصدير'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.backup), title: const Text('نسخة كاملة للداتا بيس'), onTap: () => Navigator.pop(context, 'full_db')),
          const Divider(),
          ListTile(leading: const Icon(Icons.inventory_2), title: const Text('تصدير المنتجات'), onTap: () => Navigator.pop(context, 'products')),
          const Divider(),
          ListTile(leading: const Icon(Icons.receipt_long, color: Colors.blue), title: const Text('تقرير المبيعات'), subtitle: const Text('شامل / اليوم / الشهر / فترة'), onTap: () => Navigator.pop(context, 'sales_menu')),
          ListTile(leading: const Icon(Icons.money_off, color: Colors.red), title: const Text('تقرير الديون'), onTap: () => Navigator.pop(context, 'debts')),
          ListTile(leading: const Icon(Icons.phone_android, color: Colors.green), title: const Text('تقرير البيع الإلكتروني'), subtitle: const Text('بنكك + ارقام العمليات'), onTap: () => Navigator.pop(context, 'electronic')),
          ListTile(leading: const Icon(Icons.assessment), title: const Text('تقرير الجرد'), onTap: () => Navigator.pop(context, 'inventory')),
        ]),
      ),
    ));
    if (result == 'full_db') await _backupFullDatabase();
    if (result == 'products') await _exportProductsToExcel();
    if (result == 'sales_menu') await _showSalesReportTypes();
    if (result == 'debts') await _exportDebtsReport();
    if (result == 'electronic') await _exportElectronicReport();
    if (result == 'inventory') await _exportInventoryReport();
  }

  Future<void> _showSalesReportTypes() async {
    final result = await showDialog<String>(context: context, builder: (context) => AlertDialog(
      title: const Text('تقرير المبيعات'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(title: const Text('تقرير شامل'), leading: const Icon(Icons.all_inclusive), onTap: () => Navigator.pop(context, 'all')),
        ListTile(title: const Text('تقرير اليوم'), leading: const Icon(Icons.today), onTap: () => Navigator.pop(context, 'today')),
        ListTile(title: const Text('تقرير هذا الشهر'), leading: const Icon(Icons.calendar_month), onTap: () => Navigator.pop(context, 'month')),
        ListTile(title: const Text('تحديد فترة من - الى'), leading: const Icon(Icons.date_range), onTap: () => Navigator.pop(context, 'custom')),
      ]),
    ));
    if (result == null) return;
    if (result == 'custom') { await _pickDateRangeAndExport(); } else { await _exportSalesReport(type: result); }
  }

  Future<void> _pickDateRangeAndExport() async {
    DateTime? from = await showDatePicker(context: context, initialDate: DateTime.now(), firstDate: DateTime(2020), lastDate: DateTime.now(), helpText: 'اختر تاريخ البداية');
    if (from == null) return;
    DateTime? to = await showDatePicker(context: context, initialDate: DateTime.now(), firstDate: from, lastDate: DateTime.now(), helpText: 'اختر تاريخ النهاية');
    if (to == null) return;
    await _exportSalesReport(type: 'custom', fromDate: from, toDate: to);
  }

  Future<void> _exportSalesReport({required String type, DateTime? fromDate, DateTime? toDate}) async {
    setState(() => _isBackupLoading = true);
    try {
      if (!await _requestStoragePermission()) throw 'يلزم اذن التخزين';
      final db = await _dbHelper.database;
      String whereClause = ''; List<dynamic> whereArgs = []; String titleSuffix = '';
      if (type == 'today') { whereClause = "WHERE date(date) = date('now','localtime')"; titleSuffix = '_اليوم'; }
      else if (type == 'month') { whereClause = "WHERE strftime('%Y-%m', date) = strftime('%Y-%m','now','localtime')"; titleSuffix = '_الشهر'; }
      else if (type == 'custom' && fromDate != null && toDate != null) { whereClause = "WHERE date(date) BETWEEN date(?) AND date(?)"; whereArgs = [fromDate.toIso8601String().split('T')[0], toDate.toIso8601String().split('T')[0]]; titleSuffix = '_من_${whereArgs[0]}_الى_${whereArgs[1]}'; }
      final sales = await db.rawQuery('SELECT * FROM sales $whereClause ORDER BY date DESC', whereArgs);
      if (sales.isEmpty) throw 'لا يوجد مبيعات في هذه الفترة';
      var excel = Excel.createExcel(); excel.delete('Sheet1'); Sheet sheet = excel['تقرير المبيعات'];
      sheet.appendRow(['رقم الفاتورة', 'التاريخ', 'الكاشير', 'العميل', 'طريقة الدفع', 'رقم العملية', 'المبلغ'].map((e) => TextCellValue(e)).toList());
      double totalSales = 0;
      for (var s in sales) {
        double amount = (s['total'] as num? ?? 0).toDouble(); totalSales += amount;
        sheet.appendRow([IntCellValue(s['id'] as int), TextCellValue(s['date']?.toString() ?? ''), TextCellValue(s['cashier_name']?.toString() ?? ''), TextCellValue(s['customer_name']?.toString() ?? ''), TextCellValue(s['payment_type']?.toString() ?? 'كاش'), TextCellValue(s['transaction_id']?.toString() ?? s['bankak_ref']?.toString() ?? ''), DoubleCellValue(amount)]);
      }
      sheet.appendRow([TextCellValue(''), TextCellValue(''), TextCellValue(''), TextCellValue(''), TextCellValue('المجموع'), TextCellValue(''), DoubleCellValue(totalSales)]);
      Directory dir = await _getCasheroDownloadDir(); File file = File(p.join(dir.path, "Cashero_Sales${titleSuffix}_${DateTime.now().millisecondsSinceEpoch}.xlsx")); await file.writeAsBytes(excel.encode()!);
      _showSnack('تم تصدير ${sales.length} فاتورة ✅', false); await Share.shareXFiles([XFile(file.path)], text: 'تقرير مبيعات Cashero $titleSuffix');
    } catch (e) { _showSnack('خطأ: $e', true); } finally { if (mounted) setState(() => _isBackupLoading = false); }
  }

  // --- تقرير الديون - تم إصلاحه بدون remaining_amount ---
  Future<void> _exportDebtsReport() async {
    setState(() => _isBackupLoading = true);
    try {
      if (!await _requestStoragePermission()) throw 'يلزم اذن التخزين';
      final db = await _dbHelper.database;
      // حسب جدولك: الديون هي payment_type = credit او دين
      final salesDebts = await db.rawQuery("SELECT * FROM sales WHERE payment_type LIKE '%دين%' OR payment_type LIKE '%آجل%' OR payment_type = 'credit' OR payment_type = 'debt' ORDER BY date DESC");
      List<Map<String, dynamic>> allDebts = salesDebts;
      // لو مافي، جيب من العملاء العليهم رصيد
      if (allDebts.isEmpty) {
        final customers = await db.query('customers', where: 'balance > 0');
        if (customers.isEmpty) throw 'لا يوجد ديون حاليا';
        var excel = Excel.createExcel(); excel.delete('Sheet1'); Sheet sheet = excel['تقرير الديون'];
        sheet.appendRow(['العميل', 'رقم الهاتف', 'المبلغ المتبقي'].map((e) => TextCellValue(e)).toList());
        double total = 0;
        for (var c in customers) { double b = (c['balance'] as num).toDouble(); total += b; sheet.appendRow([TextCellValue(c['name'].toString()), TextCellValue(c['phone'].toString()), DoubleCellValue(b)]); }
        sheet.appendRow([TextCellValue(''), TextCellValue('اجمالي الديون'), DoubleCellValue(total)]);
        Directory dir = await _getCasheroDownloadDir(); File file = File(p.join(dir.path, "Cashero_Debts_${DateTime.now().millisecondsSinceEpoch}.xlsx")); await file.writeAsBytes(excel.encode()!);
        _showSnack('تم تصدير ديون العملاء: $total جنيه ✅', false); await Share.shareXFiles([XFile(file.path)], text: 'تقرير ديون Cashero'); return;
      }
      var excel = Excel.createExcel(); excel.delete('Sheet1'); Sheet sheet = excel['تقرير الديون'];
      sheet.appendRow(['التاريخ', 'العميل', 'المبلغ', 'طريقة الدفع'].map((e) => TextCellValue(e)).toList());
      double totalDebt = 0;
      for (var d in allDebts) { double amt = (d['total'] as num? ?? 0).toDouble(); totalDebt += amt; sheet.appendRow([TextCellValue(d['date'].toString()), TextCellValue(d['customer_name'].toString()), DoubleCellValue(amt), TextCellValue(d['payment_type'].toString())]); }
      sheet.appendRow([TextCellValue(''), TextCellValue('الاجمالي'), DoubleCellValue(totalDebt), TextCellValue('')]);
      Directory dir = await _getCasheroDownloadDir(); File file = File(p.join(dir.path, "Cashero_Debts_${DateTime.now().millisecondsSinceEpoch}.xlsx")); await file.writeAsBytes(excel.encode()!);
      _showSnack('تم تصدير تقرير الديون: $totalDebt جنيه ✅', false); await Share.shareXFiles([XFile(file.path)], text: 'تقرير ديون Cashero');
    } catch (e) { _showSnack('خطأ: $e', true); } finally { if (mounted) setState(() => _isBackupLoading = false); }
  }

  Future<void> _exportElectronicReport() async {
    setState(() => _isBackupLoading = true);
    try {
      if (!await _requestStoragePermission()) throw 'يلزم اذن التخزين';
      final db = await _dbHelper.database;
      final sales = await db.rawQuery("SELECT * FROM sales WHERE payment_type LIKE '%بنكك%' OR payment_type LIKE '%الكتروني%' OR payment_type = 'electronic' OR bankak_ref IS NOT NULL OR transaction_id IS NOT NULL ORDER BY date DESC");
      if (sales.isEmpty) throw 'لا يوجد مبيعات الكترونية';
      var excel = Excel.createExcel(); excel.delete('Sheet1'); Sheet sheet = excel['البيع الالكتروني'];
      sheet.appendRow(['التاريخ', 'رقم الفاتورة', 'العميل', 'المبلغ', 'رقم العملية / بنكك', 'الكاشير'].map((e) => TextCellValue(e)).toList());
      double totalElec = 0;
      for (var s in sales) { double amount = (s['total'] as num? ?? 0).toDouble(); totalElec += amount; sheet.appendRow([TextCellValue(s['date']?.toString() ?? ''), IntCellValue(s['id'] as int), TextCellValue(s['customer_name']?.toString() ?? ''), DoubleCellValue(amount), TextCellValue(s['transaction_id']?.toString() ?? s['bankak_ref']?.toString() ?? ''), TextCellValue(s['cashier_name']?.toString() ?? '')]); }
      sheet.appendRow([TextCellValue(''), TextCellValue(''), TextCellValue('المجموع'), DoubleCellValue(totalElec), TextCellValue(''), TextCellValue('')]);
      Directory dir = await _getCasheroDownloadDir(); File file = File(p.join(dir.path, "Cashero_Electronic_${DateTime.now().millisecondsSinceEpoch}.xlsx")); await file.writeAsBytes(excel.encode()!);
      _showSnack('تم تصدير ${sales.length} عملية الكترونية ✅', false); await Share.shareXFiles([XFile(file.path)], text: 'تقرير بيع الكتروني Cashero');
    } catch (e) { _showSnack('خطأ: $e', true); } finally { if (mounted) setState(() => _isBackupLoading = false); }
  }

  Future<void> _backupFullDatabase() async {
    setState(() => _isBackupLoading = true);
    try {
      if (!await _requestStoragePermission()) throw 'يلزم اذن التخزين';
      await _dbHelper.close(); String dbPath = await _dbHelper.getDatabasePath(); File dbFile = File(dbPath); if (!await dbFile.exists()) throw 'ملف الداتا بيس غير موجود';
      Directory dir = await _getCasheroDownloadDir(); String fileName = "Cashero_Backup_${DateTime.now().millisecondsSinceEpoch}.backup"; String newPath = p.join(dir.path, fileName); await dbFile.copy(newPath);
      _showSnack('تم الحفظ في: Download/Cashero/$fileName ✅', false); await Share.shareXFiles([XFile(newPath)], text: 'نسخة احتياطية Cashero');
    } catch (e) { _showSnack('خطأ في النسخ: $e', true); } finally { await _dbHelper.initDb(); if (mounted) setState(() => _isBackupLoading = false); }
  }

  Future<void> _exportProductsToExcel() async {
    setState(() => _isBackupLoading = true);
    try {
      if (!await _requestStoragePermission()) throw 'يلزم اذن التخزين';
      final db = await _dbHelper.database; final products = await db.query('products', orderBy: 'name ASC'); if (products.isEmpty) throw 'لا يوجد منتجات للتصدير';
      var excel = Excel.createExcel(); excel.delete('Sheet1'); Sheet sheet = excel['المنتجات'];
      sheet.appendRow([TextCellValue('الباركود'), TextCellValue('اسم المنتج'), TextCellValue('سعر الشراء'), TextCellValue('سعر البيع'), TextCellValue('الكمية'), TextCellValue('التصنيف'), TextCellValue('قيمة المخزون')]);
      for (var prod in products) { var b = prod['buyPrice'] ?? 0; var s = prod['sellPrice'] ?? 0; double buy = b is num ? b.toDouble() : double.tryParse(b.toString()) ?? 0; double sell = s is num ? s.toDouble() : double.tryParse(s.toString()) ?? 0; int qty = (prod['qty'] as num? ?? 0).toInt(); sheet.appendRow([TextCellValue(prod['barcode']?.toString() ?? ''), TextCellValue(prod['name']?.toString() ?? ''), DoubleCellValue(buy), DoubleCellValue(sell), IntCellValue(qty), TextCellValue(prod['category']?.toString() ?? ''), DoubleCellValue(buy * qty)]); }
      Directory dir = await _getCasheroDownloadDir(); File file = File(p.join(dir.path, "Cashero_Products_${DateTime.now().millisecondsSinceEpoch}.xlsx")); await file.writeAsBytes(excel.encode()!);
      _showSnack('تم تصدير ${products.length} منتج ✅', false); await Share.shareXFiles([XFile(file.path)], text: 'تصدير منتجات Cashero');
    } catch (e) { _showSnack('خطأ: $e', true); } finally { if (mounted) setState(() => _isBackupLoading = false); }
  }

  Future<void> _exportInventoryReport() async {
    setState(() => _isBackupLoading = true);
    try {
      if (!await _requestStoragePermission()) throw 'يلزم اذن التخزين';
      final db = await _dbHelper.database; final products = await db.query('products', where: 'qty > 0', orderBy: 'name ASC'); if (products.isEmpty) throw 'المخزون فاضي';
      var excel = Excel.createExcel(); excel.delete('Sheet1'); Sheet sheet = excel['تقرير الجرد'];
      sheet.appendRow(['التصنيف', 'المنتج', 'الكمية', 'سعر الشراء', 'سعر البيع', 'قيمة الشراء', 'قيمة البيع', 'الربح المتوقع'].map((e) => TextCellValue(e)).toList());
      double totalBuy=0, totalSell=0; int totalQty=0;
      for (var prod in products) { var b = prod['buyPrice'] ?? 0; var s = prod['sellPrice'] ?? 0; double buy = b is num ? b.toDouble() : double.tryParse(b.toString()) ?? 0; double sell = s is num ? s.toDouble() : double.tryParse(s.toString()) ?? 0; int qty = (prod['qty'] as num? ?? 0).toInt(); totalBuy+=buy*qty; totalSell+=sell*qty; totalQty+=qty; sheet.appendRow([TextCellValue(prod['category']?.toString() ?? ''), TextCellValue(prod['name']?.toString() ?? ''), IntCellValue(qty), DoubleCellValue(buy), DoubleCellValue(sell), DoubleCellValue(buy*qty), DoubleCellValue(sell*qty), DoubleCellValue((sell-buy)*qty)]); }
      sheet.appendRow([TextCellValue('المجموع الكلي'), TextCellValue(''), IntCellValue(totalQty), TextCellValue(''), TextCellValue(''), DoubleCellValue(totalBuy), DoubleCellValue(totalSell), DoubleCellValue(totalSell-totalBuy)]);
      Directory dir = await _getCasheroDownloadDir(); File file = File(p.join(dir.path, "Cashero_Inventory_${DateTime.now().millisecondsSinceEpoch}.xlsx")); await file.writeAsBytes(excel.encode()!);
      _showSnack('تم تصدير تقرير الجرد ✅', false); await Share.shareXFiles([XFile(file.path)], text: 'تقرير جرد Cashero');
    } catch (e) { _showSnack('خطأ: $e', true); } finally { if (mounted) setState(() => _isBackupLoading = false); }
  }

  Future<void> _restoreFullDatabase() async {
    setState(() => _isBackupLoading = true);
    try {
      if (!await _requestStoragePermission()) throw 'يلزم اذن التخزين';
      FilePickerResult? result = await FilePicker.platform.pickFiles(dialogTitle: 'اختر ملف النسخة او Excel', type: FileType.any);
      if (result == null || result.files.single.path == null) { if (mounted) setState(() => _isBackupLoading = false); return; }
      File file = File(result.files.single.path!); String pathLower = file.path.toLowerCase(); bool isExcel = pathLower.endsWith('.xlsx') || pathLower.endsWith('.xls');
      if (isExcel) { await _importProductsFromExcel(file); } else { final confirm = await showDialog<bool>(context: context, builder: (context) => AlertDialog(title: const Text('تحذير'), content: const Text('سيمسح كل البيانات. متأكد؟'), actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')), ElevatedButton(onPressed: () => Navigator.pop(context, true), style: ElevatedButton.styleFrom(backgroundColor: Colors.red), child: const Text('نعم'))])); if (confirm != true) { if (mounted) setState(() => _isBackupLoading = false); return; } await _importFullDb(file); }
    } catch (e) { _showSnack('خطأ: $e', true); } finally { if (mounted) setState(() => _isBackupLoading = false); }
  }

  Future<void> _importProductsFromExcel(File file) async {
    try {
      _showSnack('جاري استيراد المنتجات...', false); var bytes = file.readAsBytesSync(); var excel = Excel.decodeBytes(bytes); final db = await _dbHelper.database; int added=0, skipped=0;
      for (var table in excel.tables.keys) { var rows = excel.tables[table]!.rows; if (rows.length < 2) continue; for (int i=1; i<rows.length; i++) { var row = rows[i]; if (row.isEmpty || row[0]==null || row[0]!.value==null) continue; String barcode = row[0]!.value.toString().trim(); String name = row.length>1 ? (row[1]?.value?.toString() ?? '').trim() : ''; if (name.isEmpty && barcode.isEmpty) continue; var existing = barcode.isNotEmpty ? await db.query('products', where: 'barcode = ?', whereArgs: [barcode]) : []; if (existing.isEmpty && name.isNotEmpty) existing = await db.query('products', where: 'name = ?', whereArgs: [name]); if (existing.isNotEmpty) { skipped++; continue; } double buy=0, sell=0; int qty=0; String cat='عام'; try { if (row.length>2) buy=double.tryParse(row[2]?.value.toString() ?? '0') ?? 0; if (row.length>3) sell=double.tryParse(row[3]?.value.toString() ?? '0') ?? 0; if (row.length>4) qty=int.tryParse(row[4]?.value.toString() ?? '0') ?? 0; if (row.length>5) cat=row[5]?.value.toString() ?? 'عام'; } catch (_){} await db.insert('products', {'barcode': barcode, 'name': name.isNotEmpty ? name : barcode, 'buyPrice': buy, 'sellPrice': sell, 'qty': qty, 'category': cat}); added++; } break; }
      _showSnack('تم الاستيراد: $added جديد، تخطي $skipped مكرر ✅', false);
    } catch (e) { _showSnack('فشل الاستيراد: $e', true); rethrow; }
  }

  Future<void> _importFullDb(File file) async {
    try {
      _showSnack('جاري الاستعادة...', false); await _dbHelper.close(); await Future.delayed(const Duration(milliseconds: 500)); String dbPath = await _dbHelper.getDatabasePath(); await databaseFactory.deleteDatabase(dbPath); await file.copy(dbPath); await _dbHelper.initDb(); await _loadData();
      _showSnack('تمت الاستعادة بنجاح ✅', false);
    } catch (e) { _showSnack('فشل الاستعادة: $e', true); await _dbHelper.initDb(); }
  }

  Future<void> _saveStoreName() async { FocusScope.of(context).unfocus(); if (_storeNameController.text.trim().isEmpty) return _showSnack('اكتب اسم المحل', true); try { await _dbHelper.updateStoreName(_storeNameController.text.trim()); _showSnack('تم حفظ اسم المحل ✅', false); } catch (e) { _showSnack('خطأ: $e', true); } }
  Future<void> _updateAdminData() async { FocusScope.of(context).unfocus(); if (_adminUsernameController.text.trim().isEmpty) return _showSnack('اسم المستخدم مطلوب', true); try { await _dbHelper.updateUser(widget.adminId, _adminUsernameController.text.trim(), _adminPasswordController.text.trim().isEmpty ? null : _adminPasswordController.text.trim()); _adminPasswordController.clear(); if (mounted) setState(() => _showEditAdmin = false); await _loadData(); _showSnack('تم تحديث بياناتك ✅', false); } catch (e) { _showSnack('اسم المستخدم موجود مسبقاً', true); } }
  Future<void> _addCashier() async { FocusScope.of(context).unfocus(); if (_cashierUsernameController.text.trim().isEmpty || _cashierPasswordController.text.trim().isEmpty) return _showSnack('املأ البيانات', true); try { await _dbHelper.insertCashier(_cashierUsernameController.text.trim(), _cashierPasswordController.text.trim()); _cashierUsernameController.clear(); _cashierPasswordController.clear(); if (mounted) setState(() => _showAddCashier = false); await _loadData(); _showSnack('تم إضافة الكاشير ✅', false); } catch (e) { _showSnack('اسم المستخدم موجود مسبقاً', true); } }
  Future<void> _editCashierPassword(int id, String username) async { final c = TextEditingController(); final result = await showDialog<bool>(context: context, builder: (context) => AlertDialog(title: Text('تغيير كلمة سر "$username"'), content: TextField(controller: c, obscureText: true), actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')), ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('حفظ'))])); if (result == true && c.text.trim().isNotEmpty) { await _dbHelper.updateUserPassword(id, c.text.trim()); await _loadData(); _showSnack('تم التغيير ✅', false); } }
  Future<void> _deleteCashier(int id, String username) async { final confirm = await showDialog<bool>(context: context, builder: (context) => AlertDialog(title: const Text('تأكيد الحذف'), content: Text('حذف "$username"؟'), actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')), TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف', style: TextStyle(color: Colors.red)))])); if (confirm == true) { await _dbHelper.deleteUser(id); await _loadData(); _showSnack('تم الحذف', true); } }

  @override
  Widget build(BuildContext context) {
    final isAdmin = currentRole == 'admin';
    return Scaffold(appBar: AppBar(title: const Text('الإعدادات')), body: _isLoading ? const Center(child: CircularProgressIndicator()) : ListView(padding: const EdgeInsets.all(16), children: [
      if (isAdmin) ...[
        _buildCard(child: ExpansionTile(leading: Icon(Icons.admin_panel_settings, color: Theme.of(context).colorScheme.primary), title: const Text('بيانات الأدمن'), subtitle: Text(currentUsername), initiallyExpanded: _showEditAdmin, onExpansionChanged: (val) => setState(() => _showEditAdmin = val), children: [Padding(padding: const EdgeInsets.all(16), child: Column(children: [TextField(controller: _adminUsernameController, decoration: const InputDecoration(labelText: 'اسم المستخدم')), const SizedBox(height: 12), TextField(controller: _adminPasswordController, decoration: const InputDecoration(labelText: 'كلمة السر الجديدة'), obscureText: true), const SizedBox(height: 16), SizedBox(width: double.infinity, child: ElevatedButton(onPressed: _updateAdminData, child: const Text('تحديث')))]))])),
        const SizedBox(height: 16),
        _buildCard(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Row(children: [Icon(Icons.store, color: Theme.of(context).colorScheme.primary), const SizedBox(width: 12), const Text('بيانات المحل', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))]), const SizedBox(height: 16), TextField(controller: _storeNameController, decoration: const InputDecoration(labelText: 'اسم المحل')), const SizedBox(height: 16), SizedBox(width: double.infinity, child: ElevatedButton(onPressed: _saveStoreName, child: const Text('حفظ')))]))),
        const SizedBox(height: 16),
        _buildCard(child: ExpansionTile(leading: Icon(Icons.people, color: Theme.of(context).colorScheme.primary), title: const Text('إدارة الكاشيرات'), subtitle: Text('${_cashiers.length} كاشير'), children: [if (!_showAddCashier) ListTile(leading: Icon(Icons.add, color: Theme.of(context).colorScheme.primary), title: const Text('إضافة كاشير'), onTap: () => setState(() => _showAddCashier = true)), if (_showAddCashier) Padding(padding: const EdgeInsets.all(16), child: Column(children: [TextField(controller: _cashierUsernameController, decoration: const InputDecoration(labelText: 'اسم المستخدم')), const SizedBox(height: 12), TextField(controller: _cashierPasswordController, decoration: const InputDecoration(labelText: 'كلمة السر'), obscureText: true), const SizedBox(height: 16), Row(children: [Expanded(child: OutlinedButton(onPressed: () { _cashierUsernameController.clear(); _cashierPasswordController.clear(); setState(() => _showAddCashier = false); }, child: const Text('إلغاء'))), const SizedBox(width: 12), Expanded(child: ElevatedButton(onPressed: _addCashier, child: const Text('إضافة')))])])), const Divider(), if (_cashiers.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('لا يوجد كاشيرات', textAlign: TextAlign.center)) else ..._cashiers.map((c) { final showPass = _showPassword[c['id']] ?? false; return ListTile(title: Text(c['username']), subtitle: Text(showPass ? 'الباس: ${c['password']}' : 'ID: ${c['id']}'), trailing: Row(mainAxisSize: MainAxisSize.min, children: [IconButton(icon: Icon(showPass ? Icons.visibility_off : Icons.visibility), onPressed: () { setState(() { _showPassword[c['id']] = !showPass; }); }), IconButton(icon: const Icon(Icons.edit, color: Colors.orange), onPressed: () => _editCashierPassword(c['id'], c['username'])), IconButton(icon: const Icon(Icons.delete, color: Colors.red), onPressed: () => _deleteCashier(c['id'], c['username']))])); })])),
        const SizedBox(height: 16),
        _buildCard(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Row(children: [Icon(Icons.backup, color: Theme.of(context).colorScheme.primary), const SizedBox(width: 12), const Text('النسخ الاحتياطي والتقارير', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))]), const SizedBox(height: 8), const Text('مكان الحفظ: Download/Cashero', style: TextStyle(fontSize: 12, color: Colors.green, fontWeight: FontWeight.bold)), const SizedBox(height: 16), if (_isBackupLoading) const Center(child: CircularProgressIndicator()) else Column(children: [SizedBox(width: double.infinity, child: ElevatedButton.icon(onPressed: _showBackupOptions, icon: const Icon(Icons.file_download), label: const Text('تصدير البيانات والتقارير'))), const SizedBox(height: 12), SizedBox(width: double.infinity, child: ElevatedButton.icon(onPressed: _restoreFullDatabase, icon: const Icon(Icons.upload_file), label: const Text('استعادة نسخة (db + Excel)'), style: ElevatedButton.styleFrom(backgroundColor: Colors.orange)))])]))),
      ],
      const SizedBox(height: 16),
      _buildCard(child: ListTile(leading: Icon(Icons.info, color: Theme.of(context).colorScheme.primary), title: const Text('حول التطبيق'), subtitle: const Text('الإصدار 1.0.0 '))),
    ]));
  }
  Widget _buildCard({required Widget child}) { return Container(decoration: BoxDecoration(color: Theme.of(context).cardColor, borderRadius: BorderRadius.circular(16), border: Border.all(color: Theme.of(context).colorScheme.primary.withOpacity(0.3))), child: child); }
  @override void dispose() { _storeNameController.dispose(); _cashierUsernameController.dispose(); _cashierPasswordController.dispose(); _adminUsernameController.dispose(); _adminPasswordController.dispose(); super.dispose(); }
}