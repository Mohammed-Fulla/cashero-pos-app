import 'package:flutter/material.dart';
import '../database_helper.dart';
import 'products_screen.dart';
import 'sales_screen.dart';
import 'accounts_screen.dart';
import 'settings_screen.dart';
import 'login_screen.dart';

class HomeScreen extends StatefulWidget {
  final int userId;
  final String username;
  final String role;
  const HomeScreen({super.key, required this.userId, required this.username, this.role = 'cashier'});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _storeName = 'محلي';
  bool _isAdmin = false;
  List<Map<String, dynamic>> products = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _isAdmin = widget.role == 'admin';
    _initData();
  }

  Future<void> _initData() async {
    await _loadStoreName();
    await _loadProductsFromDb();
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _loadStoreName() async {
    try {
      String name = await DatabaseHelper.instance.getStoreName();
      if (mounted) setState(() => _storeName = name);
    } catch (e) {}
  }

  // عدلت دي عشان ما تعمل Crash تاني
  Future<void> _loadProductsFromDb() async {
    try {
      final productsList = await DatabaseHelper.instance.getProducts();
      List<Map<String, dynamic>> temp = [];
      for (var e in productsList) {
        temp.add({
          'id': e.id,
          'barcode': e.barcode,
          'name': e.name,
          'buyPrice': e.buyPrice,
          'sellPrice': e.sellPrice,
          'qty': e.qty,
          'category': e.category,
        });
      }
      if (mounted) {
        setState(() {
          products = temp;
        });
      }
    } catch (e) {
      if (mounted) setState(() => products = []);
    }
  }

  void openProductsScreen() {
    Navigator.push(context, MaterialPageRoute(builder: (context) => ProductsScreen(products: products, onProductsChanged: (newProducts) { setState(() => products = newProducts); }))).then((_) async => await _loadProductsFromDb());
  }

  void openSalesScreen() async {
    if (_isLoading) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('جاري تحميل المنتجات...')));
    await Navigator.push(context, MaterialPageRoute(builder: (context) => SalesScreen(userId: widget.userId, username: widget.username, role: widget.role)));
    await _loadProductsFromDb();
  }

  // للأدمن: يشوف كل الحسابات
  void openAccountsScreen() => Navigator.push(context, MaterialPageRoute(builder: (context) => const AccountsScreen(initialTab: 0, isCashierMode: false)));

  // للكاشير: يشوف الديون فقط - بدون تـابـات
  void openDebtScreen() => Navigator.push(context, MaterialPageRoute(builder: (context) => const AccountsScreen(initialTab: 1, isCashierMode: true)));

  void openSettingsScreen() => Navigator.push(context, MaterialPageRoute(builder: (context) => SettingsScreen(adminId: widget.userId))).then((_) => _loadStoreName());

  Future<void> _logout() async {
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('تأكيد الخروج', textAlign: TextAlign.center),
        content: const Text('هل انت متاكد من تسجيل الخروج؟', textAlign: TextAlign.center),
        actionsAlignment: MainAxisAlignment.spaceEvenly,
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('خروج')),
        ],
      ),
    );
    if (confirm == true && mounted) Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (context) => const LoginScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final bool isAdminRole = widget.role == 'admin';
    final theme = Theme.of(context);
    final primary = theme.primaryColor;
    final primaryMid = const Color(0xFF2C5282);

    final List<Map<String, dynamic>> buttons = [
      {'icon': Icons.point_of_sale, 'label': 'نقطة البيع', 'onTap': openSalesScreen},
      if (!isAdminRole)
        {'icon': Icons.payments_outlined, 'label': 'سداد الدين', 'onTap': openDebtScreen},
      if (isAdminRole)...[
        {'icon': Icons.inventory_2_outlined, 'label': 'المنتجات', 'onTap': openProductsScreen},
        {'icon': Icons.account_balance_wallet_outlined, 'label': 'الحسابات', 'onTap': openAccountsScreen},
        {'icon': Icons.settings_outlined, 'label': 'الإعدادات', 'onTap': openSettingsScreen},
      ],
    ];

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(_storeName),
        actions: [
          Padding(padding: const EdgeInsets.only(right: 8), child: Center(child: Text('${widget.username} - ${isAdminRole? 'مدير' : 'كاشير'}', style: const TextStyle(fontSize: 13)))),
          IconButton(icon: const Icon(Icons.logout), onPressed: _logout, tooltip: 'تسجيل خروج'),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: primary))
          : SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [primary, primaryMid], begin: Alignment.topLeft, end: Alignment.bottomRight),
                borderRadius: BorderRadius.circular(24),
                boxShadow: [BoxShadow(color: primary.withOpacity(0.3), blurRadius: 20, offset: const Offset(0, 8))],
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: Colors.white.withOpacity(0.2), borderRadius: BorderRadius.circular(16)),
                    child: const Icon(Icons.storefront, size: 40, color: Colors.white),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('مرحباً بك في', style: TextStyle(color: Colors.white70, fontSize: 14)),
                        const SizedBox(height: 4),
                        Text(_storeName, style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2, crossAxisSpacing: 18, mainAxisSpacing: 18, childAspectRatio: 1.1),
              itemCount: buttons.length,
              itemBuilder: (context, index) => _buildMenuCard(buttons[index], primary, primaryMid),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMenuCard(Map<String, dynamic> item, Color primary, Color primaryMid) {
    return InkWell(
      onTap: item['onTap'],
      borderRadius: BorderRadius.circular(24),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10, offset: const Offset(0, 4))],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 70, height: 70,
              decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [primary, primaryMid]),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [BoxShadow(color: primary.withOpacity(0.3), blurRadius: 12, offset: const Offset(0, 4))]),
              child: Icon(item['icon'], size: 36, color: Colors.white),
            ),
            const SizedBox(height: 14),
            Text(item['label'], style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Theme.of(context).textTheme.bodyLarge?.color), textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}