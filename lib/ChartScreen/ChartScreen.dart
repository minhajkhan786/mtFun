import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get_storage/get_storage.dart';
import 'package:http/http.dart' as http;

import '../ulits/Constents.dart';
import 'ChartTableScreen.dart';

class Game {
  final int gameId;
  final String gameName;
  final String gameType;

  Game({required this.gameId, required this.gameName, required this.gameType});

  factory Game.fromJson(Map<String, dynamic> json) {
    return Game(
      gameId: (json['gameId'] as num).toInt(),
      gameName: (json['gameName'] ?? '').toString(),
      gameType: (json['gameType'] ?? '').toString(),
    );
  }
}

class ChartScreen extends StatefulWidget {
  const ChartScreen({super.key});

  @override
  State<ChartScreen> createState() => _ChartScreenState();
}

class _ChartScreenState extends State<ChartScreen> {
  // THEME
  static const Color _brandRed = Color(0xFFE74C3C);
  static const Color _surface = Color(0xFFF7F7FA);
  static const Color _card = Colors.white;
  static const Color _textDark = Color(0xFF111827);
  static const Color _softGrey = Color(0xFF6B7280);

  final TextEditingController _searchController = TextEditingController();

  List<Game> _allGames = [];
  List<Game> _visibleGames = [];
  Set<String> _types = {}; // unique gameType(s)
  String _selectedType = 'All';

  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchGames();
    _searchController.addListener(_applyFilters);
  }

  @override
  void dispose() {
    _searchController.removeListener(_applyFilters);
    _searchController.dispose();
    super.dispose();
  }

  Map<String, String> _headers() {
    final box = GetStorage();
    return {
      'deviceId': (box.read('deviceId') ?? 'flutter_device').toString(),
      'deviceName': (box.read('deviceName') ?? 'Flutter_App').toString(),
      'accessStatus': '1',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer ${(box.read('accessToken') ?? '').toString()}',
    };
  }

  Future<void> _fetchGames() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final url = Uri.parse('${Constant.apiEndpoint}chart-game-list');
      final res = await http.get(url, headers: _headers());

      if (res.statusCode == 200) {
        final body = json.decode(res.body);
        final list = (body['info'] as List?) ?? [];

        final games = list
            .map((e) => Game.fromJson(Map<String, dynamic>.from(e)))
            .toList();

        final types = <String>{'All'};
        types.addAll(games.map((g) => g.gameType).where((t) => t.isNotEmpty));

        setState(() {
          _allGames = games;
          _types = types;
          _selectedType = 'All';
        });
        _applyFilters();
      } else {
        setState(() => _error = 'Failed ${res.statusCode}');
      }
    } catch (e) {
      setState(() => _error = 'Network error: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _applyFilters() {
    final q = _searchController.text.trim().toLowerCase();
    List<Game> data = _allGames;

    if (_selectedType != 'All') {
      data = data.where((g) => g.gameType == _selectedType).toList();
    }
    if (q.isNotEmpty) {
      data = data.where((g) => g.gameName.toLowerCase().contains(q)).toList();
    }

    setState(() => _visibleGames = data);
  }

  /* ---------------- UI ---------------- */

  PreferredSizeWidget _appBar() {
    return AppBar(
      backgroundColor: _surface,
      elevation: 0,
      leadingWidth: 52,
      leading: Padding(
        padding: const EdgeInsets.only(left: 12),
        child: InkWell(
          onTap: () => Navigator.pop(context),
          borderRadius: BorderRadius.circular(24),
          child: Container(
            width: 36,
            height: 36,
            decoration: const BoxDecoration(
              color: _brandRed,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.arrow_back_ios_new_rounded,
              size: 18,
              color: Colors.white,
            ),
          ),
        ),
      ),
      title: const Text(
        "Charts",
        style: TextStyle(
          color: _textDark,
          fontWeight: FontWeight.w800,
          fontSize: 18,
        ),
      ),
      centerTitle: false,
    );
  }

  Widget _searchField() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Container(
        decoration: BoxDecoration(
          color: _card,
          borderRadius: BorderRadius.circular(14),
          boxShadow: const [
            BoxShadow(
              color: Color(0x14000000),
              blurRadius: 10,
              offset: Offset(0, 6),
            ),
          ],
          border: Border.all(color: const Color(0xFFECEFF3)),
        ),
        child: TextField(
          controller: _searchController,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: 'Search chart',
            prefixIcon: const Icon(Icons.search, color: _softGrey),
            suffixIcon: (_searchController.text.isEmpty)
                ? null
                : IconButton(
                    icon: const Icon(Icons.close_rounded, color: _softGrey),
                    onPressed: () {
                      _searchController.clear();
                      _applyFilters();
                    },
                  ),
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 14,
            ),
          ),
        ),
      ),
    );
  }

  Widget _typeChips() {
    if (_types.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: _types.map((t) {
          final selected = _selectedType == t;
          return ChoiceChip(
            label: Text(
              t,
              style: TextStyle(
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? Colors.white : _textDark,
              ),
            ),
            selected: selected,
            onSelected: (sel) {
              if (!sel) return;
              setState(() => _selectedType = t);
              _applyFilters();
            },
            backgroundColor: Colors.white,
            selectedColor: _brandRed,
            side: BorderSide(
              color: selected ? _brandRed : const Color(0xFFE5E7EB),
              width: 1.2,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _grid() {
    if (_loading) {
      return const Center(
        child: SizedBox(
          width: 28,
          height: 28,
          child: CircularProgressIndicator(strokeWidth: 3, color: _brandRed),
        ),
      );
    }
    if (_error != null) {
      return Center(
        child: Text(
          _error!,
          style: const TextStyle(color: _softGrey, fontWeight: FontWeight.w600),
        ),
      );
    }
    if (_visibleGames.isEmpty) {
      return const Center(
        child: Text(
          "No charts found.",
          style: TextStyle(color: _softGrey, fontWeight: FontWeight.w600),
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      itemCount: _visibleGames.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 2.4,
      ),
      itemBuilder: (_, i) {
        final g = _visibleGames[i];
        return _GameTile(
          title: g.gameName,
          type: g.gameType,
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    ChartTableScreen(gameId: g.gameId, gameType: g.gameType),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      appBar: _appBar(),
      body: SafeArea(
        child: RefreshIndicator(
          color: _brandRed,
          onRefresh: _fetchGames,
          child: Column(
            children: [
              _searchField(),
              _typeChips(),
              const SizedBox(height: 8),
              Expanded(child: _grid()),
            ],
          ),
        ),
      ),
    );
  }
}

/* ------------ Small UI piece ------------ */

class _GameTile extends StatelessWidget {
  static const Color _brandRed = Color(0xFFE74C3C);

  final String title;
  final String type;
  final VoidCallback onTap;

  const _GameTile({
    required this.title,
    required this.type,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Ink(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: const [
              BoxShadow(
                color: Color(0x14000000),
                blurRadius: 10,
                offset: Offset(0, 6),
              ),
            ],
            border: Border.all(color: Color(0xFFECEFF3)),
          ),
          child: Stack(
            children: [
              // red corner accent
              Positioned(
                right: -16,
                top: -16,
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: const BoxDecoration(
                    color: _brandRed,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text(
                    title,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16.5,
                      color: Colors.black,
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 10,
                bottom: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _brandRed.withOpacity(.10),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    type.isEmpty ? '—' : type,
                    style: const TextStyle(
                      color: _brandRed,
                      fontWeight: FontWeight.w700,
                      fontSize: 11.5,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
