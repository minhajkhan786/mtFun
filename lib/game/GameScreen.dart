import 'dart:convert';
import 'dart:developer';

import 'package:flutter/material.dart';
// === Your game screens (unchanged) ===
import 'package:funmatka/game/Jodi/JodiBulkScreen.dart';
import 'package:funmatka/game/Panna/DoublePana/DoublePana.dart';
import 'package:funmatka/game/Panna/SinglePanna/SinglePanna.dart';
import 'package:funmatka/game/Panna/SinglePanna/SinglePannaBulk.dart'
    hide SingleDigitsBulkScreen;
import 'package:funmatka/game/RedBracket/RedBracketScreen.dart';
import 'package:funmatka/game/SPDPTPScreen/ChoiceSpDpTpBoardScreen.dart';
import 'package:funmatka/game/SPDPTPScreen/SPMotors.dart';
import 'package:funmatka/game/SPDPTPScreen/SpDpTpBoardScreen.dart';
import 'package:funmatka/game/SPDPTPScreen/TPMotorScreen.dart';
import 'package:funmatka/game/Sangam/FullSangamBoardScreen.dart';
import 'package:funmatka/game/Sangam/HalfSangamABoardScreen.dart';
import 'package:funmatka/game/Sangam/HalfSangamBBoardScreen.dart';
import 'package:get_storage/get_storage.dart';
import 'package:http/http.dart' as http;

import '../Helper/TranslationHelper.dart';
import '../ulits/Constents.dart';
import 'DigitBasedBoard/DigitBasedBoardScreen.dart';
import 'GameItem.dart';
import 'Jodi/JodiBidScreen.dart';
import 'Jodi/group_jodi_screen.dart';
import 'OddEvenBoard/OddEvenBoardScreen.dart';
import 'PannelGroup/PannelGroup.dart';
import 'SPDPTPScreen/DPMotors.dart';
import 'SingleDigitBetScreen/SingleDigitBetScreen.dart';
import 'SingleDigitBetScreen/SingleDigitsBulkScreen.dart';
import 'TwoDigitPanel/TwoDigitPanel.dart';

class GameMenuScreen extends StatefulWidget {
  final String title;
  final int gameId;
  final bool openSessionStatus;
  final bool closeSessionStatus;

  const GameMenuScreen({
    super.key,
    required this.title,
    required this.gameId,
    required this.openSessionStatus,
    required this.closeSessionStatus,
  });

  @override
  State<GameMenuScreen> createState() => _GameMenuScreenState();
}

class _GameMenuScreenState extends State<GameMenuScreen> {
  Future<List<GameItem>>? _futureGames;
  final storage = GetStorage();

  late String _currentLanguageCode;
  Future<String>? _translatedScreenTitleFuture;

  // in-memory + GetStorage cache
  final Map<String, String> _translationCache = {};

  @override
  void initState() {
    super.initState();
    _currentLanguageCode = storage.read('selectedLanguage') ?? 'en';
    _translatedScreenTitleFuture = _getTranslatedName(widget.title);

    storage.listenKey('selectedLanguage', (value) {
      if (value != null && value is String && value != _currentLanguageCode) {
        setState(() {
          _currentLanguageCode = value;
          _translationCache.clear();
          _translatedScreenTitleFuture = _getTranslatedName(widget.title);
          _futureGames = fetchGameList();
        });
      }
    });

    _futureGames = fetchGameList();
  }

  Future<String> _getTranslatedName(String originalName) async {
    if (_currentLanguageCode == 'en') return originalName;

    final cacheKey = '$originalName:$_currentLanguageCode';

    if (_translationCache.containsKey(cacheKey)) {
      return _translationCache[cacheKey]!;
    }

    final stored = storage.read('translation_$cacheKey');
    if (stored != null && stored is String) {
      _translationCache[cacheKey] = stored;
      return stored;
    }

    try {
      final translated = await TranslationHelper.translate(
        originalName,
        _currentLanguageCode,
      );
      if (translated.isNotEmpty) {
        _translationCache[cacheKey] = translated;
        storage.write('translation_$cacheKey', translated);
        return translated;
      }
      return originalName;
    } catch (e) {
      log('Translation error: $e', name: 'GameMenuScreen.Translation');
      return originalName;
    }
  }

  Future<List<GameItem>> fetchGameList() async {
    final token = storage.read('accessToken');
    if (token == null || token.isEmpty) {
      throw Exception('Access token not found');
    }

    log('Fetching game-bid-type...', name: 'GameMenuScreen.API');

    final res = await http.get(
      Uri.parse("${Constant.apiEndpoint}game-bid-type"),
      headers: {
        'deviceId': 'qwert',
        'deviceName': 'sm2233',
        'accessStatus': '1',
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );

    if (res.statusCode == 200) {
      final decoded = json.decode(res.body);
      if (decoded['status'] == true && decoded['info'] != null) {
        final List data = decoded['info'];
        final items = <GameItem>[];

        for (var itemJson in data) {
          final gi = GameItem.fromJson(itemJson);
          items.add(gi);

          // translate label async (non-blocking)
          _getTranslatedName(gi.name).then((t) {
            if (mounted) {
              gi.updateDisplayName(t);
              setState(() {});
            }
          });
        }

        return items;
      } else {
        throw Exception('No game items found');
      }
    } else {
      throw Exception('Failed: ${res.statusCode}');
    }
  }

  Future<void> _showMarketClosedDialog(String gameName) async {
    final translatedTitle = await _getTranslatedName('Market Closed');
    final translatedOk = await _getTranslatedName('OK');
    final translatedContentPrefix = await _getTranslatedName('The market for');
    final translatedContentSuffix = await _getTranslatedName(
      'is currently closed.',
    );

    final String content =
        '$translatedContentPrefix $gameName $translatedContentSuffix';

    // ignore: use_build_context_synchronously
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black.withOpacity(.35),
      builder: (dialogContext) {
        const Color brand = Color(0xFFD24A45);
        final cs = Theme.of(dialogContext).colorScheme;
        final bool dark = Theme.of(dialogContext).brightness == Brightness.dark;
        final Color surface = cs.surface;
        final Color onSurface = cs.onSurface.withOpacity(.92);

        return TweenAnimationBuilder<double>(
          duration: const Duration(milliseconds: 170),
          tween: Tween(begin: .95, end: 1),
          curve: Curves.easeOutCubic,
          builder: (_, scale, __) {
            return Transform.scale(
              scale: scale,
              child: Dialog(
                insetPadding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 24,
                ),
                backgroundColor: surface,
                surfaceTintColor: surface,
                elevation: 2,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: SafeArea(
                    top: false,
                    bottom: false,
                    child: Stack(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // Header with soft brand tint + icon
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 14,
                                ),
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [brand.withOpacity(.10), surface],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: brand.withOpacity(dark ? .20 : .12),
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      width: 46,
                                      height: 46,
                                      decoration: BoxDecoration(
                                        color: dark
                                            ? Colors.white10
                                            : Colors.white,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: brand.withOpacity(.15),
                                        ),
                                      ),
                                      child: const Icon(
                                        Icons.hourglass_disabled_rounded,
                                        color: brand,
                                        size: 26,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            translatedTitle,
                                            style: TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w900,
                                              color: onSurface,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            gameName,
                                            softWrap: true,
                                            maxLines: null,
                                            style: TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w800,
                                              color: onSurface,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              const SizedBox(height: 14),
                              // Body
                              Align(
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  content,
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    height: 1.4,
                                    color: cs.onSurface.withOpacity(.9),
                                  ),
                                ),
                              ),

                              const SizedBox(height: 18),
                              SizedBox(
                                width: double.infinity,
                                height: 46,
                                child: FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: brand,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 22,
                                    ),
                                    textStyle: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: .3,
                                    ),
                                  ),
                                  onPressed: () =>
                                      Navigator.of(dialogContext).pop(),
                                  child: Text(translatedOk),
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Close icon (top-right)
                        Positioned(
                          right: 4,
                          top: 4,
                          child: IconButton(
                            splashRadius: 22,
                            tooltip: 'Close',
                            onPressed: () => Navigator.of(dialogContext).pop(),
                            icon: Icon(
                              Icons.close_rounded,
                              color: cs.onSurface.withOpacity(.6),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _handleTap(GameItem item) async {
    // market close check
    final sessionSelectable = (item.sessionSelection == true);
    if (!widget.openSessionStatus && !sessionSelectable) {
      await _showMarketClosedDialog(item.currentDisplayName);
      return;
    }

    final parentTitle = await _translatedScreenTitleFuture!;

    Widget? destinationScreen;
    final t = item.type;

    try {
      switch (t) {
        case 'singleDigits':
          destinationScreen = SingleDigitBetScreen(
            title: "$parentTitle, ${item.currentDisplayName}",
            gameId: widget.gameId,
            gameName: item.name,
            gameCategoryType: item.type,
            selectionStatus: widget.openSessionStatus,
          );
          break;

        case 'spMotor':
          destinationScreen = SPMotorsBetScreen(
            title: "$parentTitle, ${item.currentDisplayName}",
            gameId: widget.gameId,
            gameName: item.name,
            gameCategoryType: item.type,
            selectionStatus: widget.openSessionStatus,
          );
          break;

        case 'doublePana':
          destinationScreen = DoublePanaBetScreen(
            title: "$parentTitle, ${item.currentDisplayName}",
            gameId: widget.gameId,
            gameName: item.name,
            gameCategoryType: item.type,
            selectionStatus: widget.openSessionStatus,
          );
          break;

        case 'dpMotor':
          destinationScreen = DPMotorsBetScreen(
            title: "$parentTitle, ${item.currentDisplayName}",
            gameId: widget.gameId,
            gameName: item.name,
            gameCategoryType: item.type,
            selectionStatus: widget.openSessionStatus,
          );
          break;

        case 'triplePana':
          destinationScreen = TPMotorsBetScreen(
            title: "$parentTitle, ${item.currentDisplayName}",
            gameId: widget.gameId,
            gameName: item.name,
            gameCategoryType: item.type,
            selectionStatus: widget.openSessionStatus,
          );
          break;

        case 'singleDigitsBulk':
          destinationScreen = SingleDigitsBulkScreen(
            title: "$parentTitle, ${item.currentDisplayName}",
            gameId: widget.gameId,
            gameType: item.type,
            gameName: item.name,
            selectionStatus: widget.openSessionStatus,
          );
          break;

        case 'doublePanaBulk':
        case 'singlePanaBulk':
          destinationScreen = SinglePannaBulkBoardScreen(
            title: "$parentTitle, ${item.currentDisplayName}",
            gameId: widget.gameId,
            gameType: item.type,
            gameName: item.name,
            selectionStatus: widget.openSessionStatus,
          );
          break;

        case 'panelGroup':
          destinationScreen = PanelGroupScreen(
            title: "$parentTitle, ${item.currentDisplayName}",
            gameId: widget.gameId,
            gameName: item.name,
            gameCategoryType: item.type,
          );
          break;

        case 'jodi':
        case 'groupDigit':
        case 'twoDigitPanna':
          destinationScreen = JodiBidScreen(
            title: "$parentTitle, ${item.currentDisplayName}",
            gameId: widget.gameId,
            gameType: item.type,
            gameName: item.name,
          );
          break;

        case 'jodiBulk':
          destinationScreen = JodiBulkScreen(
            screenTitle: "$parentTitle, ${item.currentDisplayName}",
            gameId: widget.gameId,
            gameType: item.type,
            gameName: item.name,
          );
          break;

        case 'singlePana':
          destinationScreen = SinglePanaScreen(
            title: "$parentTitle ${item.currentDisplayName}",
            gameId: widget.gameId,
            gameType: item.type,
            selectionStatus: widget.openSessionStatus,
          );
          break;

        case 'twoDigitsPanel':
          destinationScreen = TwoDigitPanelScreen(
            title: "$parentTitle, ${item.currentDisplayName}",
            gameId: widget.gameId,
            gameType: item.type,
          );
          break;

        case 'groupJodi':
          destinationScreen = GroupJodiScreen(
            title: "$parentTitle, ${item.currentDisplayName}",
            gameId: widget.gameId,
            gameType: item.type,
          );
          break;

        case 'digitBasedJodi':
          destinationScreen = DigitBasedBoardScreen(
            title: "$parentTitle, ${item.currentDisplayName}",
            gameId: widget.gameId.toString(),
            gameType: item.type,
            gameName: item.name,
          );
          break;

        case 'oddEven':
          destinationScreen = OddEvenBoardScreen(
            title: "$parentTitle, ${item.currentDisplayName}",
            gameId: widget.gameId,
            gameType: item.type,
            selectionStatus: widget.openSessionStatus,
          );
          break;

        case 'choicePannaSPDP':
          destinationScreen = ChoiceSpDpTpBoardScreen(
            screenTitle: "$parentTitle, ${item.currentDisplayName}",
            gameId: widget.gameId,
            gameType: item.type,
            gameName: item.name,
            selectionStatus: widget.openSessionStatus,
          );
          break;

        case 'SPDPTP':
          destinationScreen = SpDpTpBoardScreen(
            screenTitle: "$parentTitle, ${item.currentDisplayName}",
            gameId: widget.gameId,
            gameType: item.type,
            openSessionStatus: widget.openSessionStatus,
          );
          break;

        case 'redBracket':
          destinationScreen = RedBracketBoardScreen(
            screenTitle: "$parentTitle, ${item.currentDisplayName}",
            gameId: widget.gameId,
            gameType: item.type,
          );
          break;

        case 'halfSangamA':
          destinationScreen = HalfSangamABoardScreen(
            screenTitle: "$parentTitle, ${item.currentDisplayName}",
            gameId: widget.gameId,
            gameType: item.type,
            gameName: item.name,
          );
          break;

        case 'halfSangamB':
          destinationScreen = HalfSangamBBoardScreen(
            screenTitle: "$parentTitle, ${item.currentDisplayName}",
            gameId: widget.gameId,
            gameType: item.type,
            gameName: item.name,
          );
          break;

        case 'fullSangam':
          destinationScreen = FullSangamBoardScreen(
            screenTitle: "$parentTitle, ${item.currentDisplayName}",
            gameId: widget.gameId,
            gameType: item.type,
            gameName: item.name,
          );
          break;

        default:
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                "No screen available for ${item.currentDisplayName}",
              ),
            ),
          );
          log(
            'Unhandled game type: ${item.type}',
            name: 'GameMenuScreen.Navigation',
          );
          break;
      }

      if (destinationScreen != null) {
        // ignore: use_build_context_synchronously
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => destinationScreen!),
        );
      }
    } catch (e, st) {
      log('Navigation error: $e\n$st', name: 'GameMenuScreen.Navigation');
      // ignore: use_build_context_synchronously
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Failed to navigate: $e")));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.grey.shade200,
        elevation: 0,
        title: FutureBuilder<String>(
          future: _translatedScreenTitleFuture,
          builder: (_, snap) => Text(
            snap.data ?? widget.title,
            style: const TextStyle(color: Colors.black),
          ),
        ),
        leading: Padding(
          padding: const EdgeInsets.only(left: 12),
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: () => Navigator.pop(context),
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: Colors.red,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(.08),
                    blurRadius: 6,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: const Icon(
                Icons.arrow_back_ios_new,
                color: Colors.white,
                size: 18,
              ),
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          color: Colors.red,
          onRefresh: () async {
            _translationCache.clear();
            setState(() {
              _translatedScreenTitleFuture = _getTranslatedName(widget.title);
              _futureGames = fetchGameList();
            });
          },
          child: FutureBuilder<List<GameItem>>(
            future: _futureGames,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(
                  child: CircularProgressIndicator(color: Colors.red),
                );
              }
              if (snapshot.hasError) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Text(
                      "Error loading games: ${snapshot.error}",
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.red, fontSize: 16),
                    ),
                  ),
                );
              }
              final games = snapshot.data ?? [];
              if (games.isEmpty) {
                return const Center(child: Text("No games found"));
              }

              return Container(
                color: Colors.grey.shade200,
                padding: const EdgeInsets.all(12),
                child: GridView.builder(
                  itemCount: games.length,
                  physics: const AlwaysScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 1,
                  ),
                  itemBuilder: (_, i) {
                    final item = games[i];
                    return _GameTile(item: item, onTap: () => _handleTap(item));
                  },
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/* ----------------- Tile UI (screenshot-style) ----------------- */

class _GameTile extends StatelessWidget {
  final GameItem item;
  final VoidCallback onTap;
  const _GameTile({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final _Palette p = _paletteForType(item.type);

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFDBDEE5), width: 1),
          boxShadow: const [
            BoxShadow(
              color: Color(0x11000000),
              blurRadius: 8,
              offset: Offset(0, 3),
            ),
          ],
        ),
        padding: const EdgeInsets.fromLTRB(12, 18, 12, 14),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.start,
          children: [
            // gradient circular icon container
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [p.light, p.base],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x1A000000),
                    blurRadius: 12,
                    offset: Offset(0, 6),
                  ),
                ],
              ),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Image.network(
                    item.image,
                    fit: BoxFit.contain,
                    color: Colors.white,
                    errorBuilder: (_, __, ___) => const Icon(
                      Icons.crop_square_rounded,
                      size: 36,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),

            const SizedBox(height: 16),

            // short underline bar
            LayoutBuilder(
              builder: (context, c) {
                final w = c.maxWidth * 0.55;
                return Container(
                  width: w,
                  height: 4,
                  decoration: BoxDecoration(
                    color: p.accent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                );
              },
            ),

            const SizedBox(height: 12),

            // label
            Text(
              item.currentDisplayName,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                color: Colors.black87,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/* ----------------- Palette helpers ----------------- */

class _Palette {
  final Color base;
  final Color light;
  final Color accent;
  const _Palette(this.base, this.light, this.accent);
}

_Palette _paletteForType(String t) {
  Color base;
  switch (t) {
    case 'singleDigits':
      base = const Color(0xFFE74C3C);
      break;
    case 'singleDigitsBulk':
      base = const Color(0xFF2D7CF6);
      break;
    case 'jodi':
      base = const Color(0xFF10B3A3);
      break;
    case 'jodiBulk':
      base = const Color(0xFF7E22CE);
      break;
    case 'singlePana':
      base = const Color(0xFF2DBE42);
      break;
    case 'singlePanaBulk':
      base = const Color(0xFF14A3B8);
      break;
    case 'doublePana':
      base = const Color(0xFF7C3AED);
      break;
    case 'doublePanaBulk':
      base = const Color(0xFF2563EB);
      break;
    case 'spMotor':
      base = const Color(0xFFF59E0B);
      break;
    case 'dpMotor':
      base = const Color(0xFF65A30D);
      break;
    case 'groupJodi':
      base = const Color(0xFFF59F00);
      break;
    case 'SPDPTP':
      base = const Color(0xFF0EA5E9);
      break;
    case 'oddEven':
      base = const Color(0xFF3B82F6);
      break;
    case 'redBracket':
      base = const Color(0xFFEF4444);
      break;
    case 'digitBasedJodi':
      base = const Color(0xFFEF4444);
      break;
    case 'choicePannaSPDP':
      base = const Color(0xFF2563EB);
      break;
    case 'panelGroup':
      base = const Color(0xFF22C55E);
      break;
    case 'twoDigitPanel':
      base = const Color(0xFF8B5CF6);
      break;
    case 'triplePana':
      base = const Color(0xFFF59E0B);
      break;
    case 'halfSangamA':
    case 'halfSangamB':
      base = const Color(0xFF84CC16);
      break;
    case 'fullSangam':
      base = const Color(0xFF06B6D4);
      break;
    default:
      base = const Color(0xFF64748B); // slate fallback
  }
  final light = _lighten(base, .28);
  return _Palette(base, light, base);
}

Color _lighten(Color c, double amt) {
  final hsl = HSLColor.fromColor(c);
  final h = hsl.withLightness((hsl.lightness + amt).clamp(0.0, 1.0));
  return h.toColor();
}
