import 'package:flutter/material.dart';

import 'home_page.dart';
import 'hotkey_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Clear stale system hotkeys from a previous run (hot restart, crash).
  await HotkeyService().unregisterAll();
  runApp(const YappingApp());
}

class YappingApp extends StatelessWidget {
  const YappingApp({super.key});

  @override
  Widget build(BuildContext context) {
    const accent = Color(0xFF5A5FCF);
    return MaterialApp(
      title: 'Yapping',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: accent),
        scaffoldBackgroundColor: const Color(0xFFF4F4F6),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: accent,
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: const Color(0xFF17181D),
        useMaterial3: true,
      ),
      home: const HomePage(),
    );
  }
}
