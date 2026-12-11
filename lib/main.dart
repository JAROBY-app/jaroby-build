import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const JarobyApp());
}

class JarobyApp extends StatefulWidget {
  const JarobyApp({super.key});

  @override
  State<JarobyApp> createState() => _JarobyAppState();
}

class _JarobyAppState extends State<JarobyApp> {
  Locale _locale = const Locale('no');

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final lang = prefs.getString('jaroby_lang') ?? 'no';
    if (mounted) {
      setState(() {
        _locale = Locale(lang);
      });
    }
  }

  void _updateLocale(String langCode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('jaroby_lang', langCode);
    if (mounted) {
      setState(() {
        _locale = Locale(langCode);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Jaroby Shield',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0D0F18),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF00E676),
          surface: Color(0xFF161926),
          error: Color(0xFFFF5252),
        ),
        cardTheme: CardTheme(
          color: const Color(0xFF161926),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          elevation: 0,
        ),
      ),
      home: MainGateScreen(
        currentLocale: _locale,
        onLocaleChanged: _updateLocale,
      ),
    );
  }
}

class AnalysisResult {
  final String originalUrl;
  final String resolvedUrl;
  final bool wasRedirected;
  final bool isHttps;
  final int riskScore;
  final String level;
  final List<String> reasons;
  final bool usedAi;

  AnalysisResult({
    required this.originalUrl,
    required this.resolvedUrl,
    required this.wasRedirected,
    required this.isHttps,
    required this.riskScore,
    required this.level,
    required this.reasons,
    required this.usedAi,
  });
}

class MainGateScreen extends StatefulWidget {
  final Locale currentLocale;
  final ValueChanged<String> onLocaleChanged;

  const MainGateScreen({
    super.key,
    required this.currentLocale,
    required this.onLocaleChanged,
  });

  @override
  State<MainGateScreen> createState() => _MainGateScreenState();
}

class _MainGateScreenState extends State<MainGateScreen> {
  final TextEditingController _urlController = TextEditingController();
  bool _isLoading = false;
  AnalysisResult? _result;

  final Map<String, Map<String, String>> _i18n = {
    'no': {
      'app_title': 'Jaroby Shield',
      'url_hint': 'Skriv eller lim inn URL...',
      'paste': 'Lim inn',
      'btn_analyze': 'Analyser lenke',
      'settings': 'Innstillinger',
      'res_safe': 'TRYGG LENKE',
      'res_warn': 'MISTENKELIG',
      'res_danger': 'HØY RISIKO',
      'resolved': 'Endelig destinasjon:',
      'redirected': 'Omdirigering oppdaget',
      'engine_ai': 'Hugging Face AI + Lokal heuristikk',
      'engine_local': 'Lokal heuristikk (Offline)',
      'btn_open': 'Åpne & Lukk app',
      'copied': 'Kopiert til utklippstavlen',
      'empty': 'Angi en URL eller skann en kode først.',
      'invalid_url': 'Ugyldig URL-format.',
      'scanner_title': 'Rett kamera mot QR-kode',
      'hf_token_title': 'Hugging Face Token (Valgfri)',
      'hf_token_hint': 'hf_xxxxxxxxxxxxxxxxxxxx',
      'language': 'Språk / Language',
      'save': 'Lagre',
      'confirm_danger': 'Denne lenken har høy risiko. Vil du likevel åpne den i en ekstern nettleser?',
      'open_anyway': 'Åpne likevel',
      'cancel': 'Avbryt',
    },
    'en': {
      'app_title': 'Jaroby Shield',
      'url_hint': 'Enter or paste URL...',
      'paste': 'Paste',
      'btn_analyze': 'Analyze Link',
      'settings': 'Settings',
      'res_safe': 'SAFE LINK',
      'res_warn': 'SUSPICIOUS',
      'res_danger': 'HIGH RISK',
      'resolved': 'Resolved Destination:',
      'redirected': 'Redirection Detected',
      'engine_ai': 'Hugging Face AI + Local Heuristics',
      'engine_local': 'Local Heuristics (Offline)',
      'btn_open': 'Open & Close App',
      'copied': 'Copied to clipboard',
      'empty': 'Enter a URL or scan a code first.',
      'invalid_url': 'Invalid URL format.',
      'scanner_title': 'Point camera at QR code',
      'hf_token_title': 'Hugging Face Token (Optional)',
      'hf_token_hint': 'hf_xxxxxxxxxxxxxxxxxxxx',
      'language': 'Language / Språk',
      'save': 'Save',
      'confirm_danger': 'This link is high risk. Do you still want to open it in an external browser?',
      'open_anyway': 'Open anyway',
      'cancel': 'Cancel',
    }
  };

  String _t(String key) {
    final lang = widget.currentLocale.languageCode;
    return _i18n[lang]?[key] ?? key;
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData('text/plain');
    if (data?.text != null && data!.text!.trim().isNotEmpty) {
      setState(() {
        _urlController.text = data.text!.trim();
      });
    }
  }

  Future<String> _resolveUrl(String target) async {
    final client = http.Client();
    try {
      var currentUri = Uri.parse(target);
      var jumps = 5;

      while (jumps > 0) {
        final request = http.Request('HEAD', currentUri)..followRedirects = false;
        final response = await client.send(request).timeout(const Duration(seconds: 4));

        if (response.isRedirect && response.headers.containsKey('location')) {
          final loc = response.headers['location']!;
          currentUri = Uri.parse(loc).hasScheme ? Uri.parse(loc) : currentUri.resolve(loc);
          jumps--;
        } else {
          break;
        }
      }
      return currentUri.toString();
    } catch (_) {
      return target;
    } finally {
      client.close();
    }
  }

  Future<bool> _queryHfModel(String url, String token) async {
    if (token.isEmpty) return false;
    try {
      final response = await http.post(
        Uri.parse('https://api-inference.huggingface.co/models/mrm8488/bert-tiny-finetuned-sms-phishing-detection'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'inputs': url,
          'options': {'wait_for_model': true}
        }),
      ).timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is List && data.isNotEmpty && data[0] is List) {
          for (var item in data[0]) {
            if (item['label'] == 'LABEL_1' && (item['score'] as num) > 0.65) {
              return true;
            }
          }
        }
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<void> _analyze(String rawInput) async {
    String input = rawInput.trim();
    if (input.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_t('empty'))));
      }
      return;
    }

    if (!input.startsWith('http://') && !input.startsWith('https://')) {
      input = 'https://$input';
    }

    Uri? parsedInput = Uri.tryParse(input);
    if (parsedInput == null || parsedInput.host.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_t('invalid_url'))));
      }
      return;
    }

    setState(() {
      _isLoading = true;
      _result = null;
    });

    final resolved = await _resolveUrl(input);
    final Uri? parsed = Uri.tryParse(resolved);
    final host = parsed?.host.toLowerCase() ?? '';
    final bool isHttps = parsed?.isScheme('https') ?? false;
    final bool redirected = input != resolved;

    int risk = 0;
    final List<String> reasons = [];
    final isNo = widget.currentLocale.languageCode == 'no';

    if (!isHttps) {
      risk += 45;
      reasons.add(isNo ? 'Ukryptert tilkobling (HTTP).' : 'Unencrypted connection (HTTP).');
    }

    if (RegExp(r'^(\d{1,3}\.){3}\d{1,3}$').hasMatch(host)) {
      risk += 60;
      reasons.add(isNo ? 'Peker direkte til en numerisk IP-adresse.' : 'Points directly to a raw numerical IP address.');
    }

    if (host.startsWith('xn--') || host.contains('.xn--')) {
      risk += 50;
      reasons.add(isNo ? 'Internasjonalt tegnsett oppdaget (Punycode/Homoglyf).' : 'Punycode domain detected (Homoglyph risk).');
    }

    final highRiskTlds = {'top', 'xyz', 'tk', 'ml', 'ga', 'cf', 'gq', 'buzz', 'icu', 'cam', 'click', 'zip', 'mov'};
    final parts = host.split('.');
    if (parts.length >= 2 && highRiskTlds.contains(parts.last)) {
      risk += 25;
      reasons.add(isNo ? 'Høyrisiko toppnivådomene (.${parts.last}).' : 'High-risk top-level domain (.${parts.last}).');
    }

    final prefs = await SharedPreferences.getInstance();
    final hfToken = prefs.getString('jaroby_hf_token') ?? '';
    bool usedAi = false;

    if (hfToken.isNotEmpty) {
      usedAi = true;
      final aiFlag = await _queryHfModel(resolved, hfToken);
      if (aiFlag) {
        risk += 40;
        reasons.add(isNo ? 'AI-modell identifiserte phishing-indikatorer.' : 'AI model identified phishing indicators.');
      }
    }

    String level = 'SAFE';
    if (risk >= 50) {
      level = 'DANGER';
    } else if (risk >= 20) {
      level = 'SUSPICIOUS';
    }

    if (mounted) {
      setState(() {
        _isLoading = false;
        _result = AnalysisResult(
          originalUrl: input,
          resolvedUrl: resolved,
          wasRedirected: redirected,
          isHttps: isHttps,
          riskScore: risk > 100 ? 100 : risk,
          level: level,
          reasons: reasons,
          usedAi: usedAi,
        );
      });
    }
  }

  Future<void> _openAndExit(String url) async {
    final uri = Uri.parse(url);
    try {
      final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched) {
        await Clipboard.setData(ClipboardData(text: url));
      }
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: url));
    } finally {
      SystemNavigator.pop();
    }
  }

  void _openSettings() {
    final tokenController = TextEditingController();
    SharedPreferences.getInstance().then((prefs) {
      tokenController.text = prefs.getString('jaroby_hf_token') ?? '';
    });

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF161926),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      isScrollControlled: true,
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
            left: 20,
            right: 20,
            top: 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(_t('settings'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
              const SizedBox(height: 16),
              Text(_t('language'), style: const TextStyle(fontSize: 12, color: Colors.white70)),
              const SizedBox(height: 8),
              Row(
                children: [
                  ChoiceChip(
                    label: const Text('Norsk'),
                    selected: widget.currentLocale.languageCode == 'no',
                    onSelected: (selected) {
                      if (selected) widget.onLocaleChanged('no');
                      Navigator.pop(ctx);
                    },
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('English'),
                    selected: widget.currentLocale.languageCode == 'en',
                    onSelected: (selected) {
                      if (selected) widget.onLocaleChanged('en');
                      Navigator.pop(ctx);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(_t('hf_token_title'), style: const TextStyle(fontSize: 12, color: Colors.white70)),
              const SizedBox(height: 8),
              TextField(
                controller: tokenController,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  hintText: _t('hf_token_hint'),
                  hintStyle: const TextStyle(color: Colors.white24),
                  filled: true,
                  fillColor: const Color(0xFF0D0F18),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF00E676),
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () async {
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setString('jaroby_hf_token', tokenController.text.trim());
                  if (ctx.mounted) {
                    Navigator.pop(ctx);
                  }
                },
                child: Text(_t('save'), style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        );
      },
    );
  }

  void _openScanner() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => Scaffold(
          appBar: AppBar(
            title: Text(_t('scanner_title')),
            backgroundColor: const Color(0xFF0D0F18),
          ),
          body: MobileScanner(
            onDetect: (capture) {
              final List<Barcode> barcodes = capture.barcodes;
              for (final barcode in barcodes) {
                final String? rawVal = barcode.rawValue;
                if (rawVal != null && rawVal.isNotEmpty) {
                  Navigator.of(ctx).pop();
                  _urlController.text = rawVal;
                  _analyze(rawVal);
                  break;
                }
              }
            },
          ),
        ),
      ),
    );
  }

  void _confirmAndLaunch(String url) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF161926),
        title: Text(_t('res_danger'), style: const TextStyle(color: Color(0xFFFF5252), fontWeight: FontWeight.bold)),
        content: Text(_t('confirm_danger')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(_t('cancel'), style: const TextStyle(color: Colors.white70)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFF5252),
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              Navigator.pop(ctx);
              if (mounted) {
                _openAndExit(url);
              }
            },
            child: Text(_t('open_anyway')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Color statusColor = const Color(0xFF00E676);
    String statusTitle = _t('res_safe');

    if (_result != null) {
      if (_result!.level == 'DANGER') {
        statusColor = const Color(0xFFFF5252);
        statusTitle = _t('res_danger');
      } else if (_result!.level == 'SUSPICIOUS') {
        statusColor = const Color(0xFFFFAB00);
        statusTitle = _t('res_warn');
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(_t('app_title'), style: const TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.qr_code_scanner),
            onPressed: _openScanner,
          ),
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: _openSettings,
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _urlController,
                autocorrect: false,
                enableSuggestions: false,
                keyboardType: TextInputType.url,
                decoration: InputDecoration(
                  hintText: _t('url_hint'),
                  hintStyle: const TextStyle(color: Colors.white38),
                  filled: true,
                  fillColor: const Color(0xFF161926),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.content_paste, color: Color(0xFF00E676)),
                    tooltip: _t('paste'),
                    onPressed: _pasteFromClipboard,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF00E676),
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                onPressed: _isLoading ? null : () => _analyze(_urlController.text),
                child: _isLoading
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black),
                      )
                    : Text(
                        _t('btn_analyze'),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
              ),
              const SizedBox(height: 24),
              if (_result != null) ...[
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              _result!.level == 'SAFE'
                                  ? Icons.verified_user
                                  : (_result!.level == 'SUSPICIOUS' ? Icons.warning_amber : Icons.gpp_bad),
                              color: statusColor,
                              size: 28,
                            ),
                            const SizedBox(width: 12),
                            Text(
                              statusTitle,
                              style: TextStyle(
                                color: statusColor,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1.1,
                              ),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: statusColor.withOpacity(0.15),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: statusColor),
                              ),
                              child: Text(
                                '${_result!.riskScore}% RISK',
                                style: TextStyle(
                                  color: statusColor,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          _t('resolved'),
                          style: const TextStyle(fontSize: 12, color: Colors.white54),
                        ),
                        const SizedBox(height: 4),
                        SelectableText(
                          _result!.resolvedUrl,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                        if (_result!.wasRedirected) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              const Icon(Icons.alt_route, size: 16, color: Colors.amber),
                              const SizedBox(width: 6),
                              Text(
                                _t('redirected'),
                                style: const TextStyle(fontSize: 12, color: Colors.amber),
                              ),
                            ],
                          ),
                        ],
                        const Divider(height: 28, color: Colors.white10),
                        if (_result!.reasons.isEmpty)
                          Row(
                            children: const [
                              Icon(Icons.check_circle_outline, size: 18, color: Color(0xFF00E676)),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Ingen kjente heuristiske eller AI-baserte anomalier avdekket.',
                                  style: TextStyle(fontSize: 13, color: Colors.white70),
                                ),
                              ),
                            ],
                          )
                        else
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: _result!.reasons
                                .map(
                                  (r) => Padding(
                                    padding: const EdgeInsets.only(bottom: 6),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Text('• ', style: TextStyle(color: Colors.white70)),
                                        Expanded(
                                          child: Text(
                                            r,
                                            style: const TextStyle(fontSize: 13, color: Colors.white70),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                        const SizedBox(height: 16),
                        Text(
                          _result!.usedAi ? _t('engine_ai') : _t('engine_local'),
                          style: const TextStyle(fontSize: 11, color: Colors.white30, fontStyle: FontStyle.italic),
                        ),
                        const SizedBox(height: 20),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _result!.level == 'DANGER'
                                ? const Color(0xFFFF5252)
                                : const Color(0xFF00E676),
                            foregroundColor: _result!.level == 'DANGER' ? Colors.white : Colors.black,
                            minimumSize: const Size(double.infinity, 50),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: () {
                            if (_result!.level == 'DANGER') {
                              _confirmAndLaunch(_result!.resolvedUrl);
                            } else {
                              _openAndExit(_result!.resolvedUrl);
                            }
                          },
                          icon: const Icon(Icons.exit_to_app),
                          label: Text(_t('btn_open'), style: const TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
