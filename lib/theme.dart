import 'package:flutter/material.dart';
// Port of ui/theme.ts — the terminal's violet palette, carried into Material 3 (dark + light).
abstract final class TorlinkColors {
  static const accent=Color(0xFFA78BFA), text=Color(0xFFE9E4F5), alt=Color(0xFFB9A7E6),
    good=Color(0xFF86D6A2), warn=Color(0xFFF0C560), bad=Color(0xFFEE7D92), bright=Color(0xFFD8B4FE),
    surface=Color(0xFF17131F), background=Color(0xFF0E0B14), rule=Color(0xFF6B6577);
}
ThemeData buildTorlinkTheme()=>ThemeData(
  useMaterial3:true, brightness:Brightness.dark,
  colorScheme: const ColorScheme.dark(primary:TorlinkColors.accent, secondary:TorlinkColors.bright, surface:TorlinkColors.surface, onSurface:TorlinkColors.text, error:TorlinkColors.bad),
  scaffoldBackgroundColor: TorlinkColors.background,
  searchBarTheme: SearchBarThemeData(backgroundColor: const WidgetStatePropertyAll(TorlinkColors.surface), elevation: const WidgetStatePropertyAll(0), shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)))),
  navigationBarTheme: const NavigationBarThemeData(backgroundColor:TorlinkColors.surface, indicatorColor:Color(0x33A78BFA)),
  cardTheme: CardThemeData(color:TorlinkColors.surface, elevation:0, shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(16))),
  chipTheme: ChipThemeData(backgroundColor:TorlinkColors.surface, selectedColor:TorlinkColors.accent.withOpacity(.25), side:BorderSide.none),
);
ThemeData buildTorlinkLightTheme()=>ThemeData(
  useMaterial3:true, brightness:Brightness.light,
  colorScheme: const ColorScheme.light(primary:Color(0xFF6D4BD8), secondary:Color(0xFF7C5CD6), surface:Color(0xFFF4F1FA), onSurface:Color(0xFF1D1830), error:Color(0xFFC62F45)),
  scaffoldBackgroundColor: const Color(0xFFFBFAFD),
  searchBarTheme: SearchBarThemeData(backgroundColor: const WidgetStatePropertyAll(Color(0xFFF4F1FA)), elevation: const WidgetStatePropertyAll(0), shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)))),
  navigationBarTheme: const NavigationBarThemeData(backgroundColor:Color(0xFFF4F1FA), indicatorColor:Color(0x336D4BD8)),
  cardTheme: CardThemeData(color:const Color(0xFFF4F1FA), elevation:0, shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(16))),
  chipTheme: ChipThemeData(backgroundColor:const Color(0xFFF4F1FA), selectedColor:const Color(0xFF6D4BD8).withOpacity(.18), side:BorderSide.none),
);
