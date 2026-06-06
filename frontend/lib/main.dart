import 'package:flutter/material.dart';
import 'screens/home_screen.dart';

void main() {
  runApp(const BananaLeafApp());
}

class BananaLeafApp extends StatelessWidget {
  const BananaLeafApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Deteksi Daun Pisang',
      theme: ThemeData(
        primarySwatch: Colors.green,
        visualDensity: VisualDensity.adaptivePlatformDensity,
      ),
      home: const HomeScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}
