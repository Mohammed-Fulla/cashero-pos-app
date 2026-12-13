import 'package:flutter/material.dart';
import '../database_helper.dart'; // ← التعديل 1: ضفت ../

class AdminScreen extends StatefulWidget {
  final int adminId;
  const AdminScreen({super.key, required this.adminId});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  final DatabaseHelper _db = DatabaseHelper(); // ← التعديل 2: H كابيتال

  // كنترولرز بيانات الأدمن
  final TextEditingController _adminUsernameController = TextEditingController();
  final TextEditingController _adminPasswordController = TextEditingController();

  // كنترولرز إضافة كاشير جديد
  final TextEditingController _cashierUsernameController = TextEditingController();
  final TextEditingController _cashierPasswordController = TextEditingController();

  // كنترولر اسم المحل
  final TextEditingController _storeNameController = TextEditingController();

  List<Map<String, dynamic>> _cashiers = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);

    // 1. جيب بيانات الأدمن الحالي
    final db = await _db.database;
    final admin = await db.query('users', where: 'id =?', whereArgs: [widget.adminId]);
    if (admin.isNotEmpty) {
      _adminUsernameController.text = admin.first['username'] as String;
      _adminPasswordController.text = admin.first['password'] as String;
    }

    // 2. جيب اسم المحل
    _storeNameController.text = await _db.getStoreName();

    // 3. جيب قائمة الكاشيرات
    _cashiers = await _db.getCashiers();

    setState(() => _isLoading = false);
  }

  Future<void> _updateAdmin() async {
    if (_adminUsernameController.text.isEmpty || _adminPasswordController.text.isEmpty) {
      _showSnackBar('املأ جميع الحقول', Colors.red);
      return;
    }

    await _db.updateUser(
      widget.adminId,
      _adminUsernameController.text,
      _adminPasswordController.text,
    );
    _showSnackBar('تم تحديث بيانات الأدمن', Colors.green);
  }

  Future<void> _addCashier() async {
    if (_cashierUsernameController.text.isEmpty || _cashierPasswordController.text.isEmpty) {
      _showSnackBar('املأ اسم المستخدم وكلمة السر', Colors.red);
      return;
    }

    try {
      await _db.insertCashier(
        _cashierUsernameController.text,
        _cashierPasswordController.text,
      );
      _cashierUsernameController.clear();
      _cashierPasswordController.clear();
      await _loadData();
      _showSnackBar('تم إضافة الكاشير بنجاح', Colors.green);
    } catch (e) {
      _showSnackBar('اسم المستخدم موجود مسبقاً', Colors.red);
    }
  }

  Future<void> _deleteCashier(int id, String username) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تأكيد الحذف'),
        content: Text('حذف الكاشير "$username"؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حذف', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await _db.deleteUser(id);
      await _loadData();
      _showSnackBar('تم حذف الكاشير', Colors.orange);
    }
  }

  Future<void> _updateStoreName() async {
    if (_storeNameController.text.isEmpty) {
      _showSnackBar('اسم المحل لا يمكن يكون فاضي', Colors.red);
      return;
    }
    await _db.updateStoreName(_storeNameController.text);
    _showSnackBar('تم تحديث اسم المحل', Colors.green);
  }

  void _showSnackBar(String msg, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: color),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('لوحة تحكم الأدمن'),
        backgroundColor: Colors.red,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. قسم بيانات الأدمن
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('بيانات الأدمن',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _adminUsernameController,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        labelText: 'اسم المستخدم',
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _adminPasswordController,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        labelText: 'كلمة السر',
                      ),
                      obscureText: true,
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _updateAdmin,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: const Text('حفظ تعديلات الأدمن'),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            // 2. قسم إضافة كاشير جديد - دا القسم المهم
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('إضافة كاشير جديد',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const Text(
                      'لاستخدامه على نفس الجهاز - اختياري',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _cashierUsernameController,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        labelText: 'اسم المستخدم للكاشير',
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _cashierPasswordController,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        labelText: 'كلمة السر للكاشير',
                      ),
                      obscureText: true,
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _addCashier,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.blue,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: const Text('إضافة كاشير'),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            // 3. قسم اسم المحل
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('اسم المحل',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _storeNameController,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        labelText: 'اسم المحل',
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _updateStoreName,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: const Text('حفظ اسم المحل'),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            // 4. قائمة الكاشيرات الحاليين
            const Text('الكاشيرات الحاليين',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),

            _cashiers.isEmpty
                ? const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('لا يوجد كاشيرات مضافين',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey)),
              ),
            )
                : ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _cashiers.length,
              itemBuilder: (context, index) {
                final cashier = _cashiers[index];
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.person, color: Colors.blue),
                    title: Text(cashier['username']),
                    subtitle: Text('ID: ${cashier['id']}'),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete, color: Colors.red),
                      onPressed: () => _deleteCashier(
                        cashier['id'] as int,
                        cashier['username'] as String,
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _adminUsernameController.dispose();
    _adminPasswordController.dispose();
    _cashierUsernameController.dispose();
    _cashierPasswordController.dispose();
    _storeNameController.dispose();
    super.dispose();
  }
}