import 'package:flutter/material.dart';

/// Token visual terpadu untuk seluruh halaman (Beranda, Katalog, Opname, Restock, Riwayat).
class AppTokens {
  AppTokens._();

  // Radius sudut standar
  static const double cardRadius = 16.0;
  static const double iconBoxRadius = 12.0;
  static const double badgeRadius = 10.0;
  static const double chipRadius = 8.0;

  // Warna permukaan & border
  static const Color surface = Colors.white;
  static const Color surfaceMuted = Color(0xFFF8FAFC);
  static const Color border = Color(0xFFE2E8F0);
  static const Color borderSubtle = Color(0xFFE8EEF5);

  // Warna teks (hierarki primer vs sekunder)
  static const Color textPrimary = Color(0xFF0F172A);
  static const Color textSecondary = Color(0xFF475569);
  static const Color textMuted = Color(0xFF64748B);

  // Warna semantik
  static const Color primary = Color(0xFF155EEF); // Aksi utama / Opname
  static const Color primaryBg = Color(0xFFEFF6FF);

  static const Color positive = Color(0xFF059669); // Masuk / Positif / Aman
  static const Color positiveBg = Color(0xFFECFDF5);

  static const Color warning = Color(0xFFB45309); // Keluar / Menipis
  static const Color warningBg = Color(0xFFFEF3C7);

  static const Color danger = Color(0xFFDC2626); // Selisih minus / Habis
  static const Color dangerBg = Color(0xFFFEF2F2);

  // Gaya teks standar kartu
  static const TextStyle cardTitle = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w700,
    color: textPrimary,
    height: 1.25,
  );

  static const TextStyle cardSecondary = TextStyle(
    fontSize: 11.5,
    fontWeight: FontWeight.w500,
    color: textMuted,
    height: 1.3,
  );

  static const TextStyle cardChip = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w600,
    color: textSecondary,
  );

  static BoxDecoration cardDecoration({Color? borderColor}) => BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(cardRadius),
        border: Border.all(color: borderColor ?? borderSubtle),
      );
}

