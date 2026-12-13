# Cashero — Offline-First POS & Debt Management App

An offline-first mobile Point of Sale (POS) and customer debt tracking application built with **Flutter** and **Dart** for Android and iOS. Designed to operate reliably without continuous internet connectivity while keeping local data structured and protected.

## Key Features
- **Offline-First Sales & Debt Management:** Record sales, manage customer credit/debts, and track balances locally.
- **Barcode & QR Scanning:** Fast item lookup and checkout using `mobile_scanner`.
- **OCR Verification:** Bank transfer verification via text recognition (`google_mlkit_text_recognition`).
- **Security & Authentication:** Biometric and offline TOTP authentication, paired with AES-256 encrypted local storage (`Hive`).
- **Inventory & Reporting:** Excel inventory import/export and thermal receipt printing (`blue_thermal_printer`) for 58mm and 80mm printers.

## Tech Stack
- **Framework & Language:** Flutter, Dart
- **State Management:** BLoC
- **Local Databases & Storage:** SQLite (`sqflite`), Hive (AES-256)
- **Key Packages & Tools:** `mobile_scanner`, `google_mlkit_text_recognition`, `blue_thermal_printer`, Android Studio, VS Code

## Author
**Mohammed Taha Mohammed Fulla** — Junior IT / App Developer
- Email: Mohammedtaha5522@gmail.com
- WhatsApp: https://wa.me/249966650038?s=t
- Wasla Digital: https://wasladigital.netlify.app
