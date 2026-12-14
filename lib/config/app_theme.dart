import 'package:flutter/material.dart';
import '../../config/app_theme.dart';

enum PerfilColorApp {
  clasicoNavy,     // Perfil 1 (Original): Azul Marino Legal (#1B365D) + Esmeralda (#2C5E4F)
  vinotintoDorado, // Perfil 2 (Alternativo): Vinotinto Jurídico (#6B1D2F) + Dorado/Cobre (#B48A3E) u Oro Legal (#C5A059)
}

class AppColors {
  // 👇 CAMBIA SOLO ESTA LÍNEA PARA GENERAR EL APK CON UNA U OTRA PALETA:
  static const PerfilColorApp perfilActivo = PerfilColorApp.vinotintoDorado;

  static Color get primario {
    switch (perfilActivo) {
      case PerfilColorApp.clasicoNavy:
        return AppColors.primario; // Azul Marino Legal
      case PerfilColorApp.vinotintoDorado:
        return const Color(0xFF6B1D2F); // Vinotinto Jurídico
    }
  }

  static Color get secundario {
    switch (perfilActivo) {
      case PerfilColorApp.clasicoNavy:
        return AppColors.secundario; // Verde Esmeralda
      case PerfilColorApp.vinotintoDorado:
        return const Color(0xFFC5A059); // Dorado Jurídico
    }
  }

  static Color get fondo {
    switch (perfilActivo) {
      case PerfilColorApp.clasicoNavy:
        return const Color(0xFFF8F9FA); // Gris Claro Limpio
      case PerfilColorApp.vinotintoDorado:
        return const Color(0xFFFAF9F6); // Blanco Marfil Suave
    }
  }

  static ThemeData obtenerTema() {
    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: fondo,
      colorScheme: ColorScheme.fromSeed(
        seedColor: primario,
        primary: primario,
        secondary: secundario,
        surface: Colors.white,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: primario,
        foregroundColor: Colors.white,
        elevation: 1,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primario,
          foregroundColor: Colors.white,
        ),
      ),
    );
  }
}
