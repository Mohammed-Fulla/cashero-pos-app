import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'models/product.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._internal();
  factory DatabaseHelper() => instance;
  DatabaseHelper._internal();
  static Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB();
    return _database!;
  }

  Future<Database> _initDB() async {
    String path = join(await getDatabasesPath(), 'cashier.db');
    return await openDatabase(path, version: 13, onCreate: _onCreate, onUpgrade: _onUpgrade);
  }

  Future _onCreate(Database db, int version) async {
    await db.execute('''CREATE TABLE users (id INTEGER PRIMARY KEY AUTOINCREMENT, username TEXT UNIQUE NOT NULL, password TEXT NOT NULL, role TEXT NOT NULL DEFAULT 'cashier', phone TEXT, q1 TEXT, a1 TEXT, q2 TEXT, a2 TEXT, q3 TEXT, a3 TEXT)''');
    await db.execute('''CREATE TABLE settings (id INTEGER PRIMARY KEY AUTOINCREMENT, key TEXT UNIQUE NOT NULL, value TEXT)''');
    await db.execute('''CREATE TABLE products (id INTEGER PRIMARY KEY AUTOINCREMENT, barcode TEXT NOT NULL UNIQUE, name TEXT NOT NULL, buyPrice REAL NOT NULL, sellPrice REAL NOT NULL, qty INTEGER NOT NULL, category TEXT NOT NULL)''');
    await db.execute('''CREATE TABLE customers (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, phone TEXT, balance REAL DEFAULT 0)''');
    await db.execute('''CREATE TABLE sales (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id INTEGER NOT NULL, customer_id INTEGER, customer_name TEXT, cashier_name TEXT, total REAL NOT NULL, payment_type TEXT NOT NULL, bankak_ref TEXT, transaction_id TEXT, date TEXT NOT NULL)''');
    await db.execute('''CREATE TABLE sale_items (id INTEGER PRIMARY KEY AUTOINCREMENT, sale_id INTEGER NOT NULL, product_id INTEGER NOT NULL, product_name TEXT, qty INTEGER NOT NULL, price REAL NOT NULL, total REAL NOT NULL)''');
    await db.insert('settings', {'key': 'store_name', 'value': 'محلي'});
    await db.insert('customers', {'name': 'عميل نقدي', 'phone': '000', 'balance': 0});
  }

  Future _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 10) { try { await db.execute('ALTER TABLE users ADD COLUMN phone TEXT'); } catch (e) {} }
    if (oldVersion < 11) { try { await db.execute('ALTER TABLE users ADD COLUMN q1 TEXT'); await db.execute('ALTER TABLE users ADD COLUMN a1 TEXT'); await db.execute('ALTER TABLE users ADD COLUMN q2 TEXT'); await db.execute('ALTER TABLE users ADD COLUMN a2 TEXT'); await db.execute('ALTER TABLE users ADD COLUMN q3 TEXT'); await db.execute('ALTER TABLE users ADD COLUMN a3 TEXT'); } catch (e) {} }
    if (oldVersion < 12) { try { await db.execute('ALTER TABLE sales ADD COLUMN bankak_ref TEXT'); } catch (e) {} try { await db.execute('ALTER TABLE sales ADD COLUMN transaction_id TEXT'); } catch (e) {} }
    if (oldVersion < 13) { try { await db.execute('DROP TABLE IF EXISTS products'); await db.execute('''CREATE TABLE products (id INTEGER PRIMARY KEY AUTOINCREMENT, barcode TEXT NOT NULL UNIQUE, name TEXT NOT NULL, buyPrice REAL NOT NULL, sellPrice REAL NOT NULL, qty INTEGER NOT NULL, category TEXT NOT NULL)'''); } catch (e) {} }
  }

  Future<String> getDatabasePath() async => join(await getDatabasesPath(), 'cashier.db');
  Future<void> initDb() async { _database = null; await database; }
  Future close() async { if (_database != null) { await _database!.close(); _database = null; } }
  Future<bool> hasAdmin() async { final db = await database; final r = await db.query('users', where: "role=?", whereArgs: ['admin'], limit: 1); return r.isNotEmpty; }
  Future<Map<String, dynamic>?> login(String u, String p) async { final db = await database; final r = await db.query('users', where: 'username=? AND password=?', whereArgs: [u, p]); return r.isNotEmpty ? r.first : null; }
  Future<int> insertAdminWithSecurity(String u, String p, List<String> q, List<String> a) async { final db = await database; return await db.insert('users', {'username': u, 'password': p, 'role': 'admin', 'q1': q[0], 'a1': a[0], 'q2': q[1], 'a2': a[1], 'q3': q[2], 'a3': a[2]}); }
  Future<int> insertAdmin(String u, String p, String phone) async { final db = await database; return await db.insert('users', {'username': u, 'password': p, 'role': 'admin', 'phone': phone}); }
  Future<Map<String, dynamic>?> getAdminByUsername(String u) async { final db = await database; final r = await db.query('users', where: 'username=? AND role=?', whereArgs: [u, 'admin']); return r.isNotEmpty ? r.first : null; }
  Future<int> updateAdminPasswordByUsername(String u, String p) async { final db = await database; return await db.update('users', {'password': p}, where: 'username=? AND role=?', whereArgs: [u, 'admin']); }
  Future<bool> checkSecurityAnswers(String u, List<String> a) async { final admin = await getAdminByUsername(u); if (admin == null) return false; return admin['a1'] == a[0] && admin['a2'] == a[1] && admin['a3'] == a[2]; }
  Future<Map<String, dynamic>?> getAdminByPhone(String phone) async { final db = await database; final r = await db.query('users', where: 'phone=? AND role=?', whereArgs: [phone, 'admin']); return r.isNotEmpty ? r.first : null; }
  Future<int> updateAdminPasswordByPhone(String phone, String p) async { final db = await database; return await db.update('users', {'password': p}, where: 'phone=? AND role=?', whereArgs: [phone, 'admin']); }
  Future<int> updatePasswordByUsername(String u, String p) async { final db = await database; return await db.update('users', {'password': p}, where: 'username=?', whereArgs: [u]); }
  Future<bool> isDefaultPassword(String u, String p) async => u == 'admin' && p == '1234';
  Future<int> insertCashier(String u, String p) async { final db = await database; return await db.insert('users', {'username': u, 'password': p, 'role': 'cashier'}); }
  Future<List<Map<String, dynamic>>> getCashiers() async { final db = await database; return await db.query('users', where: 'role=?', whereArgs: ['cashier'], orderBy: 'id DESC'); }
  Future<int> deleteUser(int id) async { final db = await database; return await db.delete('users', where: 'id=?', whereArgs: [id]); }
  Future<int> updateUser(int id, String u, String? p) async { final db = await database; Map<String, dynamic> d = {'username': u}; if (p != null && p.isNotEmpty) d['password'] = p; return await db.update('users', d, where: 'id=?', whereArgs: [id]); }
  Future<int> updateUserPassword(int id, String p) async { final db = await database; return await db.update('users', {'password': p}, where: 'id=?', whereArgs: [id]); }
  Future<Map<String, dynamic>?> getUserById(int id) async { final db = await database; final r = await db.query('users', where: 'id=?', whereArgs: [id]); return r.isNotEmpty ? r.first : null; }
  Future<String> getStoreName() async { final db = await database; final r = await db.query('settings', where: 'key=?', whereArgs: ['store_name']); return r.isNotEmpty ? r.first['value'] as String : 'محلي'; }
  Future<int> updateStoreName(String n) async { final db = await database; final r = await db.query('settings', where: 'key=?', whereArgs: ['store_name']); if (r.isEmpty) return await db.insert('settings', {'key': 'store_name', 'value': n}); return await db.update('settings', {'value': n}, where: 'key=?', whereArgs: ['store_name']); }
  Future<int> insertProduct(Product p) async { final db = await database; return await db.insert('products', p.toMap()); }
  Future<List<Product>> getProducts() async { final db = await database; final m = await db.query('products', orderBy: 'name ASC'); return m.map((e) => Product.fromMap(e)).toList(); }
  Future<List<Product>> getProductsOrderBySoldDesc() async { final db = await database; try { final r = await db.rawQuery('''SELECT p.*, IFNULL(SUM(si.qty),0) as total_sold FROM products p LEFT JOIN sale_items si ON si.product_id=p.id GROUP BY p.id ORDER BY total_sold DESC, p.name ASC'''); return r.map((e) => Product.fromMap(e)).toList(); } catch (e) { return await getProducts(); } }
  Future<Product?> getProductByBarcode(String b) async { final db = await database; final r = await db.query('products', where: 'barcode=?', whereArgs: [b]); return r.isNotEmpty ? Product.fromMap(r.first) : null; }
  Future<int> updateProduct(Product p) async { final db = await database; return await db.update('products', p.toMap(), where: 'id=?', whereArgs: [p.id]); }
  Future<int> deleteProduct(int id) async { final db = await database; return await db.delete('products', where: 'id=?', whereArgs: [id]); }
  Future<int> updateProductQty(int id, int newQty) async { final db = await database; return await db.update('products', {'qty': newQty}, where: 'id=?', whereArgs: [id]); }

  Future<int> insertCustomer(String name, String phone) async {
    final db = await database;
    return await db.insert('customers', {
      'name': name.trim(),
      'phone': phone.trim(),
      'balance': 0,
    });
  }

  Future<List<Map<String, dynamic>>> getCustomers() async { final db = await database; return await db.query('customers', orderBy: 'name ASC'); }
  Future<int> updateCustomerBalance(int customerId, double amount) async { final db = await database; return await db.rawUpdate('UPDATE customers SET balance = balance + ? WHERE id = ?', [amount, customerId]); }
  Future<int> deleteCustomer(int id) async { final db = await database; return await db.delete('customers', where: 'id=?', whereArgs: [id]); }

  Future<int> insertSale({required int userId, required double total, required String paymentType, required List<Map<String, dynamic>> cart, int? customerId, String? customerName, String? cashierName, String? bankakRef}) async {
    final db = await database;
    return await db.transaction((txn) async {
      int saleId = await txn.insert('sales', {'user_id': userId, 'customer_id': customerId, 'customer_name': customerName ?? 'عميل نقدي', 'cashier_name': cashierName ?? 'غير معروف', 'total': total, 'payment_type': paymentType, 'bankak_ref': bankakRef, 'transaction_id': bankakRef, 'date': DateTime.now().toIso8601String()});
      for (var item in cart) { int qty = (item['qty'] as num).toInt(); double price = (item['sellPrice'] as num).toDouble(); await txn.insert('sale_items', {'sale_id': saleId, 'product_id': item['id'], 'product_name': item['name'], 'price': price, 'qty': qty, 'total': qty * price}); await txn.rawUpdate('UPDATE products SET qty = qty - ? WHERE id = ?', [qty, item['id']]); }
      if (paymentType == 'credit' && customerId != null) { await txn.rawUpdate('UPDATE customers SET balance = balance + ? WHERE id = ?', [total, customerId]); }
      return saleId;
    });
  }

  Future<List<Map<String, dynamic>>> getAllInvoices() async { final db = await database; return await db.query('sales', orderBy: 'date DESC'); }
  Future<List<Map<String, dynamic>>> getInvoices({int? userId, int? customerId}) async { final db = await database; String where = ''; List<dynamic> args = []; if (userId != null) { where += 'user_id = ?'; args.add(userId); } if (customerId != null) { if (where.isNotEmpty) where += ' AND '; where += 'customer_id = ?'; args.add(customerId); } return await db.query('sales', where: where.isEmpty ? null : where, whereArgs: args.isEmpty ? null : args, orderBy: 'date DESC'); }
  Future<List<Map<String, dynamic>>> getSaleItems(int saleId) async { final db = await database; return await db.rawQuery('SELECT si.*, p.name FROM sale_items si JOIN products p ON si.product_id = p.id WHERE si.sale_id = ?', [saleId]); }
  Future<double> getTodaySales() async { final db = await database; final today = DateTime.now(); final start = DateTime(today.year, today.month, today.day).toIso8601String(); final end = DateTime(today.year, today.month, today.day, 23, 59, 59).toIso8601String(); final r = await db.rawQuery('SELECT SUM(total) as sum FROM sales WHERE date >= ? AND date <= ?', [start, end]); return (r.first['sum'] as num?)?.toDouble() ?? 0.0; }
  Future<double> getMonthSales() async { final db = await database; final now = DateTime.now(); final start = DateTime(now.year, now.month, 1).toIso8601String(); final end = DateTime(now.year, now.month + 1, 0, 23, 59, 59).toIso8601String(); final r = await db.rawQuery('SELECT SUM(total) as sum FROM sales WHERE date >= ? AND date <= ?', [start, end]); return (r.first['sum'] as num?)?.toDouble() ?? 0.0; }
  Future<double> getTotalDebts() async { final db = await database; final r = await db.rawQuery('SELECT SUM(balance) as sum FROM customers WHERE balance > 0'); return (r.first['sum'] as num?)?.toDouble() ?? 0.0; }
  Future<int> getInvoicesCount() async { final db = await database; final r = await db.rawQuery('SELECT COUNT(*) as count FROM sales'); return (r.first['count'] as int?) ?? 0; }
  Future<int> getDebtorsCount() async { final db = await database; final r = await db.rawQuery('SELECT COUNT(*) as count FROM customers WHERE balance > 0'); return (r.first['count'] as int?) ?? 0; }
  Future<List<Map<String, dynamic>>> getSalesByDateRange(DateTime start, DateTime end) async { final db = await database; return await db.query('sales', where: 'date >= ? AND date <= ?', whereArgs: [start.toIso8601String(), end.toIso8601String()], orderBy: 'date DESC'); }
  Future<List<Map<String, dynamic>>> getCashierStats() async { final db = await database; return await db.rawQuery('''SELECT u.id, u.username, COALESCE(SUM(s.total), 0) as total_sales, COUNT(s.id) as invoice_count, COALESCE(SUM(CASE WHEN DATE(s.date) = DATE('now', 'localtime') THEN s.total ELSE 0 END), 0) as today_sales, COALESCE(SUM(CASE WHEN strftime('%Y-%m', s.date) = strftime('%Y-%m', 'now', 'localtime') THEN s.total ELSE 0 END), 0) as month_sales, COALESCE(SUM(CASE WHEN s.payment_type = 'credit' THEN s.total ELSE 0 END), 0) as total_debts FROM users u LEFT JOIN sales s ON u.username = s.cashier_name WHERE u.role = 'cashier' GROUP BY u.id, u.username'''); }
  Future<List<Map<String, dynamic>>> getSalesFiltered({String type = 'all', DateTime? from, DateTime? to}) async { final db = await database; if (type == 'today') return await db.rawQuery("SELECT * FROM sales WHERE date(date)=date('now','localtime') ORDER BY date DESC"); if (type == 'month') return await db.rawQuery("SELECT * FROM sales WHERE strftime('%Y-%m',date)=strftime('%Y-%m','now','localtime') ORDER BY date DESC"); if (type == 'custom' && from != null && to != null) return await db.query('sales', where: 'date(date) BETWEEN date(?) AND date(?)', whereArgs: [from.toIso8601String().split('T')[0], to.toIso8601String().split('T')[0]], orderBy: 'date DESC'); if (type == 'debts') return await db.rawQuery("SELECT * FROM sales WHERE payment_type='credit' ORDER BY date DESC"); if (type == 'electronic') return await db.rawQuery("SELECT * FROM sales WHERE bankak_ref IS NOT NULL ORDER BY date DESC"); return await db.query('sales', orderBy: 'date DESC'); }
}