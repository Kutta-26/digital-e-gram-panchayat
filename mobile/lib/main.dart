import 'package:flutter/material.dart';
import 'screens/auth_screen.dart';
import 'theme.dart';

void main() {
  runApp(const EGramPanchayatApp());
}

class EGramPanchayatApp extends StatelessWidget {
  const EGramPanchayatApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Digital E-Gram Panchayat',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: const AuthScreen(),
    );
  }
}
