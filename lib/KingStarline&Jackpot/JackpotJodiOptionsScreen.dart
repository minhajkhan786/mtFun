import 'dart:convert';
import 'dart:developer';

import 'package:flutter/material.dart';
import 'package:funmatka/KingStarline&Jackpot/games/StarlineJodiBidScreen.dart';
import 'package:funmatka/KingStarline&Jackpot/games/StarlineTriplePana.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:http/http.dart' as http;

import '../Helper/TranslationHelper.dart';
import '../Helper/UserController.dart';
import '../ulits/ColorsR.dart';
import '../ulits/Constents.dart';
import 'games/StarlineDPMotorsScreen.dart';
import 'games/StarlineOddEvenBoardScreen.dart';
import 'games/StarlineSPDPTPScreen.dart';
import 'games/StarlineSPMotorsScreen.dart';
import 'games/StarlineSingleDigit.dart';
import 'games/StarlineSinglePana.dart';

// ---------------- MODEL ----------------
class JackpotBidType {
  final int id;
  final String title;
  final String image;
  final String type;
  late String translatedTitle;
  final bool sessionSelection;
  final bool digitJodiStatus;

  JackpotBidType({
    required this.id,
    required this.title,
    required this.image,
    required this.type,
    required this.sessionSelection,
    required this.digitJodiStatus,
    String translatedTitle = '',
  }) : translatedTitle = translatedTitle;

  factory JackpotBidType.fromJson(Map<String, dynamic> json) {
    return JackpotBidType(
      id: json['id'] ?? 0,
      title: json['name']?.toString() ?? '',
      image: json['image']?.toString() ?? '',
      type: json['type']?.toString() ?? '',
      sessionSelection: (json['sessionSelection'] ?? false) == true,
      digitJodiStatus: (json['digitJodiStatus'] ?? false) == true,
    );
  }

  void updateTranslatedTitle(String newTitle) {
    translatedTitle = newTitle;
  }
}

// ---------------- SCREEN ----------------
class JackpotJodiOptionsScreen extends StatefulWidget {
  final String gameTime;
  final int gameId;
  final String title;
  final bool digitJodiStatus;
  final bool sessionSelection;

  const JackpotJodiOptionsScreen({
    super.key,
    required this.gameTime,
    required this.gameId,
    required this.title,
    required this.digitJodiStatus,
    required this.sessionSelection,
  });

  @override
  State<JackpotJodiOptionsScreen> createState() =>
      _JackpotJodiOptionsScreenState();
}

class _JackpotJodiOptionsScreenState extends State<JackpotJodiOptionsScreen> {
  List<JackpotBidType> _options = [];
  bool _isLoading = true;

  final GetStorage _storage = GetStorage();
  late String _currentLanguageCode;

  final Map<String, String> _translationCache = {};

  Future<String>? _translatedNetworkErrorTextFuture;
  Future<String>? _translatedNoBidTypesTextFuture;
  Future<String>? _translatedAuthenticationErrorTextFuture;
  Future<String>? _translatedFailedToLoadTextFuture;
  Future<String>? _translatedNoScreenConfiguredTextFuture;

  final UserController userController = Get.isRegistered<UserController>()
      ? Get.find<UserController>()
      : Get.put(UserController(), permanent: true);

  @override
  void initState() {
    super.initState();

    _currentLanguageCode = _storage.read('selectedLanguage') ?? 'en';
    _preTranslateFixedTexts();

    _storage.listenKey('selectedLanguage', (value) {
      if (value is String && value != _currentLanguageCode) {
        _currentLanguageCode = value;
        _translationCache.clear();
        _preTranslateFixedTexts();
        fetchJackpotBidTypes();
      }
    });

    fetchJackpotBidTypes();
  }

  void _preTranslateFixedTexts() {
    _translatedNetworkErrorTextFuture = _getTranslatedText(
      'Network error. Please try again later.',
    );
    _translatedNoBidTypesTextFuture = _getTranslatedText(
      'No jackpot bid types available or failed to load.',
    );
    _translatedAuthenticationErrorTextFuture = _getTranslatedText(
      'Authentication error: Please log in again.',
    );
    _translatedFailedToLoadTextFuture = _getTranslatedText(
      'Failed to load jackpot bid types:',
    );
    _translatedNoScreenConfiguredTextFuture = _getTranslatedText(
      'No screen configured for game type:',
    );
  }

  Future<String> _getTranslatedText(String text) async {
    if (_currentLanguageCode == 'en') return text;

    final cacheKey = '$text:$_currentLanguageCode';
    if (_translationCache.containsKey(cacheKey))
      return _translationCache[cacheKey]!;

    final stored = _storage.read('translation_$cacheKey');
    if (stored is String) {
      _translationCache[cacheKey] = stored;
      return stored;
    }

    try {
      final translated = await TranslationHelper.translate(
        text,
        _currentLanguageCode,
      );
      if (translated.isNotEmpty) {
        _translationCache[cacheKey] = translated;
        _storage.write('translation_$cacheKey', translated);
        return translated;
      }
      return text;
    } catch (_) {
      return text;
    }
  }

  Future<void> fetchJackpotBidTypes() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _options = [];
    });

    final url = Uri.parse('${Constant.apiEndpoint}jackpot-game-bid-type');
    final bearerToken = _storage.read("accessToken")?.toString() ?? '';

    if (bearerToken.isEmpty) {
      if (mounted) setState(() => _isLoading = false);
      final msg =
          await _translatedAuthenticationErrorTextFuture ??
          'Authentication error: Please log in again.';
      _snack(msg);
      return;
    }

    final headers = {
      'deviceId': 'qwerr',
      'deviceName': 'sm2233',
      'accessStatus': '1',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $bearerToken',
    };

    try {
      final res = await http.get(url, headers: headers);
      if (!mounted) return;

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        log('Jackpot bid types: ${jsonEncode(data)}');

        if (data['status'] == true && data['info'] is List) {
          final list = (data['info'] as List)
              .map(
                (e) =>
                    JackpotBidType.fromJson((e as Map).cast<String, dynamic>()),
              )
              .toList();

          // translate titles
          await Future.wait(
            list.map((o) async {
              o.updateTranslatedTitle(await _getTranslatedText(o.title));
            }),
          );

          if (!mounted) return;
          setState(() {
            _options = list;
            _isLoading = false;
          });
        } else {
          if (mounted) setState(() => _isLoading = false);
          final msg =
              await _translatedNoBidTypesTextFuture ??
              'No jackpot bid types available or failed to load.';
          _snack(msg);
        }
      } else {
        if (mounted) setState(() => _isLoading = false);
        final msg =
            await _translatedFailedToLoadTextFuture ??
            'Failed to load jackpot bid types:';
        _snack('$msg ${res.statusCode}');
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
      final msg =
          await _translatedNetworkErrorTextFuture ??
          'Network error. Please try again later.';
      _snack(msg);
    }
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  // ---------- Accent helpers (for pixel-like UI) ----------
  Color _accentFor(JackpotBidType item) {
    final t = (item.translatedTitle.isEmpty ? item.title : item.translatedTitle)
        .toLowerCase();
    if (t.contains('red bracket')) return ColorsR.appColorRed;
    if (t.contains('digit') && t.contains('jodi'))
      return const Color(0xFFE65C5C); // coral
    if (t.contains('group')) return const Color(0xFFF1C40F); // yellow
    if (t.contains('jodi')) return const Color(0xFF0FB5A8); // teal
    if (t.contains('odd')) return ColorsR.appColorGreen;

    return ColorsR.appColorRed;
  }

  IconData _iconFor(JackpotBidType item) {
    final t = (item.translatedTitle.isEmpty ? item.title : item.translatedTitle)
        .toLowerCase();
    if (t.contains('red bracket')) return Icons.code_rounded;
    if (t.contains('group')) return Icons.groups_2_rounded;
    if (t.contains('digit')) return Icons.casino_rounded;
    if (t.contains('jodi')) return Icons.casino_rounded;
    return Icons.videogame_asset_rounded;
  }

  // gradient for the colored circle
  List<Color> _gradients(Color base) {
    return [base.withOpacity(.95), base.withOpacity(.75)];
  }

  @override
  Widget build(BuildContext context) {
    final Color brandRed = ColorsR.appColorRed;
    const Color surface = Color(0xFFF9F9FB);

    return Scaffold(
      backgroundColor: surface,
      appBar: AppBar(
        backgroundColor: surface,
        elevation: 0,
        centerTitle: false,
        leadingWidth: 50,
        leading: Padding(
          padding: const EdgeInsets.only(left: 12),
          child: InkWell(
            onTap: () => Navigator.pop(context),
            borderRadius: BorderRadius.circular(24),
            child: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: brandRed,
                shape: BoxShape.circle,
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x22000000),
                    blurRadius: 8,
                    offset: Offset(0, 3),
                  ),
                ],
              ),
              child: const Icon(
                Icons.arrow_back_ios_new_rounded,
                color: Colors.white,
                size: 18,
              ),
            ),
          ),
        ),
        title: Text(
          // screenshot में सिर्फ time दिख रहा है
          widget.gameTime,
          style: const TextStyle(
            color: Colors.black87,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      body: SafeArea(
        child: _isLoading
            ? Center(
                child: SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(
                    strokeWidth: 3,
                    color: brandRed,
                  ),
                ),
              )
            : _options.isEmpty
            ? const Center(
                child: Text(
                  'No jackpot bid types available or failed to load.',
                  textAlign: TextAlign.center,
                ),
              )
            : Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 16),
                child: GridView.count(
                  crossAxisCount: 2,
                  mainAxisSpacing: 16,
                  crossAxisSpacing: 16,
                  children: _options
                      .map((item) => _optionItem(item, brandRed))
                      .toList(),
                ),
              ),
      ),
    );
  }

  Widget _optionItem(JackpotBidType item, Color brandRed) {
    final String nextScreenTitle = "${widget.title}, ${item.translatedTitle}";
    final Color accent = _accentFor(item);
    final IconData icon = _iconFor(item);

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () async {
        Widget? page;
        final type = item.type.toLowerCase().trim();

        switch (type) {
          case 'singledigits':
            page = StarlineSingleDigitBetScreen(
              title: nextScreenTitle,
              gameId: widget.gameId,
              gameName: item.title,
              gameCategoryType: item.type,
              selectionStatus: true,
            );
            break;
          case 'oddeven':
            page = StarlineOddEvenBoardScreen(
              title: nextScreenTitle,
              gameId: widget.gameId,
              gameName: item.title,
              gameType: item.type,
              selectionStatus: true,
            );
            break;
          case 'singlepana':
            page = StarlineSinglePannaScreen(
              title: nextScreenTitle,
              gameId: widget.gameId,
              gameName: item.title,
              gameType: item.type,
              selectionStatus: true,
            );
            break;
          case 'doublepana':
            page = StarlineDPMotorsScreen(
              title: nextScreenTitle,
              gameId: widget.gameId,
              gameName: item.title,
              gameCategoryType: item.type,
            );
            break;
          case 'triplepana':
            page = StarlineTPMotorsScreen(
              title: nextScreenTitle,
              gameId: widget.gameId,
              gameName: item.title,
              selectionStatus: true,
              gameCategoryType: item.type,
            );
            break;
          case 'spdptp':
            page = StarlineSpDpTpScreen(
              screenTitle: nextScreenTitle,
              gameId: widget.gameId,
              gameType: item.type,
            );
            break;
          case 'spmotor':
            page = StarlineSPMotorsScreen(
              title: nextScreenTitle,
              gameId: widget.gameId,
              gameName: item.title,
              gameCategoryType: item.type,
            );
            break;
          case 'dpmotor':
            page = StarlineDPMotorsScreen(
              title: nextScreenTitle,
              gameId: widget.gameId,
              gameName: item.title,
              gameCategoryType: item.type,
            );
            break;
          case 'jodi':
            page = StarlineJodiBidScreen(
              title: nextScreenTitle,
              gameId: widget.gameId,
              gameName: item.title,
              gameType: item.type,
            );
            break;
          default:
            final msg =
                await (_translatedNoScreenConfiguredTextFuture ??
                    Future.value('No screen configured for game type:'));
            _snack("$msg '${item.type}'");
        }

        if (page != null && mounted) {
          Navigator.push(context, MaterialPageRoute(builder: (_) => page!));
        }
      },
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: const Color(0xFFD7D7D7), width: 1),
          borderRadius: BorderRadius.circular(14),
          boxShadow: const [
            BoxShadow(
              color: Color(0x11000000),
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.start,
          children: [
            // colored circle with gradient
            Container(
              width: 70,
              height: 70,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: _gradients(accent),
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x22000000),
                    blurRadius: 10,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: Center(
                child: Image.network(
                  item.image,
                  height: 40,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 10),
            // small underline colored bar
            Container(
              height: 4,
              width: 64,
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            const SizedBox(height: 10),
            // label
            Text(
              item.translatedTitle,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: Color(0xFF0D1333),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
