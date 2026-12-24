import 'package:flutter/material.dart';

void main() => runApp(const SaarankApp());

class SaarankApp extends StatelessWidget {
  const SaarankApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Saarank',
      theme: ThemeData(colorSchemeSeed: Colors.teal),
      darkTheme: ThemeData(
        colorSchemeSeed: Colors.teal,
        brightness: Brightness.dark,
      ),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Saarank')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.bar_chart, size: 64),
              const SizedBox(height: 16),
              Text("Your data's essence, offline.", style: text.titleMedium),
              const SizedBox(height: 8),
              const Text('File import is coming next.'),
            ],
          ),
        ),
      ),
    );
  }
}
