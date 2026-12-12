import 'package:flutter/material.dart';

import 'ui/connect_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const LteCamSenderApp());
}

class LteCamSenderApp extends StatelessWidget {
  const LteCamSenderApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'LTE-Cam-Sender',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF3DD6C6),
          surface: Color(0xFF0B0D12),
        ),
        scaffoldBackgroundColor: const Color(0xFF0B0D12),
        useMaterial3: true,
      ),
      home: const ConnectScreen(),
    );
  }
}
