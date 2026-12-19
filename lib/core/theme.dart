import 'package:flutter/material.dart';

/// Paleta HartaMea: asfalt noaptea, portocaliu de semnalizare.
class HM {
  static const asphalt = Color(0xFF0D1015);
  static const surface = Color(0xFF151A21);
  static const surfaceHigh = Color(0xFF1E252E);
  static const line = Color(0xFF2A323D);
  static const text = Color(0xFFE9EDF2);
  static const textDim = Color(0xFF8D97A5);

  static const signal = Color(0xFFFF7A1A); // cursele mele, traseu activ
  static const signalDeep = Color(0xFFE05F00);
  static const crew = Color(0xFF2BD47D); // colegi
  static const alert = Color(0xFFFF4D4F); // poliție, accident
  static const jam = Color(0xFFFFB020); // ștau
  static const info = Color(0xFF4DA3FF); // locuri, autobuz
  static const altRoute = Color(0xFF6B7686);

  static const radius = 18.0;

  /// Controalele de pe hartă se albesc ziua, ca la Google Maps.
  static bool lightMap = false;
  static Color get panel => lightMap ? Colors.white : surface;
  static Color get panelHigh => lightMap ? const Color(0xFFF1F3F5) : surfaceHigh;
  static Color get panelLine => lightMap ? const Color(0xFFE1E5EA) : line;
  static Color get panelText => lightMap ? const Color(0xFF1B1F24) : text;
  static Color get panelDim => lightMap ? const Color(0xFF5F6B78) : textDim;
  static Color get panelShadow => lightMap ? const Color(0x33000000) : Colors.black54;

  static ThemeData dark() {
    final scheme = ColorScheme.fromSeed(
      seedColor: signal,
      brightness: Brightness.dark,
    ).copyWith(
      primary: signal,
      onPrimary: Colors.black,
      secondary: crew,
      surface: surface,
      onSurface: text,
      error: alert,
    );
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: asphalt,
      canvasColor: asphalt,
      dividerColor: line,
    );
    return base.copyWith(
      textTheme: base.textTheme.apply(bodyColor: text, displayColor: text).copyWith(
            headlineSmall: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.4, color: text),
            titleLarge: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: -0.2, color: text),
            titleMedium: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: text),
            bodyMedium: const TextStyle(fontSize: 14, color: text, height: 1.35),
            bodySmall: const TextStyle(fontSize: 12.5, color: textDim, height: 1.3),
            labelLarge: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: 0.2),
          ),
      appBarTheme: const AppBarTheme(
        backgroundColor: asphalt,
        foregroundColor: text,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: text),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: const BorderSide(color: line),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceHigh,
        hintStyle: const TextStyle(color: textDim),
        labelStyle: const TextStyle(color: textDim),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: signal, width: 1.4),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: signal,
          foregroundColor: Colors.black,
          minimumSize: const Size(0, 52),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: text,
          minimumSize: const Size(0, 48),
          side: const BorderSide(color: line),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: surface,
        showDragHandle: true,
        dragHandleColor: line,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: signal.withValues(alpha: 0.16),
        height: 66,
        labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: s.contains(WidgetState.selected) ? signal : textDim,
            )),
        iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
              color: s.contains(WidgetState.selected) ? signal : textDim,
            )),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: surfaceHigh,
        contentTextStyle: const TextStyle(color: text),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.black : textDim),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? signal : surfaceHigh),
      ),
    );
  }
}

String fmtDuration(int seconds) {
  final m = (seconds / 60).round();
  if (m < 60) return '$m min';
  final h = m ~/ 60;
  final r = m % 60;
  return r == 0 ? '$h h' : '$h h $r min';
}

String fmtDistance(double meters) {
  if (meters < 1000) return '${(meters / 10).round() * 10} m';
  if (meters < 10000) return '${(meters / 1000).toStringAsFixed(1)} km';
  return '${(meters / 1000).round()} km';
}

String fmtClock(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
