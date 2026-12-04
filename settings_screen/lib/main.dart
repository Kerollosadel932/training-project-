import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ---------------------------------------------------------------- state

class AppSettings extends ChangeNotifier {
  AppSettings(this._prefs) {
    rate = _prefs.getInt('rate') ?? 2;
    lang = _prefs.getString('lang') ?? 'en';
    size = _prefs.getString('size') ?? 'large';
    contrast = _prefs.getBool('contrast') ?? false;
    vibe = _prefs.getBool('vibe') ?? true;
  }

  final SharedPreferences _prefs;

  int rate = 2; // 0..4
  String lang = 'en'; // en | ar
  String size = 'large'; // standard | large | xl
  bool contrast = false;
  bool vibe = true;

  static const rateNames = ['Very slow', 'Slow', 'Normal', 'Fast', 'Very fast'];
  static const ttsRates = [0.25, 0.35, 0.5, 0.6, 0.75];
  static const textScales = {'standard': 0.875, 'large': 1.0, 'xl': 1.2};

  void _changed() {
    _prefs.setInt('rate', rate);
    _prefs.setString('lang', lang);
    _prefs.setString('size', size);
    _prefs.setBool('contrast', contrast);
    _prefs.setBool('vibe', vibe);
    if (vibe) HapticFeedback.lightImpact();
    notifyListeners();
  }

  void setRate(int v) {
    rate = v.clamp(0, 4);
    _changed();
  }

  void setLang(String v) {
    lang = v;
    _changed();
  }

  void setSize(String v) {
    size = v;
    _changed();
  }

  void setContrast(bool v) {
    contrast = v;
    _changed();
  }

  void setVibe(bool v) {
    vibe = v;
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
        final navy = hc ? Colors.black : const Color(0xFF0A1A4A);
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'Settings',
          theme: ThemeData(
            useMaterial3: true,
            scaffoldBackgroundColor:
                hc ? Colors.white : const Color(0xFFF3F5FA),
            colorScheme: ColorScheme.fromSeed(
              seedColor: hc ? const Color(0xFF0027A8) : const Color(0xFF1740B5),
            ),
            textTheme: ThemeData.light().textTheme.apply(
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
  const SettingsScreen({super.key, required this.settings});
  final AppSettings settings;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final FlutterTts _tts = FlutterTts();

  AppSettings get s => widget.settings;
  Color get navy => s.contrast ? Colors.black : const Color(0xFF0A1A4A);
  Color get blue => s.contrast ? const Color(0xFF0027A8) : const Color(0xFF1740B5);
  Color get line => s.contrast ? Colors.black : const Color(0xFFD5DAE8);
  Color get muted => s.contrast ? const Color(0xFF222222) : const Color(0xFF6B7390);

  Future<void> _testVoice() async {
    final isAr = s.lang == 'ar';
    await _tts.stop();
    await _tts.setLanguage(isAr ? 'ar-EG' : 'en-US');
    await _tts.setSpeechRate(AppSettings.ttsRates[s.rate]);
    await _tts.speak(isAr ? 'هذا اختبار للصوت' : 'This is a voice test');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: () => Navigator.maybePop(context),
                    icon: const Icon(Icons.arrow_back, size: 18),
                    label: const Text('Back'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: navy,
                      backgroundColor: Colors.white,
                      shape: const StadiumBorder(),
                      side: BorderSide(color: blue, width: 1.5),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text('Settings',
                    style: TextStyle(
                        fontSize: 38, fontWeight: FontWeight.w800, color: navy)),
                _section('Speech'),
                _card(child: _rateCard()),
                _testButton(),
                _card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Flexible(child: _bold('Speech language')),
                        const SizedBox(width: 8),
                        Text('(optional)',
                            style: TextStyle(fontSize: 12, color: muted)),
                      ]),
                      const SizedBox(height: 10),
                      _segmented(
                        const {'en': 'English', 'ar': 'العربية'},
                        s.lang,
                        s.setLang,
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
                _card(
                  child: _switchRow(
                      'High contrast', s.contrast, s.setContrast),
                ),
                _section('Feedback'),
                _card(
                  child: _switchRow('Vibration feedback', s.vibe, s.setVibe),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---- pieces

  Widget _bold(String t) => Text(t,
      style: TextStyle(fontWeight: FontWeight.w700, color: navy, fontSize: 15));

  Widget _section(String t) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 6),
        child: Text(t,
            style: TextStyle(
                fontSize: 12, fontWeight: FontWeight.w600, color: muted)),
      );

  Widget _card({required Widget child}) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: line, width: 1.5),
        ),
        child: child,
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
            Semantics(
              label: 'Speech rate level ${s.rate + 1} of 5',
              child: Row(
                children: List.generate(
                  5,
                  (i) => Container(
                    width: 14,
                    height: 14,
                    margin: const EdgeInsets.symmetric(horizontal: 11),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i <= s.rate ? blue : const Color(0xFFC5CBDA),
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
      label: label,
      child: Opacity(
        opacity: onTap == null ? 0.4 : 1,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              border: Border.all(color: blue, width: 1.5),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: navy),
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
            backgroundColor: Colors.white,
            minimumSize: const Size.fromHeight(52),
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
      if (i > 0) children.add(Container(width: 1.5, height: 44, color: blue));
      children.add(Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          child: InkWell(
            onTap: () => onChanged(e.key),
            child: Container(
              height: 44,
              alignment: Alignment.center,
              color: selected ? blue : Colors.white,
              child: Text(e.value,
                  style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: selected ? Colors.white : navy)),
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
      child: Row(children: children),
    );
  }

  Widget _switchRow(String label, bool value, ValueChanged<bool> onChanged) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(child: _bold(label)),
        Row(children: [
          Text(value ? 'On' : 'Off', style: TextStyle(color: navy)),
          const SizedBox(width: 8),
          Switch(
            value: value,
            onChanged: onChanged,
            activeThumbColor: Colors.white,
            activeTrackColor: blue,
            inactiveThumbColor: blue,
            inactiveTrackColor: Colors.white,
            trackOutlineColor: WidgetStatePropertyAll(blue),
          ),
        ]),
      ],
    );
  }
}
