import 'package:flutter/material.dart';

// باليت Cashero - كحلي رسمي
const Color primaryColor = Color(0xFF1A365D); // كحلي غامق اساسي
const Color primaryDark = Color(0xFF0F2540); // كحلي اغمق للتدرج
const Color primaryMid = Color(0xFF2C5282); // كحلي وسط للعناوين
const Color primaryLight = Color(0xFF3B6EA8); // كحلي فاتح للجرادينت
const Color accentColor = Color(0xFF10B981); // اخضر نعناعي للبيع والنجاح - خليتو زي ما هو
const Color backgroundColor = Color(0xFFF8FAFC); // رمادي ابيض مريح
const Color surfaceColor = Color(0xFFFFFFFF); // ابيض نقي للكروت
const Color textColor = Color(0xFF1E293B); // كحلي غامق للقراية
const Color onPrimary = Color(0xFFFFFFFF); // نص ابيض

final ThemeData appTheme = ThemeData(
  useMaterial3: true,
  fontFamily: 'Cairo',
  brightness: Brightness.light,
  scaffoldBackgroundColor: backgroundColor,

  colorScheme: const ColorScheme.light(
    primary: primaryColor,
    secondary: accentColor, // الاخضر للمبيعات والنجاح
    surface: surfaceColor,
    background: backgroundColor,
    onPrimary: onPrimary,
    onSurface: textColor,
    onBackground: textColor,
    error: Color(0xFFEF4444),
  ),

  // AppBar كحلي متدرج
  appBarTheme: AppBarTheme(
    backgroundColor: primaryColor,
    foregroundColor: onPrimary,
    centerTitle: true,
    elevation: 0,
    surfaceTintColor: Colors.transparent,
    titleTextStyle: const TextStyle(
      color: onPrimary,
      fontSize: 20,
      fontWeight: FontWeight.bold,
    ),
    iconTheme: const IconThemeData(color: onPrimary),
  ),

  // الأزرار الاساسية كحلي
  elevatedButtonTheme: ElevatedButtonThemeData(
    style: ElevatedButton.styleFrom(
      backgroundColor: primaryColor,
      foregroundColor: onPrimary,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
    ),
  ),

  // زر ثانوي بحدود كحلي
  outlinedButtonTheme: OutlinedButtonThemeData(
    style: OutlinedButton.styleFrom(
      foregroundColor: primaryColor,
      side: const BorderSide(color: primaryColor, width: 1.5),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
  ),

  // زر نجاح/بيع اخضر
  textButtonTheme: TextButtonThemeData(
    style: TextButton.styleFrom(
      foregroundColor: accentColor,
      textStyle: const TextStyle(fontWeight: FontWeight.w600),
    ),
  ),

  cardTheme: CardThemeData(
    color: surfaceColor,
    elevation: 1,
    shadowColor: Colors.black.withOpacity(0.05),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
  ),

  inputDecorationTheme: InputDecorationTheme(
    filled: true,
    fillColor: backgroundColor,
    labelStyle: TextStyle(color: textColor.withOpacity(0.6)),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: Colors.grey.shade300),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: primaryColor, width: 2),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: Colors.grey.shade300),
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
  ),

  snackBarTheme: SnackBarThemeData(
    backgroundColor: primaryDark,
    contentTextStyle: const TextStyle(color: Colors.white),
    behavior: SnackBarBehavior.floating,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
  ),

  progressIndicatorTheme: const ProgressIndicatorThemeData(color: primaryColor),
  dialogTheme: DialogThemeData(
    backgroundColor: surfaceColor,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
  ),
);