import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../database_helper.dart';
import 'home_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _dbHelper = DatabaseHelper();
  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _showCreateAccount = true;
  List<String> _savedUsers = [];

  final List<String> _securityQuestions = [
    'ما هو اسم حيوانك الاليف المفضل؟',
    'ما هي اسم مدرستك الابتدائية؟',
    'ما هي المدينة التي ولدت فيها؟',
    'ما هو اسم والدتك؟',
    'ما هو لونك المفضل؟',
    'ما هو اسم افضل صديق لك؟',
    'ما هي اكلتك المفضلة؟',
    'ما هو اسم اول سيارة لك؟',
    'في اي شهر عيد ميلادك؟',
    'ما هو اسم فريقك المفضل؟',
  ];

  @override
  void initState() {
    super.initState();
    _loadSavedUsers();
    _checkIfAdminExists();
  }

  Future<void> _checkIfAdminExists() async {
    bool adminExists = await _dbHelper.hasAdmin();
    if (mounted) {
      setState(() {
        _showCreateAccount = !adminExists;
      });
    }
  }

  Future<void> _loadSavedUsers() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _savedUsers = prefs.getStringList('saved_usernames') ?? [];
    });
  }

  Future<void> _saveUsername(String username) async {
    final prefs = await SharedPreferences.getInstance();
    if (!_savedUsers.contains(username)) {
      _savedUsers.add(username);
      await prefs.setStringList('saved_usernames', _savedUsers);
    }
  }

  void _showError(BuildContext ctx, String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
      content: Text(msg, style: const TextStyle(fontWeight: FontWeight.bold)),
      backgroundColor: Colors.red.shade700,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      duration: const Duration(seconds: 3),
      margin: const EdgeInsets.all(16),
    ));
  }

  void _showSnack(BuildContext ctx, String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: const Color(0xFF10B981),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      duration: const Duration(seconds: 3),
      margin: const EdgeInsets.all(16),
    ));
  }

  Future<void> _login() async {
    if (_isLoading) return;
    final username = _usernameController.text.trim();
    final password = _passwordController.text.trim();

    if (username.isEmpty && password.isEmpty) {
      _showError(context, 'الرجاء إدخال اسم المستخدم وكلمة المرور');
      return;
    }
    if (username.isEmpty) {
      _showError(context, 'الرجاء إدخال اسم المستخدم او رقم الهاتف');
      return;
    }
    if (password.isEmpty) {
      _showError(context, 'الرجاء إدخال كلمة المرور');
      return;
    }

    setState(() => _isLoading = true);
    try {
      final user = await _dbHelper.login(username, password);
      if (!mounted) return;

      if (user != null) {
        await _saveUsername(username);
        Navigator.pushReplacement(
            context,
            MaterialPageRoute(
                builder: (_) => HomeScreen(
                    userId: user['id'] as int,
                    username: user['username'] as String,
                    role: user['role'] as String)));
      } else {
        // نمسح كلمة السر بس
        _passwordController.clear();
        _showError(context, 'اسم المستخدم أو كلمة المرور غير صحيحة');
      }
    } catch (e) {
      _passwordController.clear();
      _showError(context, 'حدث خطأ: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // تحديد نوع الحقل حسب السؤال
  TextInputType _getInputTypeForQuestion(String q) {
    if (q.contains('شهر')) {
      return TextInputType.text; // ممكن اسم شهر او رقم
    }
    return TextInputType.text;
  }

  List<TextInputFormatter> _getFormattersForQuestion(String q) {
    // كل الأسئلة دي حروف فقط ما عدا الشهر ممكن ارقام وحروف
    if (q.contains('شهر')) {
      return [FilteringTextInputFormatter.allow(RegExp(r'[0-9\u0600-\u06FFa-zA-Z\s]+'))];
    }
    // حروف فقط (عربي وانجليزي ومسافات)
    return [FilteringTextInputFormatter.allow(RegExp(r'[\u0600-\u06FFa-zA-Z\s]+'))];
  }

  String? _validateAnswer(String q, String ans) {
    if (ans.isEmpty) return 'الحقل مطلوب';
    if (q.contains('شهر')) return null; // مسموح اي شي
    // لو كتب ارقام في حقل حروف
    if (RegExp(r'[0-9]').hasMatch(ans)) {
      return 'هذا الحقل حروف فقط، لا يقبل الأرقام';
    }
    return null;
  }

  Future<void> _showRegisterDialog() async {
    final theme = Theme.of(context);
    final nameController = TextEditingController();
    final pass1Controller = TextEditingController();
    final pass2Controller = TextEditingController();
    final ans1Controller = TextEditingController();
    final ans2Controller = TextEditingController();
    final ans3Controller = TextEditingController();
    String q1 = _securityQuestions[0];
    String q2 = _securityQuestions[1];
    String q3 = _securityQuestions[2];
    bool obscure1 = true;
    bool obscure2 = true;
    int step = 1;

    List<String> getAvailableQuestions(List<String> selected) {
      return _securityQuestions.where((q) => !selected.contains(q)).toList();
    }

    await showDialog(
        context: context,
        builder: (dialogContext) {
          return StatefulBuilder(builder: (context, setDialogState) {
            // القوائم المنقصوصة
            final q1List = _securityQuestions;
            final q2List = getAvailableQuestions([q1]);
            if (!q2List.contains(q2)) q2 = q2List.isNotEmpty ? q2List.first : q1List.first;
            final q3List = getAvailableQuestions([q1, q2]);
            if (!q3List.contains(q3)) q3 = q3List.isNotEmpty ? q3List.first : q1List.first;

            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              title: Text(step == 1 ? 'تسجيل حساب جديد - الخطوة 1' : 'تسجيل حساب جديد - الخطوة 2',
                  textAlign: TextAlign.center, style: TextStyle(color: theme.primaryColor, fontSize: 18)),
              content: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  if (step == 1) ...[
                    TextField(
                        controller: nameController,
                        textDirection: TextDirection.rtl,
                        decoration: InputDecoration(
                            labelText: 'اسم المستخدم',

                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)))),
                    const SizedBox(height: 12),
                    TextField(
                        controller: pass1Controller,
                        obscureText: obscure1,
                        textDirection: TextDirection.rtl,
                        decoration: InputDecoration(
                            labelText: 'كلمة السر',

                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                            suffixIcon: IconButton(
                                icon: Icon(obscure1 ? Icons.visibility : Icons.visibility_off, color: theme.primaryColor),
                                onPressed: () => setDialogState(() => obscure1 = !obscure1)))),
                    const SizedBox(height: 12),
                    TextField(
                        controller: pass2Controller,
                        obscureText: obscure2,
                        textDirection: TextDirection.rtl,
                        decoration: InputDecoration(
                            labelText: 'تأكيد كلمة السر',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                            suffixIcon: IconButton(
                                icon: Icon(obscure2 ? Icons.visibility : Icons.visibility_off, color: theme.primaryColor),
                                onPressed: () => setDialogState(() => obscure2 = !obscure2)))),
                  ],
                  if (step == 2) ...[
                    Text('اختر 3 أسئلة أمان مختلفة', style: TextStyle(fontWeight: FontWeight.bold, color: theme.primaryColor)),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                        value: q1,
                        items: q1List.map((e) => DropdownMenuItem(value: e, child: Text(e, overflow: TextOverflow.ellipsis))).toList(),
                        onChanged: (v) => setDialogState(() => q1 = v!),
                        decoration: InputDecoration(border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)), labelText: 'السؤال 1')),
                    const SizedBox(height: 8),
                    TextField(
                        controller: ans1Controller,
                        textDirection: TextDirection.rtl,
                        keyboardType: _getInputTypeForQuestion(q1),
                        inputFormatters: _getFormattersForQuestion(q1),
                        decoration: InputDecoration(

                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)))) ,
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                        value: q2,
                        items: q2List.map((e) => DropdownMenuItem(value: e, child: Text(e, overflow: TextOverflow.ellipsis))).toList(),
                        onChanged: (v) => setDialogState(() => q2 = v!),
                        decoration: InputDecoration(border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)), labelText: 'السؤال 2')),
                    const SizedBox(height: 8),
                    TextField(
                        controller: ans2Controller,
                        textDirection: TextDirection.rtl,
                        keyboardType: _getInputTypeForQuestion(q2),
                        inputFormatters: _getFormattersForQuestion(q2),
                        decoration: InputDecoration( border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)))) ,
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                        value: q3,
                        items: q3List.map((e) => DropdownMenuItem(value: e, child: Text(e, overflow: TextOverflow.ellipsis))).toList(),
                        onChanged: (v) => setDialogState(() => q3 = v!),
                        decoration: InputDecoration(border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)), labelText: 'السؤال 3')),
                    const SizedBox(height: 8),
                    TextField(
                        controller: ans3Controller,
                        textDirection: TextDirection.rtl,
                        keyboardType: _getInputTypeForQuestion(q3),
                        inputFormatters: _getFormattersForQuestion(q3),
                        decoration: InputDecoration( border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)))) ,
                  ]
                ]),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text('إلغاء', style: TextStyle(color: theme.primaryColor))),
                if (step == 1)
                  ElevatedButton(
                      onPressed: () {
                        final name = nameController.text.trim();
                        final pass1 = pass1Controller.text.trim();
                        final pass2 = pass2Controller.text.trim();

                        if (name.isEmpty) {
                          _showError(dialogContext, 'حقل اسم المستخدم مطلوب');
                          return;
                        }
                        if (name.length <= 4) {
                          _showError(dialogContext, 'خطأ: اسم المستخدم قصير، يجب أن يكون أكثر من 3 خانات');
                          return;
                        }
                        if (name.length > 12 ) {
                          _showError(dialogContext, 'خطأ: اسم المستخدم طويل، يجب ألا يتجاوز 12 خانة');
                          return;
                        }
                        if (pass1.isEmpty) {
                          _showError(dialogContext, 'حقل كلمة السر مطلوب');
                          return;
                        }
                        if (pass1.length < 4) {
                          _showError(dialogContext, 'خطأ: كلمة السر قصيرة، الحد الأدنى 4 خانات');
                          return;
                        }
                        if (pass1.length > 8) {
                          _showError(dialogContext, 'خطأ: كلمة السر طويلة، الحد الأقصى 8 خانات');
                          return;
                        }
                        if (pass1 != pass2) {
                          _showError(dialogContext, 'خطأ: كلمتا المرور غير متطابقتين');
                          return;
                        }
                        setDialogState(() => step = 2);
                      },
                      child: const Text('التالي')),
                if (step == 2)
                  ElevatedButton(
                      onPressed: () async {
                        // تحقق اسئلة الامان
                        var err1 = _validateAnswer(q1, ans1Controller.text.trim());
                        var err2 = _validateAnswer(q2, ans2Controller.text.trim());
                        var err3 = _validateAnswer(q3, ans3Controller.text.trim());
                        if (err1 != null) {
                          _showError(dialogContext, 'السؤال 1: $err1');
                          return;
                        }
                        if (err2 != null) {
                          _showError(dialogContext, 'السؤال 2: $err2');
                          return;
                        }
                        if (err3 != null) {
                          _showError(dialogContext, 'السؤال 3: $err3');
                          return;
                        }
                        if (q1 == q2 || q2 == q3 || q1 == q3) {
                          _showError(dialogContext, 'خطأ: لا يمكن تكرار نفس السؤال');
                          return;
                        }

                        await _dbHelper.insertAdminWithSecurity(nameController.text.trim(), pass1Controller.text.trim(),
                            [q1, q2, q3], [ans1Controller.text.trim(), ans2Controller.text.trim(), ans3Controller.text.trim()]);
                        if (mounted) {
                          _showSnack(context, 'تم إنشاء الحساب بنجاح');
                          Navigator.pop(dialogContext);
                          _checkIfAdminExists();
                        }
                      },
                      child: const Text('حفظ'))
              ],
            );
          });
        });
  }

  Future<void> _showForgotPasswordDialog() async {
    // ... نفس كودك القديم يفضل كما هو ...
    final theme = Theme.of(context);
    final nameController = TextEditingController();
    final ans1Controller = TextEditingController();
    final ans2Controller = TextEditingController();
    final ans3Controller = TextEditingController();
    final newPassController = TextEditingController();
    int step = 1;
    Map<String, dynamic>? adminData;

    await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) {
          return StatefulBuilder(builder: (context, setDialogState) {
            Future<void> loadQuestions() async {
              final name = nameController.text.trim();
              if (name.isEmpty) {
                _showError(dialogContext, 'الرجاء إدخال اسم المستخدم');
                return;
              }
              adminData = await _dbHelper.getAdminByUsername(name);
              if (adminData == null) {
                _showError(dialogContext, 'الاسم غير مسجل');
                return;
              }
              setDialogState(() => step = 2);
            }

            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              title: Text('استرجاع كلمة السر', textAlign: TextAlign.center, style: TextStyle(color: theme.primaryColor)),
              content: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.6),
                child: SingleChildScrollView(
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (step == 1) ...[
                      TextField(
                          controller: nameController,
                          textDirection: TextDirection.rtl,
                          decoration: InputDecoration(labelText: 'اسم المستخدم او رقم الهاتف', border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)))),
                    ],
                    if (step == 2) ...[
                      Text(adminData?['q1'] ?? '', style: TextStyle(fontWeight: FontWeight.bold, color: theme.primaryColor)),
                      const SizedBox(height: 5),
                      TextField(controller: ans1Controller, textDirection: TextDirection.rtl, decoration: InputDecoration(labelText: 'الإجابة', border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)))),
                      const SizedBox(height: 10),
                      Text(adminData?['q2'] ?? '', style: TextStyle(fontWeight: FontWeight.bold, color: theme.primaryColor)),
                      const SizedBox(height: 5),
                      TextField(controller: ans2Controller, textDirection: TextDirection.rtl, decoration: InputDecoration(labelText: 'الإجابة', border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)))),
                      const SizedBox(height: 10),
                      Text(adminData?['q3'] ?? '', style: TextStyle(fontWeight: FontWeight.bold, color: theme.primaryColor)),
                      const SizedBox(height: 5),
                      TextField(controller: ans3Controller, textDirection: TextDirection.rtl, decoration: InputDecoration(labelText: 'الإجابة', border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)))),
                    ],
                    if (step == 3) ...[
                      TextField(
                          controller: newPassController,
                          obscureText: true,
                          textDirection: TextDirection.rtl,
                          decoration: InputDecoration(labelText: 'كلمة السر الجديدة (4-8)', border: OutlineInputBorder(borderRadius: BorderRadius.circular(14))))
                    ]
                  ]),
                ),
              ),
              actions: [
                if (step == 1) ElevatedButton(onPressed: loadQuestions, child: const Text('التالي')),
                if (step == 2)
                  ElevatedButton(
                      onPressed: () async {
                        if (ans1Controller.text.isEmpty || ans2Controller.text.isEmpty || ans3Controller.text.isEmpty) {
                          _showError(dialogContext, 'الرجاء الإجابة على جميع الأسئلة');
                          return;
                        }
                        bool check = await _dbHelper.checkSecurityAnswers(nameController.text.trim(),
                            [ans1Controller.text.trim(), ans2Controller.text.trim(), ans3Controller.text.trim()]);
                        if (check) {
                          setDialogState(() => step = 3);
                        } else {
                          _showError(dialogContext, 'الإجابات غير صحيحة');
                        }
                      },
                      child: const Text('تأكيد')),
                if (step == 3)
                  ElevatedButton(
                      onPressed: () async {
                        if (newPassController.text.length < 4) {
                          _showError(dialogContext, 'كلمة السر قصيرة، الحد الأدنى 4 خانات');
                          return;
                        }
                        if (newPassController.text.length > 8) {
                          _showError(dialogContext, 'كلمة السر طويلة، الحد الأقصى 8 خانات');
                          return;
                        }
                        await _dbHelper.updateAdminPasswordByUsername(nameController.text.trim(), newPassController.text.trim());
                        _showSnack(context, 'تم تغيير كلمة السر بنجاح');
                        Navigator.pop(dialogContext);
                      },
                      child: const Text('حفظ')),
              ],
            );
          });
        });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.primaryColor;
    final primaryMid = const Color(0xFF2C5282);

    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [primary, primaryMid], begin: Alignment.topLeft, end: Alignment.bottomRight),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Hero(
                    tag: 'logo',
                    child: Container(
                      width: 160,
                      height: 160,
                      decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white,
                          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.3), blurRadius: 25, spreadRadius: 5)]),
                      child: Padding(padding: const EdgeInsets.all(20), child: ClipOval(child: Image.asset('assets/logo.png', fit: BoxFit.contain))),
                    ),
                  ),
                  const SizedBox(height: 30),
                  const Text('Cashero', style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: Colors.white)),
                  const SizedBox(height: 8),
                  const Text('مرحباً بك', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white)),
                  const SizedBox(height: 8),
                  const Text('سجل دخولك للمتابعة', style: TextStyle(fontSize: 16, color: Colors.white70)),
                  const SizedBox(height: 40),
                  Card(
                    elevation: 12,
                    shadowColor: Colors.black.withOpacity(0.3),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
                      child: Column(children: [
                        RawAutocomplete<String>(
                          optionsBuilder: (TextEditingValue textEditingValue) {
                            if (textEditingValue.text.isEmpty) {
                              return _savedUsers;
                            }
                            return _savedUsers.where((user) => user.toLowerCase().contains(textEditingValue.text.toLowerCase()));
                          },
                          onSelected: (String selection) {
                            _usernameController.text = selection;
                          },
                          fieldViewBuilder: (context, textEditingController, focusNode, onFieldSubmitted) {
                            _usernameController.value = textEditingController.value;
                            return TextField(
                                controller: _usernameController,
                                focusNode: focusNode,
                                onSubmitted: (value) => onFieldSubmitted(),
                                textDirection: TextDirection.rtl,
                                keyboardType: TextInputType.text,
                                decoration: InputDecoration(
                                    labelText: 'اسم المستخدم او رقم الهاتف',
                                    hintText: 'ادخل اسمك او رقم هاتفك',
                                    labelStyle: TextStyle(color: primary),
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
                                    focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: primary, width: 2), borderRadius: BorderRadius.circular(16)),
                                    prefixIcon: Icon(Icons.person, color: primary),
                                    filled: true,
                                    fillColor: Colors.grey.shade50),
                                enabled: !_isLoading);
                          },
                          optionsViewBuilder: (context, onSelected, options) {
                            return Align(
                                alignment: Alignment.topRight,
                                child: Material(
                                  elevation: 4.0,
                                  child: SizedBox(
                                    height: 200.0,
                                    child: ListView.builder(
                                      padding: EdgeInsets.zero,
                                      itemCount: options.length,
                                      itemBuilder: (BuildContext context, int index) {
                                        final String option = options.elementAt(index);
                                        return ListTile(
                                          title: Text(option, textDirection: TextDirection.rtl),
                                          onTap: () => onSelected(option),
                                        );
                                      },
                                    ),
                                  ),
                                ));
                          },
                        ),
                        const SizedBox(height: 20),
                        TextField(
                            controller: _passwordController,
                            obscureText: _obscurePassword,
                            textDirection: TextDirection.rtl,
                            decoration: InputDecoration(
                                labelText: 'كلمة المرور',
                                labelStyle: TextStyle(color: primary),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
                                focusedBorder:
                                OutlineInputBorder(borderSide: BorderSide(color: primary, width: 2), borderRadius: BorderRadius.circular(16)),
                                prefixIcon: Icon(Icons.lock, color: primary),
                                suffixIcon: IconButton(
                                    icon: Icon(_obscurePassword ? Icons.visibility : Icons.visibility_off, color: primary),
                                    onPressed: () => setState(() => _obscurePassword = !_obscurePassword)),
                                filled: true,
                                fillColor: Colors.grey.shade50),
                            enabled: !_isLoading),
                        const SizedBox(height: 32),
                        SizedBox(
                            width: double.infinity,
                            height: 56,
                            child: _isLoading
                                ? Center(child: CircularProgressIndicator(color: primary))
                                : ElevatedButton(onPressed: _login, child: const Text('تسجيل الدخول'))),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                    TextButton(
                        onPressed: _showForgotPasswordDialog,
                        child: const Text('نسيت كلمة السر؟', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600))),
                    if (_showCreateAccount)
                      TextButton(
                          onPressed: _showRegisterDialog,
                          child: const Text('إنشاء حساب جديد', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600))),
                  ])
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }
}