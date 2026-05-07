import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get_storage/get_storage.dart';
import 'package:google_fonts/google_fonts.dart';

import '../Helper/TranslationHelper.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  // ===== YOUR ORIGINAL COLORS (unchanged) =====
  static const Color _surface = Color(0xFFF7F7FA);
  static const Color _card = Colors.white;
  static const Color _brand = Colors.red; // <-- your brand
  static const Color _brandDark = Color(
    0xFF0B8F8E,
  ); // <-- your original dark (teal-ish)
  static const Color _textDark = Color(0xFF121826);
  static const Color _textSoft = Color(0xFF6B7280);

  final GetStorage storage = GetStorage();

  bool mainNotif = true;
  bool gameNotif = true;
  bool starlineNotif = true;
  bool jackpotNotif = true;
  String selectedLang = 'en';

  final Map<String, String> languageMap = const {
    'English': 'en',
    'हिंदी': 'hi',
    'తెలుగు': 'te',
    'ಕನ್ನಡ': 'kn',
  };

  /// All visible strings — keys remain English so TranslationHelper
  /// can translate consistently.
  Map<String, String> uiStrings = {
    // Header
    "Settings": "Settings",
    "Manage your preferences": "Manage your preferences",

    // Sections
    "Notification Settings": "Notification Settings",
    "Language Settings": "Language Settings",

    // Switch titles
    "Main Notification": "Main Notification",
    "Game Notification": "Game Notification",
    "Fun Starline Notification": "Fun Starline Notification",
    "Fun Jackpot Notification": "Fun Jackpot Notification",

    // Subtitles
    "Receive app-wide updates": "Receive app-wide updates",
    "Game start/stop alerts": "Game start/stop alerts",
    "Starline session updates": "Starline session updates",
    "Jackpot events & results": "Jackpot events & results",

    // Language help
    "Choose your preferred language": "Choose your preferred language",
  };

  bool _translating = false;

  @override
  void initState() {
    super.initState();
    mainNotif = storage.read('main_notif') ?? true;
    gameNotif = storage.read('game_notif') ?? true;
    starlineNotif = storage.read('starline_notif') ?? true;
    jackpotNotif = storage.read('jackpot_notif') ?? true;
    selectedLang = storage.read('language') ?? 'en';
    _translateUI();
  }

  Future<void> _translateUI() async {
    final lang = selectedLang;
    if (!mounted) return;

    setState(() => _translating = true);

    Future<String> tr(String text) async {
      if (lang == 'en') return text;
      try {
        final out = await TranslationHelper.translate(text, lang);
        return (out.trim().isEmpty) ? text : out;
      } catch (_) {
        return text;
      }
    }

    final updated = <String, String>{};
    for (final key in uiStrings.keys) {
      updated[key] = await tr(key);
    }

    if (!mounted) return;
    setState(() {
      uiStrings = updated;
      _translating = false;
    });
  }

  void _saveNotification(String key, bool value) {
    HapticFeedback.selectionClick();
    storage.write(key, value);
  }

  Future<void> _saveLanguage(String langCode) async {
    HapticFeedback.lightImpact();
    storage.write('language', langCode);
    setState(() => selectedLang = langCode);
    await _translateUI(); // live update
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      body: SafeArea(
        child: Stack(
          children: [
            SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Header(
                    title: uiStrings["Settings"] ?? "Settings",
                    subtitle:
                        uiStrings["Manage your preferences"] ??
                        "Manage your preferences",
                    brand: _brand, // uses your red
                  ),
                  const SizedBox(height: 16),

                  _SectionTitle(
                    text:
                        uiStrings["Notification Settings"] ??
                        "Notification Settings",
                    icon: Icons.notifications_active_rounded,
                    color: _brand, // your red
                  ),
                  const SizedBox(height: 8),
                  _Card(
                    child: Column(
                      children: [
                        _SwitchTile(
                          icon: Icons.notifications_rounded,
                          title:
                              uiStrings["Main Notification"] ??
                              "Main Notification",
                          subtitle:
                              uiStrings["Receive app-wide updates"] ??
                              "Receive app-wide updates",
                          value: mainNotif,
                          brand: _brand,
                          onChanged: (val) {
                            setState(() => mainNotif = val);
                            _saveNotification('main_notif', val);
                          },
                        ),
                        const Divider(height: 0),
                        _SwitchTile(
                          icon: Icons.sports_esports_outlined,
                          title:
                              uiStrings["Game Notification"] ??
                              "Game Notification",
                          subtitle:
                              uiStrings["Game start/stop alerts"] ??
                              "Game start/stop alerts",
                          value: gameNotif,
                          brand: _brand,
                          onChanged: (val) {
                            setState(() => gameNotif = val);
                            _saveNotification('game_notif', val);
                          },
                        ),
                        const Divider(height: 0),
                        _SwitchTile(
                          icon: Icons.star_rate_rounded,
                          title:
                              uiStrings["Fun Starline Notification"] ??
                              "Fun Starline Notification",
                          subtitle:
                              uiStrings["Starline session updates"] ??
                              "Starline session updates",
                          value: starlineNotif,
                          brand: _brand,
                          onChanged: (val) {
                            setState(() => starlineNotif = val);
                            _saveNotification('starline_notif', val);
                          },
                        ),
                        const Divider(height: 0),
                        _SwitchTile(
                          icon: Icons.workspace_premium_outlined,
                          title:
                              uiStrings["Fun Jackpot Notification"] ??
                              "Fun Jackpot Notification",
                          subtitle:
                              uiStrings["Jackpot events & results"] ??
                              "Jackpot events & results",
                          value: jackpotNotif,
                          brand: _brand,
                          onChanged: (val) {
                            setState(() => jackpotNotif = val);
                            _saveNotification('jackpot_notif', val);
                          },
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  _SectionTitle(
                    text: uiStrings["Language Settings"] ?? "Language Settings",
                    icon: Icons.translate_rounded,
                    color: _brand,
                  ),
                  const SizedBox(height: 8),
                  _Card(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 14, 12, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            uiStrings["Choose your preferred language"] ??
                                "Choose your preferred language",
                            style: GoogleFonts.poppins(
                              fontSize: 13.5,
                              color: _textSoft,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: languageMap.entries.map((e) {
                              final isSelected = selectedLang == e.value;
                              return ChoiceChip(
                                label: Text(
                                  e.key,
                                  style: GoogleFonts.poppins(
                                    fontWeight: isSelected
                                        ? FontWeight.w700
                                        : FontWeight.w600,
                                  ),
                                ),
                                selected: isSelected,
                                onSelected: (sel) {
                                  if (!sel) return;
                                  _saveLanguage(e.value);
                                },
                                backgroundColor: Colors.grey.shade100,
                                selectedColor: _brand.withOpacity(.15),
                                // NOTE: uses your original _brandDark (teal) exactly as-is
                                labelStyle: TextStyle(
                                  color: isSelected ? _brandDark : _textDark,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  side: BorderSide(
                                    color: isSelected
                                        ? _brand
                                        : Colors.grey.shade300,
                                    width: 1.2,
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 6),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 32),
                ],
              ),
            ),

            if (_translating)
              Positioned.fill(
                child: IgnorePointer(
                  ignoring: true,
                  child: Container(
                    color: Colors.transparent,
                    alignment: Alignment.topCenter,
                    padding: const EdgeInsets.only(top: 8),
                    child: const LinearProgressIndicator(
                      color: _brand,
                      backgroundColor: Colors.transparent,
                      minHeight: 2,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/* ============== UI Pieces ============== */

class _Header extends StatelessWidget {
  final String title;
  final String subtitle;
  final Color brand;
  const _Header({
    required this.title,
    required this.subtitle,
    required this.brand,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          height: 44,
          width: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: brand, // uses your red
          ),
          child: const Icon(Icons.settings_rounded, color: Colors.white),
        ),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: GoogleFonts.poppins(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: Colors.black,
              ),
            ),
            Text(
              subtitle,
              style: GoogleFonts.poppins(fontSize: 12.5, color: Colors.black38),
            ),
          ],
        ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  final IconData icon;
  final Color color;
  const _SectionTitle({
    required this.text,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [color.withOpacity(.20), color.withOpacity(.10)],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 8),
          Text(
            text,
            style: GoogleFonts.poppins(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: Colors.black,
            ),
          ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  final Widget child;
  const _Card({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 12,
            offset: Offset(0, 6),
          ),
        ],
        border: Border.all(color: Color(0xFFECEFF3)),
      ),
      child: child,
    );
  }
}

class _SwitchTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final Color brand;

  const _SwitchTile({
    required this.icon,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
    required this.brand,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: brand.withOpacity(.12), // red with opacity (your brand)
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: brand),
      ),
      title: Text(
        title,
        style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 14.5),
      ),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle!,
              style: GoogleFonts.poppins(fontSize: 12.5, color: Colors.black38),
            ),
      trailing: Switch(
        value: value,
        onChanged: onChanged,
        activeColor: Colors.white,
        activeTrackColor: brand, // red track
        inactiveThumbColor: Colors.white,
        inactiveTrackColor: const Color(0xFFD1D5DB),
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }
}
