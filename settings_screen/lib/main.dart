import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ---------------------------------------------------------------- state

typedef SettingsHapticFeedback = Future<void> Function();

class AppSettings extends ChangeNotifier {
  AppSettings(
    this._prefs, {
    SettingsHapticFeedback? hapticFeedback,
  }) : _hapticFeedback = hapticFeedback ?? HapticFeedback.lightImpact {
    // Stored values are validated so a corrupted or outdated preference can
    // never leave the app with an unsupported language, text size or rate.
    rate = _read<int>('rate', defaultRate).clamp(0, 4);
    final String storedLang = _read<String>('lang', defaultLang);
    lang = storedLang == 'ar' ? 'ar' : 'en';
    final String storedSize = _read<String>('size', defaultSize);
    size = textScales.containsKey(storedSize) ? storedSize : defaultSize;
    contrast = _read<bool>('contrast', defaultContrast);
    darkMode = _read<bool>('darkMode', defaultDarkMode);
    vibe = _read<bool>('vibe', defaultVibe);
    autoRead = _read<bool>('autoRead', defaultAutoRead);
  }

  static const int defaultRate = 2;
  static const String defaultLang = 'en';
  static const String defaultSize = 'large';
  static const bool defaultContrast = false;
  static const bool defaultDarkMode = false;
  static const bool defaultVibe = true;
  static const bool defaultAutoRead = true;

  T _read<T extends Object>(String key, T fallback) {
    try {
      final Object? value = _prefs.get(key);
      return value is T ? value : fallback;
    } catch (_) {
      return fallback;
    }
  }

  final SharedPreferences _prefs;
  final SettingsHapticFeedback _hapticFeedback;

  int rate = defaultRate; // 0..4
  String lang = defaultLang; // en | ar (speech output only)
  String size = defaultSize; // standard | large | xl
  bool contrast = defaultContrast;
  bool darkMode = defaultDarkMode;
  bool vibe = defaultVibe;
  bool autoRead = defaultAutoRead;

  static const rateNames = ['Very slow', 'Slow', 'Normal', 'Fast', 'Very fast'];
  static const ttsRates = [0.25, 0.35, 0.5, 0.6, 0.75];
  static const textScales = {'standard': 0.875, 'large': 1.0, 'xl': 1.2};

  void _changed() {
    _prefs.setInt('rate', rate);
    _prefs.setString('lang', lang);
    _prefs.setString('size', size);
    _prefs.setBool('contrast', contrast);
    _prefs.setBool('darkMode', darkMode);
    _prefs.setBool('vibe', vibe);
    _prefs.setBool('autoRead', autoRead);
    if (vibe) unawaited(_hapticFeedback());
    notifyListeners();
  }

  void setRate(int v) {
    rate = v.clamp(0, 4);
    _changed();
  }

  void setLang(String v) {
    if (v != 'en' && v != 'ar') return;
    lang = v;
    _changed();
  }

  void setSize(String v) {
    if (!textScales.containsKey(v)) return;
    size = v;
    _changed();
  }

  void setContrast(bool v) {
    contrast = v;
    _changed();
  }

  void setDarkMode(bool v) {
    darkMode = v;
    _changed();
  }

  void setVibe(bool v) {
    vibe = v;
    _changed();
  }

  void setAutoRead(bool v) {
    autoRead = v;
    _changed();
  }

  void resetToDefaults() {
    rate = defaultRate;
    lang = defaultLang;
    size = defaultSize;
    contrast = defaultContrast;
    darkMode = defaultDarkMode;
    vibe = defaultVibe;
    autoRead = defaultAutoRead;
    _changed();
  }
}

// ---------------------------------------------------------------- app

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  runApp(SettingsApp(settings: AppSettings(prefs)));
}

class SettingsApp extends StatelessWidget {
  const SettingsApp({super.key, required this.settings});
  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final hc = settings.contrast;
        final dark = settings.darkMode;
        final navy =
            dark ? Colors.white : (hc ? Colors.black : const Color(0xFF0A1A4A));
        final bg = dark
            ? (hc ? Colors.black : const Color(0xFF0E1726))
            : (hc ? Colors.white : const Color(0xFFF3F5FA));
        final seed = dark
            ? (hc ? const Color(0xFF9EC2FF) : const Color(0xFF7FA8F0))
            : (hc ? const Color(0xFF0027A8) : const Color(0xFF1740B5));
        final baseText =
            dark ? ThemeData.dark().textTheme : ThemeData.light().textTheme;
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'Settings',
          themeMode: dark ? ThemeMode.dark : ThemeMode.light,
          theme: ThemeData(
            useMaterial3: true,
            brightness: dark ? Brightness.dark : Brightness.light,
            scaffoldBackgroundColor: bg,
            colorScheme: ColorScheme.fromSeed(
              brightness: dark ? Brightness.dark : Brightness.light,
              seedColor: seed,
            ),
            textTheme: baseText.apply(
              bodyColor: navy,
              displayColor: navy,
            ),
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler:
                  TextScaler.linear(AppSettings.textScales[settings.size]!),
            ),
            child: child!,
          ),
          home: SettingsScreen(settings: settings),
        );
      },
    );
  }
}

// ---------------------------------------------------------------- screen

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.settings,
    this.bottomNavigationBar,
    this.tts,
  });
  final AppSettings settings;
  final Widget? bottomNavigationBar;
  final FlutterTts? tts;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final FlutterTts _tts = widget.tts ?? FlutterTts();

  AppSettings get s => widget.settings;
  bool get _dark => s.darkMode;
  Color get bg => _dark
      ? (s.contrast ? Colors.black : const Color(0xFF0E1726))
      : Colors.white;
  Color get cardBg => _dark
      ? (s.contrast ? const Color(0xFF121212) : const Color(0xFF162238))
      : Colors.white;
  Color get navy => _dark
      ? Colors.white
      : (s.contrast ? Colors.black : const Color(0xFF0A1A4A));
  Color get blue => _dark
      ? (s.contrast ? const Color(0xFF9EC2FF) : const Color(0xFF7FA8F0))
      : (s.contrast ? const Color(0xFF0027A8) : const Color(0xFF1740B5));
  Color get selectedFg => _dark ? const Color(0xFF0A1A4A) : Colors.white;
  Color get line => _dark
      ? (s.contrast ? Colors.white : const Color(0xFF334366))
      : (s.contrast ? Colors.black : const Color(0xFFD5DAE8));
  Color get muted => _dark
      ? (s.contrast ? const Color(0xFFE0E0E0) : const Color(0xFFB4BED6))
      : (s.contrast ? const Color(0xFF222222) : const Color(0xFF6B7390));

  String? _voiceNotice;

  Future<bool> _isLanguageAvailable(String locale) async {
    try {
      final dynamic result = await _tts
          .isLanguageAvailable(locale)
          .timeout(const Duration(milliseconds: 300));
      if (result is bool) return result;
      if (result is num) return result != 0;
    } catch (_) {
      // Assume available when platform channel does not implement checks.
    }
    return true;
  }

  Future<void> _testVoice() async {
    final bool wantsAr = s.lang == 'ar';
    String targetLang = wantsAr ? 'ar-EG' : 'en-US';
    String phrase = wantsAr ? 'هذا اختبار للصوت' : 'This is a voice test';
    String? notice;

    if (wantsAr && !await _isLanguageAvailable(targetLang)) {
      if (await _isLanguageAvailable('ar')) {
        targetLang = 'ar';
      } else {
        targetLang = 'en-US';
        phrase =
            'Arabic voice is not installed on this device. Using English voice.';
        notice = phrase;
      }
    }

    if (mounted && _voiceNotice != notice) {
      setState(() => _voiceNotice = notice);
    }

    try {
      await _tts.stop();
      await _tts.setLanguage(targetLang);
      await _tts.setSpeechRate(AppSettings.ttsRates[s.rate]);
      await _tts.speak(phrase);
    } catch (_) {
      if (mounted) {
        setState(() {
          _voiceNotice = 'Speech output is unavailable on this device.';
        });
      }
    }
  }

  Future<void> _confirmResetDefaults() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Reset settings to defaults?'),
        content: const Text(
          'This restores speech rate, language, text size, contrast, dark mode, auto-read results, and vibration feedback to their default values.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            style: TextButton.styleFrom(minimumSize: const Size(72, 56)),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: blue,
              foregroundColor: selectedFg,
              minimumSize: const Size(96, 56),
            ),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    s.resetToDefaults();
    setState(() => _voiceNotice = null);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('Settings reset to defaults.')),
      );
    try {
      await _tts.stop();
      await _tts.setLanguage('en-US');
      await _tts.setSpeechRate(AppSettings.ttsRates[s.rate]);
      await _tts.speak('Settings reset to defaults.');
    } catch (_) {
      // Keep reset action successful even if TTS is unavailable.
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) => Scaffold(
        backgroundColor: bg,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: OutlinedButton.icon(
                      onPressed: () => Navigator.maybePop(context),
                      icon: const Icon(Icons.arrow_back, size: 20),
                      label: const Text('Back'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: navy,
                        backgroundColor: cardBg,
                        minimumSize: const Size(56, 56),
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        shape: const StadiumBorder(),
                        side: BorderSide(color: blue, width: 1.5),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Semantics(
                    header: true,
                    child: Text('Settings',
                        style: TextStyle(
                            fontSize: 38,
                            fontWeight: FontWeight.w800,
                            color: navy)),
                  ),
                  _section('Speech'),
                  _card(child: _rateCard()),
                  _testButton(),
                  if (_voiceNotice != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          _voiceNotice!,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: navy,
                          ),
                        ),
                      ),
                    ),
                  _switchCard('Auto-read results', s.autoRead, s.setAutoRead),
                  _card(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Flexible(child: _bold('Speech language')),
                          const SizedBox(width: 8),
                          Text('(speech only)',
                              style: TextStyle(fontSize: 12, color: muted)),
                        ]),
                        const SizedBox(height: 6),
                        Text(
                          'OCR text recognition supports English only.',
                          style: TextStyle(fontSize: 12, color: muted),
                        ),
                        const SizedBox(height: 10),
                        _segmented(
                          const {'en': 'English', 'ar': 'العربية'},
                          s.lang,
                          (value) {
                            if (_voiceNotice != null) {
                              setState(() => _voiceNotice = null);
                            }
                            s.setLang(value);
                          },
                        ),
                      ],
                    ),
                  ),
                  _section('Display'),
                  _card(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _bold('Text size'),
                        const SizedBox(height: 10),
                        _segmented(
                          const {
                            'standard': 'Standard',
                            'large': 'Large',
                            'xl': 'Extra large',
                          },
                          s.size,
                          s.setSize,
                        ),
                      ],
                    ),
                  ),
                  _switchCard('High contrast', s.contrast, s.setContrast),
                  _switchCard('Dark mode', s.darkMode, s.setDarkMode),
                  _section('Feedback'),
                  _switchCard('Vibration feedback', s.vibe, s.setVibe),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: _confirmResetDefaults,
                    icon: const Icon(Icons.restore),
                    label: const Text(
                      'Reset to Defaults',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: navy,
                      backgroundColor: cardBg,
                      minimumSize: const Size.fromHeight(56),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      side: BorderSide(color: blue, width: 1.5),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        bottomNavigationBar: widget.bottomNavigationBar,
      ),
    );
  }

  // ---- pieces

  Widget _bold(String t) => Text(t,
      style: TextStyle(fontWeight: FontWeight.w700, color: navy, fontSize: 15));

  Widget _section(String t) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 6),
        child: Semantics(
          header: true,
          child: Text(t,
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w600, color: muted)),
        ),
      );

  Widget _card({required Widget child}) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: line, width: 1.5),
        ),
        child: child,
      );

  Widget _switchCard(String label, bool value, ValueChanged<bool> onChanged) =>
      Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: line, width: 1.5),
        ),
        child: _switchRow(label, value, onChanged),
      );

  Widget _rateCard() {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(child: _bold('Speech rate')),
            const SizedBox(width: 8),
            Text(AppSettings.rateNames[s.rate],
                style: TextStyle(fontSize: 13, color: navy)),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _squareButton(Icons.remove, 'Decrease speech rate',
                s.rate > 0 ? () => s.setRate(s.rate - 1) : null),
            Expanded(
              child: Semantics(
                label: 'Speech rate level ${s.rate + 1} of 5',
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: List.generate(
                    5,
                    (i) => Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i <= s.rate ? blue : cardBg,
                        border: Border.all(
                          color: i <= s.rate ? blue : line,
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            _squareButton(Icons.add, 'Increase speech rate',
                s.rate < 4 ? () => s.setRate(s.rate + 1) : null),
          ],
        ),
      ],
    );
  }

  Widget _squareButton(IconData icon, String label, VoidCallback? onTap) {
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: label,
      child: Opacity(
        opacity: onTap == null ? 0.4 : 1,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(8),
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                border: Border.all(color: blue, width: 1.5),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: navy),
            ),
          ),
        ),
      ),
    );
  }

  Widget _testButton() => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: OutlinedButton.icon(
          onPressed: _testVoice,
          icon: const Icon(Icons.volume_up),
          label: const Text('Test voice',
              style: TextStyle(fontWeight: FontWeight.w700)),
          style: OutlinedButton.styleFrom(
            foregroundColor: navy,
            backgroundColor: cardBg,
            minimumSize: const Size.fromHeight(56),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            side: BorderSide(color: blue, width: 1.5),
          ),
        ),
      );

  Widget _segmented(
      Map<String, String> items, String value, ValueChanged<String> onChanged) {
    final children = <Widget>[];
    var i = 0;
    for (final e in items.entries) {
      final selected = e.key == value;
      if (i > 0) children.add(Container(width: 1.5, color: blue));
      children.add(Expanded(
        child: Semantics(
          container: true,
          button: true,
          selected: selected,
          inMutuallyExclusiveGroup: true,
          child: Material(
            color: selected ? blue : cardBg,
            child: InkWell(
              onTap: () => onChanged(e.key),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                  child: Center(
                    child: Text(e.value,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: selected ? selectedFg : navy)),
                  ),
                ),
              ),
            ),
          ),
        ),
      ));
      i++;
    }
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: blue, width: 1.5),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }

  Widget _switchRow(String label, bool value, ValueChanged<bool> onChanged) {
    return Semantics(
      container: true,
      toggled: value,
      label: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => onChanged(!value),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(child: ExcludeSemantics(child: _bold(label))),
                Row(children: [
                  ExcludeSemantics(
                    child: Text(value ? 'On' : 'Off',
                        style: TextStyle(color: navy)),
                  ),
                  const SizedBox(width: 8),
                  ExcludeFocus(
                    child: ExcludeSemantics(
                      child: Switch(
                        value: value,
                        onChanged: onChanged,
                        activeThumbColor: cardBg,
                        activeTrackColor: blue,
                        inactiveThumbColor: blue,
                        inactiveTrackColor: cardBg,
                        trackOutlineColor: WidgetStatePropertyAll(blue),
                      ),
                    ),
                  ),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
