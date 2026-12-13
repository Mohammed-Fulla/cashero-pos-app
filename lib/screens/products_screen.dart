import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';
import 'dart:io';

class ProductsScreen extends StatefulWidget {
  final List<Map<String, dynamic>> products;
  final Function(List<Map<String, dynamic>>) onProductsChanged;

  const ProductsScreen({
    super.key,
    required this.products,
    required this.onProductsChanged,
  });

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  late List<Map<String, dynamic>> products;
  late List<Map<String, dynamic>> filteredProducts;
  bool _isLoading = true;
  final TextEditingController _searchController = TextEditingController();

  final List<String> _defaultCategories = [
    'مواد غذائية',
    'مشروبات',
    'أدوات نظافة',
    'إلكترونيات',
    'ملابس',
    'أدوية',
    'عام',
    'أخرى',
  ];
  List<String> _allCategories = [];
  String? _filterCategory;
  String _sortBy = 'الكل';

  MobileScannerController cameraController = MobileScannerController();
  bool _showScanner = false;
  bool _isScanned = false;
  bool _hasShownLowStockDialog = false;

  @override
  void initState() {
    super.initState();
    products = [];
    filteredProducts = [];
    _loadProductsFromDb();
    _requestCameraPermission();
    _searchController.addListener(_filterProducts);
  }

  Future<void> _requestCameraPermission() async {
    if (Platform.isAndroid || Platform.isIOS) {
      await Permission.camera.request();
    }
  }

  Future<Database> _getDb() async {
    return openDatabase(p.join(await getDatabasesPath(), 'cashier.db'));
  }

  Future<void> _loadProductsFromDb() async {
    final db = await _getDb();
    List<Map<String, dynamic>> dbProducts;

    if (_sortBy == 'المنتجات الأكثر مبيعا') {
      try {
        dbProducts = await db.rawQuery('''
          SELECT p.*, IFNULL(SUM(si.qty), 0) as total_sold
          FROM products p 
          LEFT JOIN sale_items si ON si.product_id = p.id
          GROUP BY p.id 
          ORDER BY total_sold DESC, p.name ASC
        ''');
      } catch (e) {
        dbProducts = await db.query('products', orderBy: 'name ASC');
      }
    } else {
      dbProducts = await db.query('products', orderBy: 'name ASC');
    }

    final catResult = await db.rawQuery('SELECT DISTINCT category FROM products WHERE category IS NOT NULL AND category != ""');
    final dbCats = catResult.map((e) => e['category'].toString()).toList();

    if (mounted) {
      setState(() {
        products = dbProducts.map((e) => {
          'id': e['id'],
          'barcode': e['barcode'],
          'name': e['name'],
          'buyPrice': (e['buyPrice'] as num?)?.toDouble() ?? 0.0,
          'sellPrice': (e['sellPrice'] as num?)?.toDouble() ?? 0.0,
          'qty': (e['qty'] as num?)?.toInt() ?? 0,
          'category': e['category'],
          'total_sold': (e['total_sold'] as num?)?.toInt() ?? 0,
        }).toList();
        // لو اخترت الأكثر مبيعا، filteredProducts بترتب تلقائي
        filteredProducts = List.from(products);
        if (_filterCategory != null) {
          filteredProducts = filteredProducts.where((p) => p['category'].toString() == _filterCategory).toList();
        }
        _allCategories = {..._defaultCategories, ...dbCats}.toList()..sort();
        _isLoading = false;
      });
      widget.onProductsChanged(products);
      _checkLowStock();
    }
  }

  void _filterProducts() {
    final query = _searchController.text.toLowerCase();
    setState(() {
      filteredProducts = products.where((product) {
        final name = product['name'].toString().toLowerCase();
        final barcode = product['barcode'].toString().toLowerCase();
        final category = product['category'].toString().toLowerCase();
        final matchSearch = name.contains(query) || barcode.contains(query) || category.contains(query);
        final matchCategory = _filterCategory == null || product['category'].toString() == _filterCategory;
        return matchSearch && matchCategory;
      }).toList();
      if (_sortBy == 'المنتجات الأكثر مبيعا') {
        filteredProducts.sort((a,b) => (b['total_sold'] as int).compareTo(a['total_sold'] as int));
      }
    });
  }

  void _checkLowStock() {
    if (_hasShownLowStockDialog) return;
    final lowStock = products.where((p) => (p['qty'] as int) < 10).toList();
    if (lowStock.isEmpty) return;
    _hasShownLowStockDialog = true;
    Future.delayed(const Duration(milliseconds: 800), () {
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: Row(children: [const Icon(Icons.warning_amber_rounded, color: Colors.red), const SizedBox(width: 8), Text('تنبيه مخزون منخفض (${lowStock.length})')]),
          content: SizedBox(
            width: double.maxFinite,
            height: 300,
            child: ListView.builder(
              itemCount: lowStock.length,
              itemBuilder: (context, i) {
                final p = lowStock[i];
                return ListTile(
                  dense: true,
                  leading: CircleAvatar(backgroundColor: Colors.red, child: Text('${p['qty']}', style: const TextStyle(color: Colors.white, fontSize: 12))),
                  title: Text(p['name'], style: const TextStyle(fontSize: 14)),
                  subtitle: Text('${p['category'] ?? 'عام'} - متبقي ${p['qty']}'),
                );
              },
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('إغلاق')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
              onPressed: () {
                Navigator.pop(context);
                setState(() { _filterCategory = null; filteredProducts = lowStock; });
              },
              child: const Text('عرض الناقص فقط'),
            ),
          ],
        ),
      );
    });
  }

  Future<void> deleteProduct(int id) async {
    final db = await _getDb();
    await db.delete('products', where: 'id =?', whereArgs: [id]);
    await _loadProductsFromDb();
  }

  Future<void> saveProduct(Map<String, dynamic> data) async {
    final db = await _getDb();
    final bool isEdit = data['id'] != null;
    if (isEdit) {
      await db.update('products', {
        'barcode': data['barcode'],
        'name': data['name'],
        'buyPrice': data['buyPrice'],
        'sellPrice': data['sellPrice'],
        'qty': data['qty'],
        'category': data['category'],
      }, where: 'id =?', whereArgs: [data['id']]);
    } else {
      await db.insert('products', {
        'barcode': data['barcode'],
        'name': data['name'],
        'buyPrice': data['buyPrice'],
        'sellPrice': data['sellPrice'],
        'qty': data['qty'],
        'category': data['category'],
      });
    }
    _hasShownLowStockDialog = false;
    await _loadProductsFromDb();
  }

  void _startScanning() {
    setState(() { _showScanner = true; _isScanned = false; });
    cameraController.start();
  }

  void _stopScanning() {
    setState(() => _showScanner = false);
    cameraController.stop();
  }

  Future<void> _onBarcodeDetect(BarcodeCapture capture) async {
    if (_isScanned) return;
    _isScanned = true;
    final code = capture.barcodes.first.rawValue;
    if (code != null) {
      await cameraController.stop();
      setState(() => _showScanner = false);
      final existing = products.firstWhere((p) => p['barcode'].toString() == code, orElse: () => {});
      if (existing.isNotEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('المنتج موجود: ${existing['name']}')));
          showProductDialog(product: existing);
        }
      } else {
        showProductDialog(prefilledBarcode: code);
      }
    }
    _isScanned = false;
  }

  void showProductDialog({Map<String, dynamic>? product, String? prefilledBarcode}) {
    final bool isEdit = product != null;
    final _formKey = GlobalKey<FormState>();
    final nameController = TextEditingController(text: product?['name']?.toString() ?? '');
    final buyPriceController = TextEditingController(text: product?['buyPrice']?.toString() ?? '');
    final sellPriceController = TextEditingController(text: product?['sellPrice']?.toString() ?? '');
    final barcodeController = TextEditingController(text: product?['barcode']?.toString() ?? prefilledBarcode ?? '');
    final quantityController = TextEditingController(text: product?['qty']?.toString() ?? '');
    String? selectedCategory = product?['category']?.toString() ?? 'عام';
    final categoryTextController = TextEditingController(text: selectedCategory);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(isEdit ? 'تعديل المنتج' : 'إضافة منتج جديد'),
        content: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextFormField(
                controller: nameController,
                decoration: const InputDecoration(labelText: 'اسم المنتج *',  border: OutlineInputBorder()),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) return 'حقل اسم المنتج مطلوب';
                  if (RegExp(r'^[0-9]+$').hasMatch(val.trim())) return 'خطأ: اسم المنتج يجب ان يكون حروف فقط';
                  if (val.trim().length < 2) return 'خطأ: الاسم قصير جدا';
                  return null;
                },
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: TextFormField(
                    controller: buyPriceController,
                    decoration: const InputDecoration(labelText: 'سعر الشراء *', border: OutlineInputBorder()),
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                    validator: (val) {
                      if (val == null || val.trim().isEmpty) return 'حقل سعر الشراء مطلوب';
                      if (double.tryParse(val) == null) return 'خطأ: السعر ارقام فقط';
                      if (double.parse(val) <= 0) return 'خطأ: يجب اكبر من صفر';
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    controller: sellPriceController,
                    decoration: const InputDecoration(labelText: 'سعر البيع *', border: OutlineInputBorder()),
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                    validator: (val) {
                      if (val == null || val.trim().isEmpty) return 'حقل سعر البيع مطلوب';
                      if (double.tryParse(val) == null) return 'خطأ: السعر ارقام فقط';
                      if (double.parse(val) <= 0) return 'خطأ: يجب اكبر من صفر';
                      return null;
                    },
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              TextFormField(
                controller: barcodeController,
                decoration: InputDecoration(labelText: 'الباركود *', border: const OutlineInputBorder(), suffixIcon: IconButton(icon: const Icon(Icons.qr_code_scanner), onPressed: () { Navigator.pop(context); _startScanning(); })),
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                validator: (val) {
                  if (val == null || val.trim().isEmpty) return 'حقل الباركود مطلوب';
                  if (!RegExp(r'^[0-9]+$').hasMatch(val.trim())) return 'خطأ: الباركود ارقام فقط';
                  if (val.trim().length < 4) return 'خطأ: الباركود قصير';
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: quantityController,
                decoration: const InputDecoration(labelText: 'الكمية *',  border: OutlineInputBorder()),
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                validator: (val) {
                  if (val == null || val.trim().isEmpty) return 'حقل الكمية مطلوب';
                  if (int.tryParse(val) == null) return 'خطأ: الكمية ارقام صحيحة فقط';
                  return null;
                },
              ),
              const SizedBox(height: 14),
              DropdownMenu<String>(
                initialSelection: selectedCategory,
                controller: categoryTextController,
                label: const Text('التصنيف * - ابحث هنا'),
                enableFilter: true,
                enableSearch: true,
                requestFocusOnTap: true,
                width: double.infinity,
                menuHeight: 250,
                inputDecorationTheme: InputDecorationTheme(border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
                dropdownMenuEntries: _allCategories.map((cat) => DropdownMenuEntry(value: cat, label: cat)).toList(),
                onSelected: (val) { selectedCategory = val; },
              ),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          ElevatedButton(
            onPressed: () async {
              if (_formKey.currentState!.validate()) {
                if (categoryTextController.text.trim().isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('حقل الفئة مطلوب'), backgroundColor: Colors.red));
                  return;
                }
                final finalCategory = categoryTextController.text.trim().isEmpty ? selectedCategory : categoryTextController.text.trim();
                await saveProduct({
                  'id': product?['id'],
                  'name': nameController.text.trim(),
                  'buyPrice': double.tryParse(buyPriceController.text) ?? 0,
                  'sellPrice': double.tryParse(sellPriceController.text) ?? 0,
                  'barcode': barcodeController.text.trim(),
                  'qty': int.tryParse(quantityController.text) ?? 0,
                  'category': finalCategory,
                });
                if (mounted) Navigator.pop(context);
              }
            },
            child: Text(isEdit ? 'حفظ التعديلات' : 'إضافة'),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    cameraController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('المنتجات')),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(children: [
        Padding(
          padding: const EdgeInsets.all(12.0),
          child: Column(children: [
            TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'ابحث بالاسم أو الباركود...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isNotEmpty ? IconButton(icon: const Icon(Icons.clear), onPressed: () => _searchController.clear()) : null,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(15)),
                filled: true,
              ),
            ),
            const SizedBox(height: 8),
            // قائمة واحدة فيها الأصناف + الأكثر مبيعا
            Row(children: [
              Expanded(
                flex: 2,
                child: DropdownMenu<String>(
                  initialSelection: _filterCategory,
                  label: const Text('تصفية حسب الصنف'),
                  enableFilter: true,
                  enableSearch: true,
                  requestFocusOnTap: true,
                  width: double.infinity,
                  menuHeight: 350,
                  dropdownMenuEntries: [
                    const DropdownMenuEntry(value: '', label: 'كل التصنيفات'),
                    const DropdownMenuEntry(value: 'TOP_SOLD', label: ' الأكثر مبيعا - من الأكثر للأقل'),

                    ..._allCategories.map((c) => DropdownMenuEntry(value: c, label: c)),
                  ],
                  onSelected: (val) {
                    if (val == 'TOP_SOLD') {
                      setState(() {
                        _filterCategory = null;
                        _sortBy = 'المنتجات الأكثر مبيعا';
                        _isLoading = true;
                      });
                      _loadProductsFromDb();
                    } else {
                      setState(() {
                        _filterCategory = (val == null || val.isEmpty) ? null : val;
                        _sortBy = 'الكل';
                      });
                      _filterProducts();
                      // لو كان مرتب بالأكثر مبيعا قبل كده، رجعو عادي
                      if (_sortBy != 'المنتجات الأكثر مبيعا') {
                        _loadProductsFromDb();
                      }
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              if (_sortBy == 'المنتجات الأكثر مبيعا')
                Chip(
                  label: const Text('الأكثر مبيعا', style: TextStyle(fontSize: 11)),
                  backgroundColor: Colors.orange.shade100,
                  deleteIcon: const Icon(Icons.close, size: 16),
                  onDeleted: () {
                    setState(() {
                      _sortBy = 'الكل';
                      _isLoading = true;
                    });
                    _loadProductsFromDb();
                  },
                ),
            ]),
          ]),
        ),
        if (_showScanner)
          Container(
            height: 220,
            margin: const EdgeInsets.all(8),
            decoration: BoxDecoration(border: Border.all(color: Colors.blue, width: 3), borderRadius: BorderRadius.circular(12)),
            child: Stack(alignment: Alignment.center, children: [
              ClipRRect(borderRadius: BorderRadius.circular(9), child: MobileScanner(controller: cameraController, onDetect: _onBarcodeDetect)),
              Container(width: 200, height: 200, decoration: BoxDecoration(border: Border.all(color: Colors.red, width: 2), borderRadius: BorderRadius.circular(12))),
              Positioned(top: 5, right: 5, child: CircleAvatar(backgroundColor: Colors.black54, child: IconButton(icon: const Icon(Icons.close, color: Colors.white, size: 20), onPressed: _stopScanning))),
            ]),
          ),
        Expanded(
          child: filteredProducts.isEmpty
              ? Center(child: Text(products.isEmpty ? 'لا توجد منتجات' : 'لا توجد نتائج'))
              : ListView.builder(
            itemCount: filteredProducts.length,
            itemBuilder: (context, index) {
              final product = filteredProducts[index];
              final qty = product['qty'] as int;
              final isLow = qty < 10;
              final isCritical = qty <= 2;
              final totalSold = product['total_sold'] as int;
              return Card(
                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                color: isLow ? (isCritical ? Colors.red.shade50 : Colors.orange.shade50) : null,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: isLow ? Colors.red : Colors.grey.shade300, width: isLow ? 1.5 : 0.5)),
                child: InkWell(
                  onTap: () => showProductDialog(product: product),
                  child: ListTile(
                    leading: _sortBy == 'المنتجات الأكثر مبيعا' ? CircleAvatar(backgroundColor: Colors.orange, child: Text('${index+1}', style: const TextStyle(color: Colors.white, fontSize: 12))) : null,
                    title: Text(product['name'], style: TextStyle(fontWeight: FontWeight.bold, color: isLow ? Colors.red.shade900 : null)),
                    subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('شراء: ${product['buyPrice']} | بيع: ${product['sellPrice']} ${totalSold > 0 ? "| مباع: $totalSold 🔥" : "| مباع: 0"}'),
                      Row(children: [
                        Text('باركود: ${product['barcode']} | ', style: const TextStyle(fontSize: 12)),
                        Text('كمية: $qty | ${product['category'] ?? 'عام'}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isLow ? Colors.red : Colors.green)),
                        if (isLow) ...[const SizedBox(width: 6), Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: Colors.red, borderRadius: BorderRadius.circular(6)), child: Text(qty == 0 ? 'نفذ' : 'ناقص', style: const TextStyle(color: Colors.white, fontSize: 10)))]
                      ]),
                    ]),
                    trailing: _sortBy == 'المنتجات الأكثر مبيعا' && totalSold > 0
                        ? Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: Colors.orange, borderRadius: BorderRadius.circular(12)), child: Text('$totalSold مباع', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)))
                        : const Icon(Icons.edit),
                  ),
                ),
              );
            },
          ),
        ),
      ]),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: FloatingActionButton.extended(onPressed: () => showProductDialog(), icon: const Icon(Icons.add, size: 32), label: const Text('إضافة منتج', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
    );
  }
}