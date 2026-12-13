import 'package:flutter/material.dart';
import '../database_helper.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'dart:io';

class AccountsScreen extends StatefulWidget {
  final int initialTab;
  final bool isCashierMode; // <--- جديد
  const AccountsScreen({super.key, this.initialTab = 0, this.isCashierMode = false});

  @override
  State<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends State<AccountsScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final dbHelper = DatabaseHelper.instance;
  final ImagePicker _picker = ImagePicker();

  List<Map<String, dynamic>> customersWithDebts = [];
  List<Map<String, dynamic>> sales = [];
  List<Map<String, dynamic>> filteredSales = [];
  List<Map<String, dynamic>> cashiers = [];
  List<Map<String, dynamic>> cashierStats = [];

  double totalDebts = 0;
  double totalSalesToday = 0;
  double totalSalesMonth = 0;
  int invoicesCount = 0;
  int debtorsCount = 0;
  bool _isLoading = true;
  bool _isExtractingText = false;

  String? _selectedCashierFilter;
  String? _selectedPaymentFilter = 'الكل';

  @override
  void initState() {
    super.initState();
    // لو كاشير: تاب واحد بس، لو ادمن: 4 تـابـات
    _tabController = TabController(
        length: widget.isCashierMode ? 1 : 4,
        vsync: this,
        initialIndex: widget.isCashierMode ? 0 : widget.initialTab
    );
    _tabController.addListener(() { if (mounted) setState(() {}); });
    _loadData();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        dbHelper.getCustomers(), dbHelper.getInvoices(), dbHelper.getTodaySales(),
        dbHelper.getMonthSales(), dbHelper.getTotalDebts(), dbHelper.getInvoicesCount(),
        dbHelper.getDebtorsCount(), dbHelper.getCashiers(), dbHelper.getCashierStats(),
      ]);
      final allCustomers = results[0] as List<Map<String, dynamic>>;
      final debtors = allCustomers.where((c) => (c['balance'] as num) > 0.01).toList();
      final allSales = results[1] as List<Map<String, dynamic>>;
      if (mounted) {
        setState(() {
          customersWithDebts = debtors;
          sales = allSales;
          _applyFilters();
          totalSalesToday = results[2] as double;
          totalSalesMonth = results[3] as double;
          totalDebts = results[4] as double;
          invoicesCount = results[5] as int;
          debtorsCount = results[6] as int;
          cashiers = results[7] as List<Map<String, dynamic>>;
          cashierStats = results[8] as List<Map<String, dynamic>>;
          _isLoading = false;
        });
      }
    } catch (e) {
      print('خطأ في تحميل البيانات: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _applyFilters() {
    List<Map<String, dynamic>> temp = sales;
    if (_selectedCashierFilter!= null && _selectedCashierFilter!= 'الكل') {
      temp = temp.where((s) => s['cashier_name'] == _selectedCashierFilter).toList();
    }
    if (_selectedPaymentFilter!= null && _selectedPaymentFilter!= 'الكل') {
      if (_selectedPaymentFilter == 'نقدي') temp = temp.where((s) => s['payment_type'] == 'cash').toList();
      if (_selectedPaymentFilter == 'آجل') temp = temp.where((s) => s['payment_type'] == 'credit').toList();
      if (_selectedPaymentFilter == 'دفع إلكتروني') temp = temp.where((s) => s['payment_type'] == 'bankak').toList();
      if (_selectedPaymentFilter == 'سداد دين') temp = temp.where((s) => _isDebtPayment(s)).toList();
    }
    setState(() => filteredSales = temp);
  }

  bool _isDebtPayment(Map sale) => sale['customer_name'].toString().contains('سداد دين');

  String? _extractBankakTransactionId(String text) {
    final patterns = [
      RegExp(r'رقم\s*العملية[:\s]*(\d{4,})', caseSensitive: false),
      RegExp(r'رقم\s*المرجع[:\s]*(\d{4,})', caseSensitive: false),
      RegExp(r'TXID[:\s]*(\d{4,})', caseSensitive: false),
      RegExp(r'TX[:\s]*(\d{4,})', caseSensitive: false),
      RegExp(r'(\d{8,})'),
    ];
    for (final pattern in patterns) {
      final match = pattern.firstMatch(text);
      if (match!= null) return match.group(1);
    }
    return null;
  }

  Future<void> _showInvoiceDetails(Map<String, dynamic> sale) async {
    final theme = Theme.of(context);
    final saleId = sale['id'];
    final items = await dbHelper.getSaleItems(saleId);
    final isDebt = _isDebtPayment(sale);
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        elevation: 8,
        title: Row(children: [
          Icon(isDebt? Icons.payments : Icons.receipt, color: isDebt? Colors.purple : theme.primaryColor),
          const SizedBox(width: 8), Text('فاتورة #${sale['id']}'),
        ]),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('الكاشير: ${sale['cashier_name']?? 'غير معروف'}', style: const TextStyle(fontWeight: FontWeight.bold)),
                Text('العميل: ${sale['customer_name']}'),
                Text('التاريخ: ${DateFormat('yyyy-MM-dd hh:mm a').format(DateTime.parse(sale['date']))}'),
                Text('نوع الدفع: ${_getPaymentTypeText(sale)}'),
                if (sale['bankak_ref']!= null && sale['bankak_ref'].toString().isNotEmpty)
                  Text('رقم العملية: ${sale['bankak_ref']}', style: TextStyle(color: theme.primaryColor)),
                const Divider(),
                if(!isDebt)...[
                  const Text('المنتجات:', style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  if (items.isEmpty) const Text('لا توجد تفاصيل')
                  else...items.map((item) => Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      Expanded(child: Text('${item['name']}')),
                      Text('${item['qty']} × ${item['price']} = ${(item['qty'] * item['price']).toStringAsFixed(1)} ج'),
                    ]),
                  )),
                  const Divider(),
                ],
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text(isDebt? 'المبلغ المسدد:' : 'الإجمالي:', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  Text('${(sale['total'] as num).toStringAsFixed(1)} جنيه', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: isDebt? Colors.purple : const Color(0xFF10B981))),
                ]),
              ],
            ),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text('إغلاق', style: TextStyle(color: theme.primaryColor)))],
      ),
    );
  }

  String _getPaymentTypeText(Map sale) {
    if(_isDebtPayment(sale) && sale['payment_type'] == 'cash') return 'سداد نقدي';
    if(_isDebtPayment(sale) && sale['payment_type'] == 'bankak') return 'سداد إلكتروني';
    return {'cash': 'نقدي', 'credit': 'آجل', 'bankak': 'دفع إلكتروني'}[sale['payment_type']]?? 'غير معروف';
  }

  Future<void> _showCustomerDetails(Map<String, dynamic> customer) async {
    final theme = Theme.of(context);
    final customerId = customer['id'];
    final allInvoices = await dbHelper.getInvoices(customerId: customerId);
    final creditSales = allInvoices.where((s) => s['payment_type'] == 'credit').toList();
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: Text('تفاصيل دين: ${customer['name']}'),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('المبلغ المتبقي: ${(customer['balance'] as num).toStringAsFixed(1)} جنيه', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.red)),
              Text('الهاتف: ${customer['phone']?? 'غير مسجل'}'),
              const Divider(),
              const Text('الفواتير الآجلة:', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              if (creditSales.isEmpty) const Text('لا توجد فواتير آجلة')
              else SizedBox(height: 250, child: ListView.builder(shrinkWrap: true, itemCount: creditSales.length, itemBuilder: (c, index) {
                final sale = creditSales[index];
                return ListTile(dense: true, title: Text('فاتورة #${sale['id']} - ${sale['cashier_name']?? '---'}'), subtitle: Text(DateFormat('yyyy-MM-dd hh:mm a').format(DateTime.parse(sale['date']))), trailing: Text('${(sale['total'] as num).toStringAsFixed(1)} ج', style: const TextStyle(fontWeight: FontWeight.bold)), onTap: () => _showInvoiceDetails(sale));
              })),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text('إغلاق', style: TextStyle(color: theme.primaryColor))),
          ElevatedButton(onPressed: () { Navigator.pop(ctx); _addPayment(customerId, customer['name'], (customer['balance'] as num).toDouble()); }, child: const Text('سداد')),
        ],
      ),
    );
  }

  Future<void> _addPayment(int customerId, String clientName, double oldAmount) async {
    final theme = Theme.of(context);
    final controller = TextEditingController(text: oldAmount.toStringAsFixed(1));
    final refController = TextEditingController();
    String paymentMethod = 'cash';

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (context, setDialogState) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: Text('سداد دين: $clientName'),
        content: SingleChildScrollView(child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('المبلغ المتبقي: ${oldAmount.toStringAsFixed(1)} جنيه', style: const TextStyle(fontSize: 16)),
            const SizedBox(height: 16),
            TextField(controller: controller, keyboardType: TextInputType.number, autofocus: true, decoration: const InputDecoration(labelText: 'المبلغ المسدد', border: OutlineInputBorder(), suffixText: 'جنيه')),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              value: paymentMethod,
              decoration: const InputDecoration(labelText: 'طريقة الدفع', border: OutlineInputBorder()),
              items: const [
                DropdownMenuItem(value: 'cash', child: Text('نقدي')),
                DropdownMenuItem(value: 'bankak', child: Text('دفع إلكتروني')),
              ],
              onChanged: (val) => setDialogState(() => paymentMethod = val!),
            ),
            if(paymentMethod == 'bankak')...[
              const SizedBox(height: 16),
              TextField(
                controller: refController,
                decoration: InputDecoration(
                    labelText: 'رقم العملية *',
                    hintText: 'صور الاشعار او اكتبو',
                    suffixIcon: _isExtractingText? const Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator(strokeWidth: 2))
                        : IconButton(icon: Icon(Icons.camera_alt, color: theme.primaryColor), onPressed: () async {
                      setDialogState(() => _isExtractingText = true);
                      final XFile? image = await _picker.pickImage(source: ImageSource.camera, imageQuality: 90);
                      if(image!= null){
                        final inputImage = InputImage.fromFilePath(image.path);
                        final textRecognizer = TextRecognizer();
                        final RecognizedText recognizedText = await textRecognizer.processImage(inputImage);
                        await textRecognizer.close();
                        final transactionId = _extractBankakTransactionId(recognizedText.text);
                        if(transactionId!= null){
                          refController.text = transactionId;
                          _showMsg('تم استخراج: $transactionId');
                        } else {
                          _showMsg('لم يتم العثور على رقم العملية');
                        }
                      }
                      setDialogState(() => _isExtractingText = false);
                    })
                ),
                keyboardType: TextInputType.number,
              )
            ]
          ],
        )),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text('إلغاء', style: TextStyle(color: theme.primaryColor))),
          ElevatedButton(
            onPressed: () {
              double paid = double.tryParse(controller.text)?? 0;
              if (paid <= 0) { _showMsg('أدخل مبلغ صحيح'); return; }
              if (paid > oldAmount) { _showMsg('المبلغ أكبر من الدين'); return; }
              if (paymentMethod == 'bankak' && refController.text.trim().isEmpty) { _showMsg('ادخل رقم العملية'); return; }
              Navigator.pop(ctx, {'amount': paid, 'type': paymentMethod, 'ref': refController.text.trim()});
            },
            child: const Text('سداد'),
          ),
        ],
      )),
    );

    if (result!= null) {
      double paid = result['amount'];
      String type = result['type'];
      String ref = result['ref']?? '';
      await dbHelper.updateCustomerBalance(customerId, -paid);
      await dbHelper.insertSale(
        userId: 1, total: paid, paymentType: type, cart: [],
        customerId: customerId, customerName: 'سداد دين: $clientName',
        cashierName: 'admin', bankakRef: type == 'bankak'? ref : null,
      );
      _showMsg('تم سداد ${paid.toStringAsFixed(1)} جنيه');
      _loadData();
    }
  }

  void _showMsg(String msg) { if (mounted) { ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg))); } }
  @override
  void dispose() { _tabController.dispose(); super.dispose(); }

  Color _getCardColor(Map sale) {
    if (_isDebtPayment(sale)) return const Color(0xFFF3E5F5);
    switch (sale['payment_type']) {
      case 'cash': return const Color(0xFFE8F5E9);
      case 'bankak': return const Color(0xFFE3F2FD);
      case 'credit': return const Color(0xFFFFF3E0);
      default: return Colors.white;
    }
  }

  Color _getAvatarColor(Map sale) {
    if (_isDebtPayment(sale)) return Colors.purple;
    switch (sale['payment_type']) {
      case 'cash': return const Color(0xFF10B981);
      case 'bankak': return const Color(0xFF1976D2);
      case 'credit': return Colors.orange;
      default: return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.primaryColor;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isCashierMode ? 'الديون - سداد' : 'الحسابات'),
        backgroundColor: primary,
        foregroundColor: Colors.white,
        // لو كاشير: ما تظهر تـابـات نهائي
        bottom: widget.isCashierMode
            ? null
            : TabBar(
            controller: _tabController,
            isScrollable: true,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Colors.white,
            tabs: const [
              Tab(icon: Icon(Icons.bar_chart), text: 'التقارير'),
              Tab(icon: Icon(Icons.money_off), text: 'الديون'),
              Tab(icon: Icon(Icons.history), text: 'المبيعات'),
              Tab(icon: Icon(Icons.analytics), text: 'الكاشيرات'),
            ]
        ),
      ),
      // لو كاشير: اعرض الديون مباشرة
      body: widget.isCashierMode
          ? _buildDebtsTab()
          : TabBarView(controller: _tabController, children: [_buildReportsTab(), _buildDebtsTab(), _buildSalesTab(), _buildCashiersTab()]),
    );
  }

  Widget _buildReportsTab() {
    final theme = Theme.of(context);
    return _isLoading? Center(child: CircularProgressIndicator(color: theme.primaryColor))
        : RefreshIndicator(onRefresh: _loadData, child: ListView(padding: const EdgeInsets.all(16), children: [
      _buildStatCard('مبيعات اليوم', '${totalSalesToday.toStringAsFixed(1)} جنيه', Icons.today, const Color(0xFF10B981)),
      const SizedBox(height: 12),
      _buildStatCard('مبيعات الشهر', '${totalSalesMonth.toStringAsFixed(1)} جنيه', Icons.calendar_month, theme.primaryColor),
      const SizedBox(height: 12),
      _buildStatCard('إجمالي الديون', '${totalDebts.toStringAsFixed(1)} جنيه', Icons.warning, Colors.red),
      const SizedBox(height: 24),
      Text('إحصائيات سريعة', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: theme.primaryColor)),
      const SizedBox(height: 8),
      Card(color: Colors.white, child: ListTile(leading: Icon(Icons.receipt_long, color: theme.primaryColor), title: const Text('عدد الفواتير'), trailing: Text('$invoicesCount', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)))),
      Card(color: Colors.white, child: ListTile(leading: Icon(Icons.people, color: theme.primaryColor), title: const Text('عدد المدين'), trailing: Text('$debtorsCount', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)))),
    ]));
  }

  Widget _buildDebtsTab() {
    final theme = Theme.of(context);
    return _isLoading? Center(child: CircularProgressIndicator(color: theme.primaryColor))
        : customersWithDebts.isEmpty? const Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(Icons.check_circle, size: 64, color: Color(0xFF10B981)), SizedBox(height: 16), Text('لا توجد ديون', style: TextStyle(fontSize: 18))]))
        : RefreshIndicator(onRefresh: _loadData, child: ListView.builder(padding: const EdgeInsets.all(8), itemCount: customersWithDebts.length, itemBuilder: (ctx, index) {
      final customer = customersWithDebts[index]; final amount = (customer['balance'] as num).toDouble();
      return Card(color: Colors.white, margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 8), child: Padding(padding: const EdgeInsets.all(12), child: Row(children: [
        CircleAvatar(backgroundColor: Colors.red.shade100, child: const Icon(Icons.person, color: Colors.red)),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(customer['name'], style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)), const SizedBox(height: 4), Text('الهاتف: ${customer['phone']?? '---'}', style: const TextStyle(fontSize: 12, color: Colors.grey))])),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('${amount.toStringAsFixed(1)} جنيه', style: const TextStyle(fontSize: 18, color: Colors.red, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Row(mainAxisSize: MainAxisSize.min, children: [
            OutlinedButton(onPressed: () => _showCustomerDetails(customer), child: Text('تفاصيل', style: TextStyle(color: theme.primaryColor))),
            const SizedBox(width: 8),
            ElevatedButton.icon(onPressed: () => _addPayment(customer['id'], customer['name'], amount), icon: const Icon(Icons.payments, size: 16), label: const Text('سداد')),
          ]),
        ]),
      ])));
    }));
  }

  Widget _buildSalesTab() {
    final theme = Theme.of(context);
    return _isLoading? Center(child: CircularProgressIndicator(color: theme.primaryColor))
        : Column(children: [
      Padding(padding: const EdgeInsets.all(8.0), child: Row(children: [
        Expanded(child: DropdownButtonFormField<String>(value: _selectedCashierFilter, decoration: InputDecoration(labelText: 'فلتر بالكاشير', border: OutlineInputBorder(), isDense: true, prefixIcon: Icon(Icons.person_search, size: 20, color: theme.primaryColor)), items: [const DropdownMenuItem(value: 'الكل', child: Text('الكل')),...cashiers.map((c) => DropdownMenuItem(value: c['username'] as String, child: Text(c['username'] as String)))], onChanged: (val) { setState(() => _selectedCashierFilter = val); _applyFilters(); })),
        const SizedBox(width: 8),
        Expanded(child: DropdownButtonFormField<String>(value: _selectedPaymentFilter, decoration: InputDecoration(labelText: 'فلتر بالدفع', border: OutlineInputBorder(), isDense: true, prefixIcon: Icon(Icons.payments, size: 20, color: theme.primaryColor)), items: const [
          DropdownMenuItem(value: 'الكل', child: Text('الكل')), DropdownMenuItem(value: 'نقدي', child: Text('نقدي')),
          DropdownMenuItem(value: 'آجل', child: Text('آجل')), DropdownMenuItem(value: 'دفع إلكتروني', child: Text('دفع إلكتروني')),
          DropdownMenuItem(value: 'سداد دين', child: Text('سداد دين')),
        ], onChanged: (val) { setState(() => _selectedPaymentFilter = val); _applyFilters(); })),
      ])),
      Expanded(child: filteredSales.isEmpty? const Center(child: Text('لا توجد مبيعات')) : RefreshIndicator(onRefresh: _loadData, child: ListView.builder(padding: const EdgeInsets.all(8), itemCount: filteredSales.length, itemBuilder: (ctx, index) {
        final sale = filteredSales[index];
        return Card(
            color: _getCardColor(sale),
            elevation: 2,
            child: ListTile(
              onTap: () => _showInvoiceDetails(sale),
              leading: CircleAvatar(backgroundColor: _getAvatarColor(sale), child: Icon(_isDebtPayment(sale)? Icons.payments : Icons.receipt, color: Colors.white, size: 18)),
              title: Text('${(sale['total'] as num).toStringAsFixed(1)} جنيه', style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${sale['customer_name']}'),
                Text('الكاشير: ${sale['cashier_name']?? 'غير معروف'} - ${DateFormat('yyyy-MM-dd hh:mm').format(DateTime.parse(sale['date']))}', style: const TextStyle(fontSize: 11)),
              ]),
              trailing: Chip(label: Text(_getPaymentTypeText(sale)), backgroundColor: Colors.white),
            ));
      })),
      )]);
  }

  Widget _buildCashiersTab() {
    final theme = Theme.of(context);
    return _isLoading? Center(child: CircularProgressIndicator(color: theme.primaryColor))
        : cashierStats.isEmpty? const Center(child: Text('لا يوجد كاشيرات'))
        : RefreshIndicator(onRefresh: _loadData, child: ListView.builder(padding: const EdgeInsets.all(8), itemCount: cashierStats.length, itemBuilder: (ctx, index) {
      final stat = cashierStats[index];
      return Card(color: Colors.white, child: ExpansionTile(leading: CircleAvatar(backgroundColor: theme.primaryColor, child: Text(stat['username'][0].toUpperCase(), style: const TextStyle(color: Colors.white))), title: Text(stat['username'], style: const TextStyle(fontWeight: FontWeight.bold)), subtitle: Text('مبيعات اليوم: ${(stat['today_sales'] as num).toStringAsFixed(1)} جنيه'), children: [Padding(padding: const EdgeInsets.all(16), child: Column(children: [
        _buildStatRow('إجمالي المبيعات', '${(stat['total_sales'] as num).toStringAsFixed(1)} جنيه'),
        _buildStatRow('عدد الفواتير', '${stat['invoice_count']}'),
        _buildStatRow('مبيعات الشهر', '${(stat['month_sales'] as num).toStringAsFixed(1)} جنيه'),
        _buildStatRow('الديون المسجلة', '${(stat['total_debts'] as num).toStringAsFixed(1)} جنيه', color: Colors.red),
      ]))]));
    }));
  }

  Widget _buildStatRow(String label, String value, {Color? color}) => Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(label, style: const TextStyle(fontSize: 14)), Text(value, style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: color))]));
  Widget _buildStatCard(String title, String value, IconData icon, Color color) => Card(color: Colors.white, elevation: 4, child: Padding(padding: const EdgeInsets.all(16), child: Row(children: [CircleAvatar(backgroundColor: color.withValues(alpha: 0.2), child: Icon(icon, color: color)), const SizedBox(width: 16), Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontSize: 14, color: Colors.grey)), const SizedBox(height: 4), Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold))])])));
}