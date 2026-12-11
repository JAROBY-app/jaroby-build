import 'package:flutter/material.dart';

void main() {
  runApp(const JarobyShieldApp());
}

class JarobyShieldApp extends StatelessWidget {
  const JarobyShieldApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Jaroby Shield',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      theme: ThemeData.dark(useMaterial3: true),
      home: const ShieldHome(),
    );
  }
}

class ShieldHome extends StatefulWidget {
  const ShieldHome({super.key});

  @override
  State<ShieldHome> createState() => _ShieldHomeState();
}

class _ShieldHomeState extends State<ShieldHome> {
  final TextEditingController _controller = TextEditingController();
  String _result = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _analyze() {
    final text = _controller.text.trim().toLowerCase();
    if (text.isEmpty) {
      setState(() => _result = 'Ingen input.');
      return;
    }

    final issues = <String>[];
    if (text.startsWith('http://')) {
      issues.add('Ukryptert HTTP');
    }
    if (text.contains('@')) {
      issues.add('Inneholder "@" (potensiell phishing)');
    }

    setState(() {
      _result = issues.isEmpty
          ? 'Ingen åpenbare problemer oppdaget.'
          : 'Funnet:\n- ${issues.join('\n- ')}';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Jaroby Shield')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: _controller,
              decoration: const InputDecoration(
                labelText: 'URL eller tekst',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: _analyze,
              child: const Text('Analyser'),
            ),
            const SizedBox(height: 12),
            Text(_result),
          ],
        ),
      ),
    );
  }
}
