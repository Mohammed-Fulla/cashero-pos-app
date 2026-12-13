import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:ui' as ui;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:intl/intl.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:screenshot/screenshot.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:gal/gal.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:audioplayers/audioplayers.dart';
import '../database_helper.dart';

class SalesScreen extends StatefulWidget {
  final int userId;
  final String username;
  final String role;

  const SalesScreen({
    super.key,
    required this.userId,
    required this.username,
    required this.role,
  });

  @override
  State<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends State<SalesScreen> {
  List<Map<String, dynamic>> products = [];
  List<Map<String, dynamic>> cart = [];
  List<Map<String, dynamic>> customers = [];
  List<Map<String, dynamic>> filteredProducts = [];

  TextEditingController searchController = TextEditingController();
  TextEditingController bankakRefController = TextEditingController();

  String _storeName = 'محلي';
  String _paymentType = 'cash';
  int? _selectedCustomerId;

  bool _isLoading = true;
  bool _isSaving = false;
  bool _isExtractingText = false;

  final FocusNode _searchFocus = FocusNode();

  final dbHelper = DatabaseHelper.instance;

  ScreenshotController screenshotController = ScreenshotController();

  final ImagePicker _picker = ImagePicker();
  final AudioPlayer _audioPlayer = AudioPlayer();

  MobileScannerController cameraController = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    facing: CameraFacing.back,
    torchEnabled: false,
    formats: [BarcodeFormat.all],
  );

  bool _showScanner = true;
  bool _isProcessingScan = false;
  bool _isTorchOn = false;

  Set<String> _scannedBarcodes = {};
  Timer? _scanDebounce;

  // رقم الفاتورة
  int _currentInvoiceNumber = 0;

  @override
  void initState() {
    super.initState();
    _initData();
  }

  Future<void> _playBeep() async {
    try {
      await _audioPlayer.play(
        AssetSource('sounds/beep.mp3'),
      );
    } catch (e) {
      // تجاهل الخطأ
    }
  }

  Future<void> _initData() async {
    if (Platform.isAndroid || Platform.isIOS) {
      await Permission.camera.request();
    }

    await _loadStoreName();
    await _loadProducts();
    await _loadCustomers();

    if (mounted) {
      setState(
            () => _isLoading = false,
      );
    }

    _searchFocus.requestFocus();
  }

  void _toggleScanner() {
    setState(
          () {
        _showScanner = !_showScanner;
        _isProcessingScan = false;
      },
    );
  }

  Future<void> _captureBankakReceipt() async {
    setState(
          () => _isExtractingText = true,
    );

    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 90,
      );

      if (image == null) {
        setState(
              () => _isExtractingText = false,
        );
        return;
      }

      final inputImage = InputImage.fromFilePath(
        image.path,
      );

      final textRecognizer = TextRecognizer();

      final RecognizedText recognizedText =
      await textRecognizer.processImage(inputImage);

      await textRecognizer.close();

      final fullText = recognizedText.text;

      final transactionId = _extractBankakTransactionId(fullText);

      if (transactionId != null) {
        setState(
              () => bankakRefController.text = transactionId,
        );

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'تم استخراج رقم العملية: $transactionId',
              ),
              backgroundColor: Colors.green,
            ),
          );
        }
      } else {
        if (mounted) {
          showDialog(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text(
                'لم يتم العثور على رقم العملية',
              ),
              content: SingleChildScrollView(
                child: Text(fullText),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('حسناً'),
                ),
              ],
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('خطأ: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(
              () => _isExtractingText = false,
        );
      }
    }
  }

  String? _extractBankakTransactionId(String text) {
    final patterns = [
      RegExp(
        r'رقم\s*العملية[:\s]*(\d{4,})',
        caseSensitive: false,
      ),
      RegExp(
        r'رقم\s*المرجع[:\s]*(\d{4,})',
        caseSensitive: false,
      ),
      RegExp(
        r'TXID[:\s]*(\d{4,})',
        caseSensitive: false,
      ),
      RegExp(r'(\d{8,})'),
    ];

    for (final pattern in patterns) {
      final match = pattern.firstMatch(text);
      if (match != null) {
        return match.group(1);
      }
    }

    return null;
  }

  Future<void> _onBarcodeDetect(BarcodeCapture capture) async {
    if (_isProcessingScan || !_showScanner) {
      return;
    }

    final code = capture.barcodes.firstOrNull?.rawValue;

    if (code == null || code.isEmpty) {
      return;
    }

    _scanDebounce?.cancel();

    _scanDebounce = Timer(
      const Duration(milliseconds: 300),
          () async {
        if (!mounted) {
          return;
        }

        setState(
              () => _isProcessingScan = true,
        );

        if (_scannedBarcodes.contains(code)) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'المنتج موجود في الفاتورة - زيد الكمية يدوياً',
                ),
                duration: Duration(milliseconds: 800),
              ),
            );
          }

          setState(
                () => _isProcessingScan = false,
          );

          return;
        }

        await _playBeep();

        try {
          final product = products.firstWhere(
                (p) => p['barcode'].toString() == code,
            orElse: () => {},
          );

          if (product.isNotEmpty) {
            addToCart(product, barcode: code);

            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'تمت إضافة: ${product['name']}',
                  ),
                  duration: const Duration(milliseconds: 500),
                ),
              );
            }
          } else {
            if (widget.role == 'admin') {
              final bool? addNew = await showDialog<bool>(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('منتج غير موجود'),
                  content: Text(
                    'الباركود $code غير مسجل. عايز تضيفه؟',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('لا'),
                    ),
                    ElevatedButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('نعم'),
                    ),
                  ],
                ),
              );

              if (addNew == true) {
                await _showAddProductDialog(code);
              }
            } else {
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('المنتج غير مسجل'),
                  ),
                );
              }
            }
          }
        } finally {
          await Future.delayed(
            const Duration(milliseconds: 500),
          );

          if (mounted) {
            setState(
                  () => _isProcessingScan = false,
            );
          }
        }
      },
    );
  }

  Future<void> _loadStoreName() async {
    _storeName = await dbHelper.getStoreName();

    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _loadProducts() async {
    final dbProducts = await dbHelper.getProducts();

    if (mounted) {
      setState(
            () {
          products = dbProducts.map((e) => e.toMap()).toList();
          filteredProducts = [];
        },
      );
    }
  }

  Future<void> _loadCustomers() async {
    final dbCustomers = await dbHelper.getCustomers();

    if (mounted) {
      setState(
            () => customers = dbCustomers,
      );
    }
  }

  Future<void> _showAddProductDialog(String barcode) async {
    final nameController = TextEditingController();
    final buyPriceController = TextEditingController();
    final sellPriceController = TextEditingController();
    final qtyController = TextEditingController();
    final categoryController = TextEditingController();

    return showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('إضافة منتج جديد'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: TextEditingController(text: barcode),
                decoration: const InputDecoration(
                  labelText: 'الباركود',
                ),
                enabled: false,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: 'اسم المنتج *',
                ),
                autofocus: true,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: buyPriceController,
                decoration: const InputDecoration(
                  labelText: 'سعر الشراء',
                ),
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: sellPriceController,
                decoration: const InputDecoration(
                  labelText: 'سعر البيع *',
                ),
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: qtyController,
                decoration: const InputDecoration(
                  labelText: 'الكمية *',
                ),
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: categoryController,
                decoration: const InputDecoration(
                  labelText: 'التصنيف',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            child: const Text('إلغاء'),
            onPressed: () => Navigator.pop(context),
          ),
          ElevatedButton(
            child: const Text('حفظ'),
            onPressed: () async {
              if (nameController.text.trim().isEmpty ||
                  sellPriceController.text.trim().isEmpty ||
                  qtyController.text.trim().isEmpty) {
                return;
              }

              final newProduct = {
                'barcode': barcode,
                'name': nameController.text.trim(),
                'buyPrice':
                double.tryParse(buyPriceController.text) ?? 0.0,
                'sellPrice':
                double.tryParse(sellPriceController.text) ?? 0.0,
                'qty': int.tryParse(qtyController.text) ?? 0,
                'category': categoryController.text.trim()
              };

              await dbHelper.database.then(
                    (db) => db.insert('products', newProduct),
              );

              await _loadProducts();

              final product = products.firstWhere(
                    (p) => p['barcode'] == barcode,
              );

              addToCart(product, barcode: barcode);

              Navigator.pop(context);
            },
          ),
        ],
      ),
    );
  }

  Future<Map<String, dynamic>?> _showAddCustomerDialog() async {
    final nameController = TextEditingController();
    final phoneController = TextEditingController();

    return showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('إضافة عميل جديد'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(
                labelText: 'اسم العميل *',
              ),
              autofocus: true,
            ),
            const SizedBox(height: 10),
            TextField(
              controller: phoneController,
              decoration: const InputDecoration(
                labelText: 'رقم التلفون',
                hintText: '12 رقم كحد أقصى',
                counterText: '',
              ),
              keyboardType: TextInputType.phone,
              maxLength: 12,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(12),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            child: const Text('إلغاء'),
            onPressed: () => Navigator.pop(context),
          ),
          ElevatedButton(
            child: const Text('حفظ'),
            onPressed: () async {
              if (nameController.text.trim().isEmpty) {
                return;
              }

              final phone = phoneController.text.trim();

              if (phone.isNotEmpty && phone.length > 12) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'رقم التلفون يجب ألا يزيد عن 12 رقم',
                    ),
                  ),
                );
                return;
              }

              final id = await dbHelper.insertCustomer(
                nameController.text.trim(),
                phone,
              );

              Navigator.pop(
                context,
                {
                  'id': id,
                  'name': nameController.text.trim(),
                  'phone': phone,
                },
              );
            },
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _scanDebounce?.cancel();
    searchController.dispose();
    bankakRefController.dispose();
    _searchFocus.dispose();
    cameraController.dispose();
    _audioPlayer.dispose();
    super.dispose();
  }

  double get total => cart.fold<double>(
    0,
        (sum, item) =>
    sum +
        ((item['sellPrice'] as num?)?.toDouble() ?? 0) *
            ((item['qty'] as num?)?.toInt() ?? 0),
  );

  void filterProducts(String query) {
    setState(
          () {
        filteredProducts = query.isEmpty
            ? []
            : products
            .where(
              (p) =>
          p['name']
              .toString()
              .toLowerCase()
              .contains(query.toLowerCase()) ||
              p['barcode'].toString().contains(query),
        )
            .toList();
      },
    );
  }

  void addToCart(Map<String, dynamic> product, {String? barcode}) {
    setState(
          () {
        int index = cart.indexWhere(
              (item) => item['id'] == product['id'],
        );

        final stock = (product['qty'] as num?)?.toInt() ?? 0;
        final code = barcode ?? product['barcode'].toString();

        if (index != -1) {
          return;
        } else {
          if (stock > 0) {
            cart.add(
              {...product, 'qty': 1},
            );
            _scannedBarcodes.add(code);
          } else if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('المنتج غير متوفر'),
              ),
            );
          }
        }

        searchController.clear();
        filteredProducts = [];
      },
    );
  }

  void updateQty(int id, int change) {
    setState(
          () {
        int index = cart.indexWhere(
              (item) => item['id'] == id,
        );

        if (index == -1) {
          return;
        }

        int newQty = cart[index]['qty'] + change;

        final productId = cart[index]['id'];
        final barcodeToRemove = cart[index]['barcode'].toString();

        final stock = (products.firstWhere(
              (p) => p['id'] == productId,
          orElse: () => {'qty': 0},
        )['qty'] as num?)?.toInt() ?? 0;

        if (newQty <= 0) {
          _scannedBarcodes.remove(barcodeToRemove);
          cart.removeAt(index);
        } else if (newQty <= stock) {
          cart[index]['qty'] = newQty;
        } else if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('الكمية المتوفرة $stock فقط'),
            ),
          );
        }
      },
    );
  }

  String _getCustomerName() => (_paymentType == 'credit' &&
      _selectedCustomerId != null)
      ? customers.firstWhere(
        (c) => c['id'] == _selectedCustomerId,
    orElse: () => {'name': 'عميل نقدي'},
  )['name']
      : 'عميل نقدي';

  String _getPaymentTypeText() => {
    'cash': 'نقدي',
    'credit': 'آجل',
    'bankak': 'دفع إلكتروني',
  }[_paymentType] ?? 'نقدي';

  String get _formattedInvoiceNumber =>
      '#${_currentInvoiceNumber.toString().padLeft(5, '0')}';

  String generateInvoiceText() {
    String invoice = '=== $_storeName ===\n';
    invoice += 'رقم الفاتورة: $_formattedInvoiceNumber\n';
    invoice += 'الكاشير: ${widget.username}\n';
    invoice +=
    'التاريخ: ${DateFormat('yyyy-MM-dd hh:mm a').format(DateTime.now())}\n';
    invoice += 'نوع الدفع: ${_getPaymentTypeText()}\n';

    if (_paymentType == 'bankak' &&
        bankakRefController.text.isNotEmpty) {
      invoice += 'رقم العملية: ${bankakRefController.text}\n';
    }

    invoice += 'العميل: ${_getCustomerName()}\n';
    invoice += '--------------------------------\n';
    invoice += '# | المنتج | الكمية | السعر | الاجمالي\n';
    invoice += '--------------------------------\n';

    int i = 1;

    for (var item in cart) {
      final price = (item['sellPrice'] as num?)?.toDouble() ?? 0;
      final qty = (item['qty'] as num?)?.toInt() ?? 0;
      invoice += '$i | ${item['name']} | $qty | $price | ${price * qty}\n';
      i++;
    }

    invoice +=
    '--------------------------------\nالإجمالي: ${total.toStringAsFixed(1)} جنيه\nشكراً لتعاملكم معنا';

    return invoice;
  }

  Widget buildInvoiceWidget() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(20),
      width: 500,
      child: Directionality(
        textDirection: ui.TextDirection.rtl,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _storeName,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'رقم الفاتورة: $_formattedInvoiceNumber',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'الكاشير: ${widget.username}',
              style: const TextStyle(fontSize: 10),
            ),
            Text(
              DateFormat('yyyy-MM-dd hh:mm a').format(DateTime.now()),
              style: const TextStyle(fontSize: 10),
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'الدفع: ${_getPaymentTypeText()}',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  'العميل: ${_getCustomerName()}',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            if (_paymentType == 'bankak' &&
                bankakRefController.text.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  'رقم العملية: ${bankakRefController.text}',
                  style: const TextStyle(fontSize: 10),
                ),
              ),
            const SizedBox(height: 8),
            Table(
              border: TableBorder.all(
                color: Colors.black,
                width: 0.7,
              ),
              columnWidths: const {
                0: FixedColumnWidth(28),
                1: FlexColumnWidth(3),
                2: FixedColumnWidth(42),
                3: FixedColumnWidth(52),
                4: FixedColumnWidth(62),
              },
              children: [
                TableRow(
                  decoration: const BoxDecoration(
                    color: Colors.black,
                  ),
                  children: [
                    _buildHeaderCell('#'),
                    _buildHeaderCell('المنتج'),
                    _buildHeaderCell('الكمية'),
                    _buildHeaderCell('السعر'),
                    _buildHeaderCell('الإجمالي'),
                  ],
                ),
                ...cart.asMap().entries.map(
                      (entry) {
                    int idx = entry.key + 1;
                    var item = entry.value;
                    final price =
                        (item['sellPrice'] as num?)?.toDouble() ?? 0;
                    final qty =
                        (item['qty'] as num?)?.toInt() ?? 0;
                    final lineTotal = price * qty;

                    return TableRow(
                      children: [
                        _buildBodyCell('$idx'),
                        _buildBodyCell(
                          item['name'].toString(),
                          alignLeft: true,
                        ),
                        _buildBodyCell('$qty'),
                        _buildBodyCell(
                          price.toStringAsFixed(0),
                        ),
                        _buildBodyCell(
                          lineTotal.toStringAsFixed(1),
                        ),
                      ],
                    );
                  },
                ).toList(),
                TableRow(
                  decoration: BoxDecoration(
                    color: Colors.grey.shade200,
                  ),
                  children: [
                    _buildBodyCell(''),
                    _buildBodyCell(''),
                    _buildBodyCell(''),
                    _buildBodyCell(
                      'المجموع',
                      isBold: true,
                    ),
                    _buildBodyCell(
                      total.toStringAsFixed(1),
                      isBold: true,
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Text(
              'شكراً لتعاملكم معنا',
              style: TextStyle(fontSize: 10),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderCell(String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: 6,
        horizontal: 2,
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.bold,
          fontSize: 10,
        ),
      ),
    );
  }

  Widget _buildBodyCell(
      String text, {
        bool isBold = false,
        bool alignLeft = false,
      }) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: 6,
        horizontal: 4,
      ),
      child: Text(
        text,
        textAlign: alignLeft ? TextAlign.right : TextAlign.center,
        style: TextStyle(
          fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
          fontSize: 10,
        ),
      ),
    );
  }

  Future<Uint8List?> _captureInvoiceImage() async {
    try {
      await Future.delayed(
        const Duration(milliseconds: 300),
      );

      final image = await screenshotController.captureFromWidget(
        MediaQuery(
          data: MediaQuery.of(context),
          child: Material(
            color: Colors.white,
            child: buildInvoiceWidget(),
          ),
        ),
        pixelRatio: 3.0,
        delay: const Duration(milliseconds: 100),
      );

      return image;
    } catch (e) {
      return null;
    }
  }

  Future<void> _saveInvoiceToGallery() async {
    final image = await _captureInvoiceImage();

    if (image != null) {
      try {
        await Gal.putImageBytes(
          image,
          name:
          "فاتورة_${_formattedInvoiceNumber}_${DateTime.now().millisecondsSinceEpoch}",
        );

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('تم حفظ الفاتورة ✅'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('خطأ: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  Future<void> _shareInvoiceAsImage() async {
    final image = await _captureInvoiceImage();

    if (image != null) {
      try {
        final directory = await getTemporaryDirectory();

        final imagePath =
            '${directory.path}/فاتورة_${_formattedInvoiceNumber}_${DateTime.now().millisecondsSinceEpoch}.png';

        final file = File(imagePath);

        await file.writeAsBytes(image);

        await Share.shareXFiles(
          [XFile(imagePath)],
          text: 'فاتورة $_formattedInvoiceNumber من $_storeName',
        );
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('خطأ: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  Future<void> printInvoice() async {
    final pdf = pw.Document();

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.roll57,
        margin: const pw.EdgeInsets.all(6),
        build: (pw.Context context) {
          return pw.Directionality(
            textDirection: pw.TextDirection.rtl,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Text(
                  _storeName,
                  style: pw.TextStyle(
                    fontSize: 14,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  'رقم الفاتورة: $_formattedInvoiceNumber',
                  style: pw.TextStyle(
                    fontSize: 11,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  'الكاشير: ${widget.username}',
                  style: const pw.TextStyle(fontSize: 9),
                ),
                pw.Text(
                  DateFormat('yyyy-MM-dd hh:mm a')
                      .format(DateTime.now()),
                  style: const pw.TextStyle(fontSize: 9),
                ),
                pw.Text(
                  'الدفع: ${_getPaymentTypeText()} | العميل: ${_getCustomerName()}',
                  style: const pw.TextStyle(fontSize: 9),
                ),
                if (_paymentType == 'bankak' &&
                    bankakRefController.text.isNotEmpty)
                  pw.Text(
                    'رقم العملية: ${bankakRefController.text}',
                    style: const pw.TextStyle(fontSize: 9),
                  ),
                pw.SizedBox(height: 6),
                pw.Table(
                  border: pw.TableBorder.all(width: 0.6),
                  columnWidths: {
                    0: const pw.FixedColumnWidth(20),
                    1: const pw.FlexColumnWidth(3),
                    2: const pw.FixedColumnWidth(30),
                    3: const pw.FixedColumnWidth(40),
                    4: const pw.FixedColumnWidth(45),
                  },
                  children: [
                    pw.TableRow(
                      decoration: const pw.BoxDecoration(
                        color: PdfColors.black,
                      ),
                      children: [
                        _pdfHeader('م'),
                        _pdfHeader('المنتج'),
                        _pdfHeader('الكمية'),
                        _pdfHeader('السعر'),
                        _pdfHeader('الاجمالي'),
                      ],
                    ),
                    ...cart.asMap().entries.map(
                          (e) {
                        var item = e.value;
                        final price =
                            (item['sellPrice'] as num?)?.toDouble() ?? 0;
                        final qty =
                            (item['qty'] as num?)?.toInt() ?? 0;

                        return pw.TableRow(
                          children: [
                            _pdfCell('${e.key + 1}'),
                            _pdfCell(item['name'].toString()),
                            _pdfCell('$qty'),
                            _pdfCell(price.toStringAsFixed(0)),
                            _pdfCell(
                              (price * qty).toStringAsFixed(1),
                            ),
                          ],
                        );
                      },
                    ),
                    pw.TableRow(
                      decoration: const pw.BoxDecoration(
                        color: PdfColors.grey300,
                      ),
                      children: [
                        _pdfCell(''),
                        _pdfCell(''),
                        _pdfCell(''),
                        _pdfCell('المجموع', bold: true),
                        _pdfCell(
                          total.toStringAsFixed(1),
                          bold: true,
                        ),
                      ],
                    ),
                  ],
                ),
                pw.SizedBox(height: 8),
                pw.Text(
                  'شكراً لتعاملكم معنا',
                  style: const pw.TextStyle(fontSize: 9),
                ),
              ],
            ),
          );
        },
      ),
    );

    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdf.save(),
      name: 'فاتورة_$_formattedInvoiceNumber',
    );
  }

  pw.Widget _pdfHeader(String t) => pw.Padding(
    padding: const pw.EdgeInsets.all(4),
    child: pw.Text(
      t,
      textAlign: pw.TextAlign.center,
      style: pw.TextStyle(
        color: PdfColors.white,
        fontWeight: pw.FontWeight.bold,
        fontSize: 8,
      ),
    ),
  );

  pw.Widget _pdfCell(String t, {bool bold = false}) => pw.Padding(
    padding: const pw.EdgeInsets.all(4),
    child: pw.Text(
      t,
      textAlign: pw.TextAlign.center,
      style: pw.TextStyle(
        fontWeight:
        bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        fontSize: 8,
      ),
    ),
  );

  Future<void> showInvoiceDialog() async {
    bool isSavingLocal = false;
    bool isSharingLocal = false;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            'الفاتورة $_formattedInvoiceNumber',
            textAlign: TextAlign.center,
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Screenshot(
                  controller: screenshotController,
                  child: buildInvoiceWidget(),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        icon: const Icon(Icons.print, size: 18),
                        label: const Text(
                          'طباعة',
                          style: TextStyle(fontSize: 11),
                        ),
                        onPressed: () async {
                          Navigator.pop(context);
                          await printInvoice();
                        },
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            vertical: 10,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: ElevatedButton.icon(
                        icon: isSavingLocal
                            ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                          ),
                        )
                            : const Icon(Icons.save_alt, size: 18),
                        label: const Text(
                          'حفظ',
                          style: TextStyle(fontSize: 11),
                        ),
                        onPressed: isSavingLocal
                            ? null
                            : () async {
                          setDialogState(
                                () => isSavingLocal = true,
                          );
                          await _saveInvoiceToGallery();
                          setDialogState(
                                () => isSavingLocal = false,
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            vertical: 10,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: ElevatedButton.icon(
                        icon: isSharingLocal
                            ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                            : const Icon(Icons.share, size: 18),
                        label: const Text(
                          'مشاركة',
                          style: TextStyle(fontSize: 11),
                        ),
                        onPressed: isSharingLocal
                            ? null
                            : () async {
                          setDialogState(
                                () => isSharingLocal = true,
                          );
                          await _shareInvoiceAsImage();
                          setDialogState(
                                () => isSharingLocal = false,
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            vertical: 10,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Center(
                  child: SizedBox(
                    width: 130,
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(context),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                      child: const Text(
                        'تم',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [],
        ),
      ),
    );
  }

  Future<bool?> _showPaymentDialog() async {
    String tempPayment = _paymentType;
    int? tempCustomer = _selectedCustomerId;

    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('اختر طريقة الدفع'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: tempPayment,
                  decoration: const InputDecoration(
                    labelText: 'طريقة الدفع',
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'cash',
                      child: Text('نقدي'),
                    ),
                    DropdownMenuItem(
                      value: 'credit',
                      child: Text('آجل'),
                    ),
                    DropdownMenuItem(
                      value: 'bankak',
                      child: Text('دفع إلكتروني'),
                    ),
                  ],
                  onChanged: (val) => setDialogState(
                        () => tempPayment = val!,
                  ),
                ),
                if (tempPayment == 'credit') ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          value: tempCustomer,
                          decoration: const InputDecoration(
                            labelText: 'اختر العميل *',
                          ),
                          items: customers
                              .where(
                                (c) => c['name'] != 'عميل نقدي',
                          )
                              .map(
                                (c) => DropdownMenuItem(
                              value: c['id'] as int,
                              child: Text(c['name']),
                            ),
                          )
                              .toList(),
                          onChanged: (val) => setDialogState(
                                () => tempCustomer = val,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.person_add,
                          color: Colors.green,
                        ),
                        tooltip: 'اضافة عميل',
                        onPressed: () async {
                          final newCustomer =
                          await _showAddCustomerDialog();

                          if (newCustomer != null) {
                            await _loadCustomers();

                            setDialogState(
                                  () => tempCustomer = newCustomer['id'],
                            );
                          }
                        },
                      ),
                    ],
                  ),
                ],
                if (tempPayment == 'bankak') ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: bankakRefController,
                    decoration: InputDecoration(
                      labelText: 'رقم العملية *',
                      hintText: 'صور الاشعار',
                      suffixIcon: _isExtractingText
                          ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                        ),
                      )
                          : IconButton(
                        icon: const Icon(
                          Icons.camera_alt,
                          color: Colors.green,
                        ),
                        onPressed: _captureBankakReceipt,
                      ),
                    ),
                    keyboardType: TextInputType.number,
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              child: const Text('إلغاء'),
              onPressed: () => Navigator.pop(context, false),
            ),
            ElevatedButton(
              child: const Text('تأكيد'),
              onPressed: () {
                if (tempPayment == 'credit' &&
                    tempCustomer == null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('اختر العميل'),
                    ),
                  );
                  return;
                }

                if (tempPayment == 'bankak' &&
                    bankakRefController.text.trim().isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('ادخل رقم العملية'),
                    ),
                  );
                  return;
                }

                setState(
                      () {
                    _paymentType = tempPayment;
                    _selectedCustomerId = tempCustomer;
                  },
                );

                Navigator.pop(context, true);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> checkout() async {
    if (cart.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('السلة فارغه'),
        ),
      );
      return;
    }

    final confirmed = await _showPaymentDialog();

    if (confirmed != true) {
      return;
    }

    setState(
          () => _isSaving = true,
    );

    try {
      int newId = await dbHelper.insertSale(
        userId: widget.userId,
        total: total,
        paymentType: _paymentType,
        cart: cart,
        customerId: _selectedCustomerId,
        customerName: _getCustomerName(),
        cashierName: widget.username,
        bankakRef: _paymentType == 'bankak'
            ? bankakRefController.text
            : null,
      );

      setState(
            () => _currentInvoiceNumber = newId,
      );

      await showInvoiceDialog();

      setState(
            () {
          cart.clear();
          _scannedBarcodes.clear();
          _paymentType = 'cash';
          _selectedCustomerId = null;
          bankakRefController.clear();
        },
      );

      await _loadProducts();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('خطأ: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(
              () => _isSaving = false,
        );
      }
    }
  }

  bool get canCheckout => !_isSaving && cart.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).primaryColor;

    return Scaffold(
      appBar: AppBar(
        title: Text('نقطة البيع - $_storeName'),
        actions: [
          IconButton(
            icon: Icon(
              _showScanner ? Icons.camera_alt : Icons.qr_code_scanner,
            ),
            onPressed: _toggleScanner,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
        child: CircularProgressIndicator(),
      )
          : SingleChildScrollView(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                controller: searchController,
                focusNode: _searchFocus,
                decoration: InputDecoration(
                  hintText: 'ابحث بالاسم أو الباركود...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: searchController.text.isNotEmpty
                      ? IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () {
                      searchController.clear();
                      filterProducts('');
                    },
                  )
                      : null,
                  filled: true,
                ),
                onChanged: filterProducts,
                onSubmitted: (value) {
                  if (value.isNotEmpty &&
                      filteredProducts.length == 1) {
                    addToCart(filteredProducts.first);
                  }
                },
              ),
            ),
            if (_showScanner)
              Card(
                margin: const EdgeInsets.symmetric(
                  horizontal: 12,
                ),
                child: SizedBox(
                  height: 280,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: MobileScanner(
                          controller: cameraController,
                          onDetect: _onBarcodeDetect,
                        ),
                      ),
                      Container(
                        width: 250,
                        height: 250,
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: primary,
                            width: 3,
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      Positioned(
                        top: 8,
                        right: 8,
                        child: CircleAvatar(
                          backgroundColor: Colors.black54,
                          child: IconButton(
                            icon: const Icon(
                              Icons.close,
                              color: Colors.white,
                            ),
                            onPressed: _toggleScanner,
                          ),
                        ),
                      ),
                      Positioned(
                        top: 8,
                        left: 8,
                        child: CircleAvatar(
                          backgroundColor: Colors.black54,
                          child: IconButton(
                            icon: Icon(
                              _isTorchOn
                                  ? Icons.flash_on
                                  : Icons.flash_off,
                              color: Colors.white,
                            ),
                            onPressed: () {
                              cameraController.toggleTorch();
                              setState(
                                    () => _isTorchOn = !_isTorchOn,
                              );
                            },
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black54.withOpacity(0.8),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            'امسح باركود المنتج',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (filteredProducts.isNotEmpty)
              SizedBox(
                height: 160,
                child: ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: filteredProducts.length,
                  itemBuilder: (context, index) {
                    final product = filteredProducts[index];
                    final qty =
                        (product['qty'] as num?)?.toInt() ?? 0;

                    return Card(
                      margin: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      child: ListTile(
                        title: Text(
                          product['name'],
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          'السعر: ${product['sellPrice']} جنيه | متوفر: $qty',
                        ),
                        trailing: IconButton(
                          icon: Icon(
                            Icons.add_circle,
                            size: 30,
                            color: qty > 0 ? primary : Colors.grey,
                          ),
                          onPressed: qty > 0
                              ? () => addToCart(product)
                              : null,
                        ),
                        onTap: qty > 0
                            ? () => addToCart(product)
                            : null,
                      ),
                    );
                  },
                ),
              ),
            Card(
              margin: const EdgeInsets.all(12),
              child: Column(
                children: [
                  ListTile(
                    title: const Text(
                      'الفاتورة',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                    trailing: Chip(
                      label: Text('${cart.length} منتج'),
                    ),
                  ),
                  SizedBox(
                    height: 250,
                    child: cart.isEmpty
                        ? const Center(
                      child: Text(
                        'امسح الباركود أو ابحث لإضافة منتجات',
                      ),
                    )
                        : ListView.builder(
                      itemCount: cart.length,
                      itemBuilder: (context, index) {
                        final item = cart[index];
                        final price =
                            (item['sellPrice'] as num?)
                                ?.toDouble() ??
                                0;
                        final qty =
                            (item['qty'] as num?)?.toInt() ?? 0;

                        return ListTile(
                          title: Text(item['name']),
                          subtitle: Text(
                            '$price × $qty = ${price * qty} جنيه',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: Icon(
                                  Icons
                                      .remove_circle_outline,
                                  color: Colors.red.shade400,
                                ),
                                onPressed: () => updateQty(
                                  item['id'],
                                  -1,
                                ),
                              ),
                              Text(
                                '$qty',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              IconButton(
                                icon: Icon(
                                  Icons.add_circle_outline,
                                  color:
                                  Colors.green.shade600,
                                ),
                                onPressed: () => updateQty(
                                  item['id'],
                                  1,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Theme.of(context).scaffoldBackgroundColor,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.05),
                    blurRadius: 10,
                    offset: const Offset(0, -2),
                  ),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'الإجمالي',
                        style: TextStyle(
                          color: Colors.black54,
                        ),
                      ),
                      Text(
                        '${total.toStringAsFixed(1)} جنيه',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: primary,
                        ),
                      ),
                    ],
                  ),
                  ElevatedButton.icon(
                    onPressed: canCheckout ? checkout : null,
                    icon: _isSaving
                        ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                        : const Icon(Icons.check_circle),
                    label: const Text('تم البيع'),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 14,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}