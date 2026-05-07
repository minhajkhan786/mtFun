import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:funmatka/KingStarline&Jackpot/games/StarlineDoublePana.dart';
import 'package:funmatka/KingStarline&Jackpot/games/StarlineSPDPTPScreen.dart';
import 'package:funmatka/KingStarline&Jackpot/games/StarlineSPMotorsScreen.dart';
import 'package:funmatka/KingStarline&Jackpot/games/StarlineSinglePana.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:http/http.dart' as http;

import '../Helper/TranslationHelper.dart';
import '../Helper/UserController.dart';
import '../ulits/ColorsR.dart';
import '../ulits/Constents.dart';
import 'games/StarlineDPMotorsScreen.dart';
import 'games/StarlineOddEvenBoardScreen.dart';
import 'games/StarlineSingleDigit.dart';
import 'games/StarlineTriplePana.dart';

// ---------------- MODEL ----------------
class KingStarlineBidType {
  final int id;
  final String title;
  final String image;
  final String type;
  final bool digitPannaStatus;
  String translatedTitle;

  KingStarlineBidType({
    required this.id,
    required this.title,
    required this.image,
    required this.type,
    required this.digitPannaStatus,
    this.translatedTitle = '',
  });

  factory KingStarlineBidType.fromJson(Map<String, dynamic> json) {
    return KingStarlineBidType(
      id: json['id'] ?? 0,
      title: json['name']?.toString() ?? '',
      image: json['image']?.toString() ?? '',
      type: json['type']?.toString() ?? '',
      digitPannaStatus: (json['digitPannaStatus'] ?? false) == true,
    );
  }

  void updateTranslatedTitle(String s) => translatedTitle = s;
}

// ---------------- SCREEN ----------------
class KingStarlineOptionScreen extends StatefulWidget {
  final String gameTime;
  final String title;
  final dynamic starlineGameId;
  final bool paanaStatus;
  final String registeredId;

  const KingStarlineOptionScreen({
    super.key,
    required this.gameTime,
    required this.title,
    required this.starlineGameId,
    required this.paanaStatus,
    required this.registeredId,
  });

  @override
  State<KingStarlineOptionScreen> createState() =>
      _KingStarlineOptionScreenState();
}

class _KingStarlineOptionScreenState extends State<KingStarlineOptionScreen> {
  List<KingStarlineBidType> _options = [];
  bool _isLoading = true;

  final GetStorage _storage = GetStorage();
  final UserController userController = Get.isRegistered<UserController>()
      ? Get.find<UserController>()
      : Get.put(UserController(), permanent: true);

  late String _lang;
  final Map<String, String> _tcache = {};

  Future<String>? _tNetworkErr;
  Future<String>? _tNoTypes;
  Future<String>? _tAuthErr;
  Future<String>? _tFailLoad;
  Future<String>? _tNoScreen;

  @override
  void initState() {
    super.initState();
    _lang = _storage.read('selectedLanguage') ?? 'en';
    _preTranslate();
    fetchTypes();

    _storage.listenKey('selectedLanguage', (v) {
      if (v is String && v != _lang) {
        _lang = v;
        _tcache.clear();
        _preTranslate();
        fetchTypes();
      }
    });
  }

  void _preTranslate() {
    _tNetworkErr = _tr('Network error. Please try again later.');
    _tNoTypes = _tr('No Starline games available.\nPlease try again later.');
    _tAuthErr = _tr('Authentication error: Please log in again.');
    _tFailLoad = _tr('Failed to load starline bid types:');
    _tNoScreen = _tr('No screen configured for game type:');
  }

  Future<String> _tr(String s) async {
    if (_lang == 'en') return s;
    final key = '$s:$_lang';
    if (_tcache.containsKey(key)) return _tcache[key]!;
    final cached = _storage.read('translation_$key');
    if (cached is String) {
      _tcache[key] = cached;
      return cached;
    }
    try {
      final out = await TranslationHelper.translate(s, _lang);
      if (out.isNotEmpty) {
        _tcache[key] = out;
        _storage.write('translation_$key', out);
        return out;
      }
      return s;
    } catch (_) {
      return s;
    }
  }

  Future<void> fetchTypes() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _options = [];
    });

    final token = _storage.read('accessToken')?.toString() ?? '';
    if (token.isEmpty) {
      setState(() => _isLoading = false);
      final m =
          await (_tAuthErr ??
              Future.value('Authentication error: Please log in again.'));
      _snack(m);
      return;
    }

    try {
      final res = await http.get(
        Uri.parse('${Constant.apiEndpoint}starline-game-bid-type'),
        headers: {
          'deviceId': 'qwerr',
          'deviceName': 'sm2233',
          'accessStatus': '1',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data['status'] == true && data['info'] is List) {
          final list = (data['info'] as List)
              .map(
                (e) => KingStarlineBidType.fromJson(
                  (e as Map).cast<String, dynamic>(),
                ),
              )
              .toList();

          // titles translate
          await Future.wait(
            list.map((o) async {
              o.updateTranslatedTitle(await _tr(o.title));
            }),
          );

          if (!mounted) return;
          setState(() {
            _options = list;
            _isLoading = false;
          });
        } else {
          setState(() => _isLoading = false);
          final m =
              await (_tNoTypes ??
                  Future.value(
                    'No Starline games available.\nPlease try again later.',
                  ));
          _snack(m);
        }
      } else {
        setState(() => _isLoading = false);
        final m =
            await (_tFailLoad ??
                Future.value('Failed to load starline bid types:'));
        _snack('$m ${res.statusCode}');
      }
    } catch (e) {
      setState(() => _isLoading = false);
      final m =
          await (_tNetworkErr ??
              Future.value('Network error. Please try again later.'));
      _snack(m);
    }
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  // ---- Accent color helpers to match screenshot ----
  Color _accentFor(KingStarlineBidType it) {
    final t = (it.translatedTitle.isEmpty ? it.title : it.translatedTitle)
        .toLowerCase();
    if (t.contains('single digit')) return const Color(0xFFE74C3C); // red
    if (t.contains('single pana')) return const Color(0xFF2ECC71); // green
    if (t.contains('double pana')) return const Color(0xFF7D3CFF); // purple
    if (t.contains('triple pana')) return const Color(0xFFF39C12); // orange
    if (t.contains('sp, dp, tp')) return const Color(0xFF16A085); // teal/blue
    if (t.contains('sp motor')) return const Color(0xFFF39C12); // orange
    if (t.contains('dp motor')) return const Color(0xFFA3CB1C); // lime
    if (t.contains('two digit')) return const Color(0xFF7D3CFF); // purple
    return ColorsR.appColorRed;
  }

  List<Color> _gradients(Color base) => [
    base.withOpacity(.95),
    base.withOpacity(.75),
  ];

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
        // Screenshot में बीच में सिर्फ time है
        title: Text(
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
                  'No Starline games available.\nPlease try again later.',
                  textAlign: TextAlign.center,
                ),
              )
            : Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                child: GridView.count(
                  crossAxisCount: 2,
                  mainAxisSpacing: 16,
                  crossAxisSpacing: 16,
                  children: _options
                      .map((it) => _optionTile(it, brandRed))
                      .toList(),
                ),
              ),
      ),
    );
  }

  Widget _optionTile(KingStarlineBidType item, Color brandRed) {
    final String nextTitle = "${widget.title}, ${item.translatedTitle}";
    final Color accent = _accentFor(item);

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () async {
        final type = item.type.toLowerCase().trim();
        Widget? page;

        switch (type) {
          case 'singledigits':
            page = StarlineSingleDigitBetScreen(
              title: nextTitle,
              gameId: widget.starlineGameId,
              gameName: item.title,
              gameCategoryType: item.type,
              selectionStatus: item.digitPannaStatus,
            );
            break;
          case 'oddeven':
            page = StarlineOddEvenBoardScreen(
              title: nextTitle,
              gameId: widget.starlineGameId,
              gameType: item.type,
              selectionStatus: true,
            );
            break;
          case 'singlepana':
            page = StarlineSinglePannaScreen(
              title: nextTitle,
              gameId: widget.starlineGameId,
              gameName: item.title,
              gameType: item.type,
              selectionStatus: true,
            );
            break;
          case 'doublepana':
            page = StarlineDoublePanaBetScreen(
              title: nextTitle,
              gameId: widget.starlineGameId,
              gameName: item.title,
              gameCategoryType: item.type,
              selectionStatus: true,
            );
            break;
          case 'triplepana':
            page = StarlineTPMotorsScreen(
              title: nextTitle,
              gameId: widget.starlineGameId,
              gameName: item.title,
              selectionStatus: true,
              gameCategoryType: item.type,
            );
            break;
          case 'spdptp':
            page = StarlineSpDpTpScreen(
              screenTitle: nextTitle,
              gameId: widget.starlineGameId,
              gameType: item.type,
            );
            break;
          case 'spmotor':
            page = StarlineSPMotorsScreen(
              title: nextTitle,
              gameId: widget.starlineGameId,
              gameName: item.title,
              gameCategoryType: item.type,
            );
            break;
          case 'dpmotor':
            page = StarlineDPMotorsScreen(
              title: nextTitle,
              gameId: widget.starlineGameId,
              gameName: item.title,
              gameCategoryType: item.type,
            );
            break;
          default:
            final m =
                await (_tNoScreen ??
                    Future.value('No screen configured for game type:'));
            _snack("$m '${item.type}'");
        }

        if (page != null && mounted) {
          Navigator.push(context, MaterialPageRoute(builder: (_) => page!));
        }
      },
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: const Color(0xFFD1D5DB), width: 1),
          borderRadius: BorderRadius.circular(16),
          boxShadow: const [
            BoxShadow(
              color: Color(0x11000000),
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
        child: Column(
          children: [
            // gradient circle with API icon inside
            Container(
              width: 82,
              height: 82,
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
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Image.network(
                  item.image, // <-- API icon shown as-is
                  fit: BoxFit.contain,
                  color: Colors.white,
                  errorBuilder: (_, __, ___) => const Icon(
                    Icons.image_not_supported_rounded,
                    color: Colors.white,
                    size: 34,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            // colored underline bar
            Container(
              height: 4,
              width: 72,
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
                color: Colors.black87,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
