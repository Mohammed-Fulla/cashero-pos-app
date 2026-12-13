# ========== MLKit OCR ==========
-keep class com.google.mlkit.** { *; }
-dontwarn com.google.mlkit.**
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.android.gms.**

# ========== Google Play Core - دا المهم عشان الخطأ يختفي ==========
-keep class com.google.android.play.core.** { *; }
-dontwarn com.google.android.play.core.**

# ========== Mobile Scanner + ZXing ==========
-keep class com.google.zxing.** { *; }

# ========== Flutter Blue Plus - البلوتوث ==========
-keep class com.benjaminsommer.** { *; }
-dontwarn com.benjaminsommer.**

# ========== PDF + Printing ==========
-keep class com.tom_roush.** { *; }

# ========== عام للـ Flutter ==========
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-keepattributes *Annotation*
-keepattributes Signature