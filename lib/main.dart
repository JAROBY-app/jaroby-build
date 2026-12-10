import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

void main() {
  runApp(const JarobyApp());
}

class JarobyApp extends StatefulWidget {
  const JarobyApp({super.key});

  @override
  State<JarobyApp> createState() => _JarobyAppState();
}

class _JarobyAppState extends State<JarobyApp> {
  String _currentLang = 'no';

  void _toggleLanguage(String lang) {
    setState(() {
      _currentLang = lang;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'JAROBY QR Analyzer',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0F172A),
        cardColor: const Color(0xFF1E293B),
      ),
      home: HomeScreen(
        currentLang: _currentLang,
        onLanguageChanged: _toggleLanguage,
      ),
    );
  }
}

class HomeScreen extends StatefulWidget {
  final String currentLang;
  final Function(String) onLanguageChanged;

  const HomeScreen({
    super.key,
    required this.currentLang,
    required this.onLanguageChanged,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final MobileScannerController _cameraController = MobileScannerController();
  final TextEditingController _contextController = TextEditingController();

  bool _isScanned = false;
  String _decodedData = '';
  String _severity = 'OK'; // OK, WARN, DANGER
  List<String> _threats = [];
  String _aiReport = '';
  bool _isAiLoading = false;

  final List<String> _shorteners = [
    'bit.ly', 'tinyurl.com', 't.co', 'cutt.ly', 'is.gd', 'rebrand.ly'
  ];
  final List<String> _dangerousExts = [
    '.apk', '.exe', '.bat', '.scr', '.msi', '.sh'
  ];

  Map<String, Map<String, String>> get _texts => {
    'no': {
      'subtitle': 'Heuristisk sikkerhetsanalyse & AI',
      'contextLabel': 'Hvem forventer du koden tilhører? (Valgfritt)',
      'contextHint': 'F.eks. EasyPark, Posten, Vipps',
      'decodedLabel': 'Dekodet innhold:',
      'threatsLabel': 'Tekniske funn:',
      'aiLabel': 'AI Svindelanalyse:',
      'aiWaiting': 'Analyserer med AI-motor...',
      'btnScan': 'Skann ny kode',
      'btnProceed': 'Gå videre til nettsiden',
      'btnCopy': 'Kopier data',
      'statusOk': '✓ TEKNISK STATUS: OK',
      'statusWarn': '⚠ VÆR OPPMERKSOM',
      'statusDanger': '⛔ HØY RISIKO IDENTIFISERT',
      'warnHttp': 'Ukryptert protokoll (HTTP). Data sendes ubeskyttet.',
      'warnIp': 'Peker til en ren numerisk IP-adresse (mistenkelig).',
      'warnShort': 'URL-forkorter brukt (%s). Egentlig mål er skjult.',
      'warnFile': 'Direktelenke til kjørbar/installasjonsfil (%s).',
      'warnWifi': 'Forsøker automatisk tilkobling til et Wi-Fi-nettverk.',
      'warnComm': 'Trigger et automatisk anrop eller en SMS.',
      'warnInvalid': 'Ugyldig URL-format.',
      'confirmDanger': 'ADVARSEL: Denne koden har HØY RISIKO. Vil du fortsette likevel?',
    },
    'en': {
      'subtitle': 'Heuristic Security Analysis & AI',
      'contextLabel': 'Who do you expect this code belongs to? (Optional)',
      'contextHint': 'E.g. EasyPark, DHL, PayPal',
      'decodedLabel': 'Decoded Content:',
      'threatsLabel': 'Technical Findings:',
      'aiLabel': 'AI Fraud Analysis:',
      'aiWaiting': 'Analyzing with AI engine...',
      'btnScan': 'Scan New Code',
      'btnProceed': 'Proceed to Website',
      'btnCopy': 'Copy Data',
      'statusOk': '✓ TECHNICAL STATUS: OK',
      'statusWarn': '⚠ BE CAUTIOUS',
      'statusDanger': '⛔ HIGH RISK DETECTED',
      'warnHttp': 'Unencrypted protocol (HTTP). Traffic is unprotected.',
      'warnIp': 'Points to a raw numerical IP address (suspicious).',
      'warnShort': 'URL shortener used (%s). Destination is masked.',
      'warnFile': 'Direct link to an executable/installer (%s).',
      'warnWifi': 'Attempts to connect device to a Wi-Fi network.',
      'warnComm': 'Triggers an outgoing phone call or SMS.',
      'warnInvalid': 'Malformed URL format.',
      'confirmDanger': 'WARNING: This code is flagged as HIGH RISK. Proceed anyway?',
    }
  };

  void _analyzeData(String data) {
    final t = _texts[widget.currentLang]!;
    List<String> foundThreats = [];
    String calculatedSeverity = 'OK';

    if (data.startsWith('http://') || data.startsWith('https://')) {
      final uri = Uri.tryParse(data);
      if (uri != null) {
        if (uri.scheme == 'http') {
          foundThreats.add(t['warnHttp']!);
          calculatedSeverity = 'WARN';
        }

        final host = uri.host.toLowerCase();
        if (RegExp(r'^(?:[0-9]{1,3}\.){3}[0-9]{1,3}$').hasMatch(host)) {
          foundThreats.add(t['warnIp']!);
          calculatedSeverity = 'DANGER';
        }

        if (_shorteners.contains(host)) {
          foundThreats.add(t['warnShort']!.replaceAll('%s', host));
          if (calculatedSeverity != 'DANGER') calculatedSeverity = 'WARN';
        }

        for (var ext in _dangerousExts) {
          if (uri.path.toLowerCase().endsWith(ext)) {
            foundThreats.add(t['warnFile']!.replaceAll('%s', ext));
            calculatedSeverity = 'DANGER';
            break;
          }
        }
      } else {
        foundThreats.add(t['warnInvalid']!);
        calculatedSeverity = 'WARN';
      }
    } else if (data.startsWith('WIFI:')) {
      foundThreats.add(t['warnWifi']!);
      calculatedSeverity = 'WARN';
    } else if (data.startsWith('tel:') || data.startsWith('smsto:')) {
      foundThreats.add(t['warnComm']!);
      calculatedSeverity = 'WARN';
    }

    setState(() {
      _decodedData = data;
      _threats = foundThreats;
      _severity = calculatedSeverity;
      _isScanned = true;
    });

    _runAiAnalysis(data);
  }

  Future<void> _runAiAnalysis(String data) async {
    final context = _contextController.text.trim();
    final lang = widget.currentLang;

    setState(() {
      _isAiLoading = true;
      _aiReport = _texts[lang]!['aiWaiting']!;
    });

    final prompt = lang == 'no'
        ? "Du er en sikkerhetsekspert. Vurder følgende QR-kode:\nData: $data\nForventet virksomhet: ${context.isEmpty ? 'Ikke oppgitt' : context}\nSvar kort på norsk (2 setninger) med konklusjon: [TRYGG], [MISTENKELIG] eller [SVINDEL]."
        : "You are a cybersecurity expert. Analyze this QR code:\nTarget: $data\nExpected entity: ${context.isEmpty ? 'Not specified' : context}\nReply in English (2 sentences) with a verdict: [SAFE], [SUSPICIOUS] or [FRAUD].";

    try {
      final response = await http.post(
        Uri.parse("https://api-inference.huggingface.co/models/mistralai/Mistral-7B-Instruct-v0.3"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({
          "inputs": prompt,
          "parameters": {"max_new_tokens": 100, "temperature": 0.2}
        }),
      ).timeout(const Duration(seconds: 4));

      if (response.statusCode == 200) {
        final List body = jsonDecode(response.body);
        if (body.isNotEmpty && body[0]['generated_text'] != null) {
          final res = body[0]['generated_text'].toString().replaceAll(prompt, '').trim();
          setState(() {
            _aiReport = res;
            _isAiLoading = false;
          });
          return;
        }
      }
    } catch (_) {
      // Bruk lokal fallback ved offline eller tidsavbrudd
    }

    // Lokal reservemotor
    String fallback;
    if (context.isEmpty) {
      fallback = lang == 'no'
          ? "Ingen virksomhet ble oppgitt. Verifiser at domenenavnet samsvarer nøyaktig med forventet tjeneste."
          : "No entity specified. Carefully verify that the domain name matches the intended service.";
    } else {
      bool isMatch = data.toLowerCase().contains(context.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), ''));
      if (isMatch) {
        fallback = lang == 'no'
            ? "[TRYGG KONTEKST]: Adressen samsvarer med oppgitt virksomhet ($context)."
            : "[SAFE CONTEXT]: The address matches the provided entity ($context).";
      } else {
        fallback = lang == 'no'
            ? "[MISTENKELIG AVVIK]: Adressen ser IKKE ut til å tilhøre '$context'. Høy risiko for svindel."
            : "[SUSPICIOUS MISMATCH]: The address does NOT appear to belong to '$context'. High risk of phishing.";
      }
    }

    setState(() {
      _aiReport = fallback;
      _isAiLoading = false;
    });
  }

  void _resetScanner() {
    setState(() {
      _isScanned = false;
      _decodedData = '';
      _threats.clear();
      _aiReport = '';
    });
  }

  void _handleAction() async {
    final t = _texts[widget.currentLang]!;
    if (_decodedData.startsWith('http://') || _decodedData.startsWith('https://')) {
      if (_severity == 'DANGER') {
        bool confirm = await showDialog(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('⚠️ Varsel'),
                content: Text(t['confirmDanger']!),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Avbryt')),
                  TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Fortsett')),
                ],
              ),
            ) ??
            false;
        if (!confirm) return;
      }
      final uri = Uri.parse(_decodedData);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } else {
      await Clipboard.setData(ClipboardData(text: _decodedData));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Kopiert til utklippstavle / Copied')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _texts[widget.currentLang]!;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('JAROBY QR Analyzer', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            Text(t['subtitle']!, style: const TextStyle(fontSize: 11, color: Colors.grey)),
          ],
        ),
        backgroundColor: const Color(0xFF1E293B),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12.0),
            child: Row(
              children: [
                _langButton('no', 'NO'),
                const SizedBox(width: 4),
                _langButton('en', 'EN'),
              ],
            ),
          )
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            // Kontekstinput
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF1E293B),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF334155)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t['contextLabel']!, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _contextController,
                    decoration: InputDecoration(
                      hintText: t['contextHint']!,
                      hintStyle: const TextStyle(fontSize: 12, color: Colors.grey),
                      isDense: true,
                      filled: true,
                      fillColor: const Color(0xFF0F172A),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Kameraboks eller Rapport
            if (!_isScanned)
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: SizedBox(
                  height: 300,
                  child: MobileScanner(
                    controller: _cameraController,
                    onDetect: (capture) {
                      final List<Barcode> barcodes = capture.barcodes;
                      if (barcodes.isNotEmpty && barcodes.first.rawValue != null) {
                        _analyzeData(barcodes.first.rawValue!);
                      }
                    },
                  ),
                ),
              )
            else
              _buildReportCard(t),
          ],
        ),
      ),
    );
  }

  Widget _langButton(String lang, String label) {
    final bool active = widget.currentLang == lang;
    return GestureDetector(
      onTap: () => widget.onLanguageChanged(lang),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF3B82F6) : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xFF334155)),
        ),
        child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: active ? Colors.white : Colors.grey)),
      ),
    );
  }

  Widget _buildReportCard(Map<String, String> t) {
    Color badgeBg;
    Color badgeFg;
    String badgeText;

    if (_severity == 'OK') {
      badgeBg = const Color(0xFF064E3B);
      badgeFg = const Color(0xFF6EE7B7);
      badgeText = t['statusOk']!;
    } else if (_severity == 'WARN') {
      badgeBg = const Color(0xFF78350F);
      badgeFg = const Color(0xFFFCD34D);
      badgeText = t['statusWarn']!;
    } else {
      badgeBg = const Color(0xFF7F1D1D);
      badgeFg = const Color(0xFFFCA5A5);
      badgeText = t['statusDanger']!;
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF334155)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(color: badgeBg, borderRadius: BorderRadius.circular(8)),
            child: Text(badgeText, textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, color: badgeFg)),
          ),
          const SizedBox(height: 12),

          Text(t['decodedLabel']!, style: const TextStyle(fontSize: 11, color: Colors.grey)),
          Container(
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: const Color(0xFF0F172A), borderRadius: BorderRadius.circular(6)),
            child: Text(_decodedData, style: const TextStyle(fontFamily: 'monospace', fontSize: 11)),
          ),
          const SizedBox(height: 8),

          if (_threats.isNotEmpty) ...[
            Text(t['threatsLabel']!, style: const TextStyle(fontSize: 11, color: Color(0xFFFCA5A5), fontWeight: FontWeight.bold)),
            ..._threats.map((e) => Text('• $e', style: const TextStyle(fontSize: 12, color: Color(0xFFFCA5A5)))),
            const SizedBox(height: 8),
          ],

          Text(t['aiLabel']!, style: const TextStyle(fontSize: 11, color: Color(0xFF38BDF8), fontWeight: FontWeight.bold)),
          Container(
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A),
              borderRadius: BorderRadius.circular(8),
              border: const Border(left: BorderSide(color: Color(0xFF38BDF8), width: 3)),
            ),
            child: _isAiLoading
                ? const Row(children: [SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)), SizedBox(width: 8), Text('Analyserer...', style: TextStyle(fontSize: 12))])
                : Text(_aiReport, style: const TextStyle(fontSize: 12, color: Color(0xFFE0F2FE))),
          ),
          const SizedBox(height: 12),

          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
            onPressed: _handleAction,
            child: Text(_decodedData.startsWith('http') ? t['btnProceed']! : t['btnCopy']!, style: const TextStyle(color: Colors.white)),
          ),
          const SizedBox(height: 6),
          OutlinedButton(
            onPressed: _resetScanner,
            child: Text(t['btnScan']!, style: const TextStyle(color: Color(0xFF38BDF8))),
          ),
        ],
      ),
    );
  }
}

