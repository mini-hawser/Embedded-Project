import 'package:flutter/material.dart';

import 'screens/home_screen.dart';
import 'services/home_control_controller.dart';

void main() {
  runApp(const HomeControlApp());
}

class HomeControlApp extends StatefulWidget {
  const HomeControlApp({super.key, this.controller});

  final HomeControlController? controller;

  @override
  State<HomeControlApp> createState() => _HomeControlAppState();
}

class _HomeControlAppState extends State<HomeControlApp> {
  late final HomeControlController _controller;
  late final bool _ownsController;
  bool _isDarkMode = true;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? HomeControlController();
  }

  @override
  void dispose() {
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Home Control',
      debugShowCheckedModeBanner: false,
      themeMode: _isDarkMode ? ThemeMode.dark : ThemeMode.light,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0284C7),
          brightness: Brightness.light,
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF38BDF8),
          brightness: Brightness.dark,
        ),
      ),
      home: HomeScreen(
        controller: _controller,
        isDarkMode: _isDarkMode,
        onToggleTheme: () => setState(() => _isDarkMode = !_isDarkMode),
      ),
    );
  }
}
