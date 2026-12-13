import 'package:flutter/material.dart';
import 'database_helper.dart';
import 'screens/login_screen.dart';
import 'theme.dart'; // لازم تضيف دا وتتأكد من مسار الملف

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await DatabaseHelper().database;
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'kasherak',
      debugShowCheckedModeBanner: false,
      theme: appTheme, // استخدمنا الثيم الجديد من theme.dart
      home: const LoginScreen(),
    );
  }
}