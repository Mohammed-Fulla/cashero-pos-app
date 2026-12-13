class Product {
  final int? id;
  final String name;
  final double buyPrice;
  final double sellPrice;
  final String barcode; // بقى مطلوب بدون ؟
  final int qty;
  final String category;

  Product({
    this.id,
    required this.name,
    required this.buyPrice,
    required this.sellPrice,
    required this.barcode, // بقى required
    required this.qty,
    required this.category, // بقت required برضو
  });

  // نفس الـ validation القبيل لكن الباركود بقى إجباري
  static String? validateName(String? v) {
    if (v == null || v.trim().isEmpty) return 'حقل اسم المنتج مطلوب';
    if (v.trim().length < 2) return 'خطأ: اسم المنتج قصير جدا';
    if (RegExp(r'^[0-9]+$').hasMatch(v.trim())) return 'خطأ: اسم المنتج حروف فقط، لا يمكن ارقام فقط';
    return null;
  }

  static String? validatePrice(String? v, String label) {
    if (v == null || v.trim().isEmpty) return 'حقل $label مطلوب';
    if (double.tryParse(v) == null) return 'خطأ: $label يجب ان يكون ارقام فقط';
    if (double.parse(v) <= 0) return 'خطأ: $label يجب ان يكون اكبر من صفر';
    return null;
  }

  static String? validateQty(String? v) {
    if (v == null || v.trim().isEmpty) return 'حقل الكمية مطلوب';
    if (int.tryParse(v) == null) return 'خطأ: الكمية ارقام صحيحة فقط';
    return null;
  }

  static String? validateBarcode(String? v) {
    if (v == null || v.trim().isEmpty) return 'حقل الباركود مطلوب';
    if (!RegExp(r'^[0-9]+$').hasMatch(v.trim())) return 'خطأ: الباركود ارقام فقط';
    if (v.trim().length < 4) return 'خطأ: الباركود قصير جدا';
    return null;
  }

  static String? validateCategory(String? v) {
    if (v == null || v.isEmpty) return 'حقل الفئة مطلوب';
    return null;
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'buyPrice': buyPrice,
      'sellPrice': sellPrice,
      'barcode': barcode,
      'qty': qty,
      'category': category,
    };
  }

  factory Product.fromMap(Map<String, dynamic> map) {
    return Product(
      id: map['id'] as int?,
      name: map['name'] as String,
      buyPrice: (map['buyPrice'] as num).toDouble(),
      sellPrice: (map['sellPrice'] as num).toDouble(),
      barcode: map['barcode'] as String, // بقى String عادي ما nullable
      qty: (map['qty'] as num).toInt(),
      category: map['category'] as String,
    );
  }
}