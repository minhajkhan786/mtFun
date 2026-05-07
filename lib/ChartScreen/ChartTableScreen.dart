import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get_storage/get_storage.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;

import '../ulits/Constents.dart';

class ChartTableScreen extends StatefulWidget {
  final int gameId;
  final String gameType;

  const ChartTableScreen({
    super.key,
    required this.gameId,
    required this.gameType,
  });

  @override
  State<ChartTableScreen> createState() => _ChartTableScreenState();
}

class _ChartTableScreenState extends State<ChartTableScreen> {
  // THEME
  static const Color _brandRed = Color(0xFFE74C3C);
  static const Color _surface = Color(0xFFF7F7FA);
  static const Color _card = Colors.white;
  static const Color _softGrey = Color(0xFF6B7280);
  static const Color _textDark = Color(0xFF111827);

  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  String? _error;
  bool _newestFirst = true;

  @override
  void initState() {
    super.initState();
    _fetchChartData();
  }

  Map<String, String> _headers() {
    final box = GetStorage();
    return {
      'deviceId': (box.read('deviceId') ?? 'flutter_device').toString(),
      'deviceName': (box.read('deviceName') ?? 'Flutter_App').toString(),
      'accessStatus': '1',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer ${(box.read("accessToken") ?? '').toString()}',
    };
  }

  Future<void> _fetchChartData() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final uri = Uri.parse('${Constant.apiEndpoint}table-chart');
      final body = jsonEncode({
        'gameId': widget.gameId,
        'gameType': widget.gameType,
      });

      final res = await http.post(uri, headers: _headers(), body: body);

      if (res.statusCode == 200) {
        final json = jsonDecode(res.body);
        if (json['status'] == true) {
          final List info = (json['info'] as List?) ?? [];
          final list = info
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList()
              .cast<Map<String, dynamic>>();

          setState(() {
            _rows = list;
          });
        } else {
          setState(() => _error = (json['msg'] ?? 'No data').toString());
        }
      } else {
        setState(() => _error = 'HTTP ${res.statusCode}');
      }
    } catch (e) {
      setState(() => _error = 'Network error: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> get _visibleRows {
    final data = List<Map<String, dynamic>>.from(_rows);
    if (_newestFirst) {
      data.sort(
        (a, b) => (b['date'] ?? '').toString().compareTo(
          (a['date'] ?? '').toString(),
        ),
      );
    } else {
      data.sort(
        (a, b) => (a['date'] ?? '').toString().compareTo(
          (b['date'] ?? '').toString(),
        ),
      );
    }
    return data;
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
      title: Text(
        'Charts',
        style: GoogleFonts.poppins(
          color: _textDark,
          fontWeight: FontWeight.w800,
          fontSize: 18,
        ),
      ),
      centerTitle: false,
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Row(
            children: [
              const Text('Newest', style: TextStyle(color: _softGrey)),
              Switch(
                value: _newestFirst,
                onChanged: (v) => setState(() => _newestFirst = v),
                activeColor: Colors.white,
                activeTrackColor: _brandRed,
                inactiveThumbColor: Colors.white,
                inactiveTrackColor: const Color(0xFFD1D5DB),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _headerBar() {
    return Container(
      height: 48,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: LinearGradient(
          colors: [_brandRed.withOpacity(.95), _brandRed.withOpacity(.80)],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x22000000),
            blurRadius: 10,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: const Row(
        children: [
          Expanded(child: Center(child: _HeaderText('Date'))),
          Expanded(child: Center(child: _HeaderText('Open'))),
          Expanded(child: Center(child: _HeaderText('Jodi'))),
          Expanded(child: Center(child: _HeaderText('Close'))),
        ],
      ),
    );
  }

  Widget _rowCard(Map<String, dynamic> row, bool even) {
    final date = (row['date'] ?? '').toString();
    final open = (row['open'] ?? '').toString();
    final jodi = (row['digit'] ?? '').toString();
    final close = (row['close'] ?? '').toString();

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 8,
            offset: Offset(0, 4),
          ),
        ],
        border: Border.all(color: const Color(0xFFECEFF3)),
      ),
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      child: Row(
        children: [
          Expanded(child: Center(child: _CellText(date))),
          Expanded(child: Center(child: _MonoText(open))),
          Expanded(
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: _brandRed.withOpacity(.10),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  jodi.isEmpty ? '—' : jodi,
                  style: GoogleFonts.poppins(
                    color: _brandRed,
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ),
          ),
          Expanded(child: Center(child: _MonoText(close))),
        ],
      ),
    );
  }

  Widget _body() {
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
          style: GoogleFonts.poppins(
            color: _softGrey,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }
    if (_rows.isEmpty) {
      return Center(
        child: Text(
          'No chart data found.',
          style: GoogleFonts.poppins(
            color: _softGrey,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }

    final data = _visibleRows;

    return Column(
      children: [
        _headerBar(),
        const SizedBox(height: 12),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.only(bottom: 16),
            itemCount: data.length,
            itemBuilder: (_, i) => _rowCard(data[i], i.isEven),
          ),
        ),
      ],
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
          onRefresh: _fetchChartData,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: _body(),
          ),
        ),
      ),
    );
  }
}

/* ------ Small text widgets ------ */

class _HeaderText extends StatelessWidget {
  final String text;
  const _HeaderText(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: GoogleFonts.poppins(
        color: Colors.white,
        fontWeight: FontWeight.w800,
        fontSize: 14.5,
        letterSpacing: .3,
      ),
    );
  }
}

class _CellText extends StatelessWidget {
  final String text;
  const _CellText(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      overflow: TextOverflow.ellipsis,
      style: GoogleFonts.poppins(
        fontWeight: FontWeight.w700,
        fontSize: 13.5,
        color: Colors.black,
      ),
    );
  }
}

class _MonoText extends StatelessWidget {
  final String text;
  const _MonoText(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: GoogleFonts.robotoMono(
        fontWeight: FontWeight.w700,
        fontSize: 13.5,
        color: Colors.black,
        letterSpacing: 0.5,
      ),
    );
  }
}
