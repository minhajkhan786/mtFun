import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get_storage/get_storage.dart';
import 'package:http/http.dart' as http;

import '../HomeScreen/HomeScreen.dart';
import '../ulits/Constents.dart';

class PassbookPage extends StatefulWidget {
  const PassbookPage({Key? key}) : super(key: key);
  @override
  State<PassbookPage> createState() => _PassbookPageState();
}

class _PassbookPageState extends State<PassbookPage> {
  // THEME
  static const Color _surface = Color(0xFFF9F9FB);
  static const Color _brandRed = Color(0xFFE74C3C);

  int pageIndex = 1;
  final int recordLimit = 20;
  List<PassbookEntry> entries = [];
  bool isLandscape = false;
  bool loading = false;
  int _totalPages = 1;

  final storage = GetStorage();
  String deviceId = '';
  String deviceName = '';
  String registerId = '';
  late String token = '';
  final url = '${Constant.apiEndpoint}passbook-history';

  // ---------- dynamic column widths ----------
  // order: Date, Time, Description, Prev, Txn, Cur
  late List<double> _colW = List.filled(6, 120.0);
  final EdgeInsets _cellPadH = const EdgeInsets.symmetric(horizontal: 12);
  final EdgeInsets _cellPadV = const EdgeInsets.symmetric(vertical: 10);

  final TextStyle _headerStyle = const TextStyle(
    fontWeight: FontWeight.w800,
    color: Colors.white,
  );
  final TextStyle _cellStyle = const TextStyle(
    color: Colors.black87,
    fontWeight: FontWeight.w600,
  );
  final TextStyle _cellBoldStyle = const TextStyle(
    color: Colors.black87,
    fontWeight: FontWeight.w800,
  );

  @override
  void initState() {
    super.initState();
    fetchEntries();
  }

  Future<void> fetchEntries() async {
    setState(() => loading = true);

    token = storage.read("accessToken") ?? '';
    registerId = storage.read("registerId") ?? '';
    deviceId = storage.read('deviceId') ?? '';
    deviceName = storage.read('deviceName') ?? '';

    final requestBody = jsonEncode({
      'registerId': registerId,
      'pageIndex': pageIndex,
      'recordLimit': recordLimit,
    });

    try {
      final res = await http.post(
        Uri.parse(url),
        headers: {
          'deviceId': deviceId,
          'deviceName': deviceName,
          'accessStatus': '1',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: requestBody,
      );

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final info = data['info'] as Map<String, dynamic>?;

        if (info != null) {
          final list = (info['list'] as List<dynamic>? ?? [])
              .map((e) => PassbookEntry.fromJson(e))
              .toList();
          final totalPages = info['totalPages'] as int? ?? 1;

          setState(() {
            entries = list;
            _totalPages = totalPages;
          });

          // 👉 recompute widths after data arrives
          _computeColumnWidths();
        } else {
          setState(() {
            entries = [];
            _totalPages = 1;
          });
          _computeColumnWidths();
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Server error: ${res.statusCode}')),
        );
        _computeColumnWidths();
      }
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Network error: $e')));
      _computeColumnWidths();
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  // Measure text width helper
  double _measure(String text, TextStyle style) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout(minWidth: 0, maxWidth: double.infinity);
    return tp.size.width;
  }

  // Compute per-column width based on header + all rows
  void _computeColumnWidths() {
    // headers
    final headers = const [
      "Date",
      "Time",
      "Description",
      "Prev Amt",
      "Txn Amt",
      "Cur Amt",
    ];

    // start with header widths
    final w = List<double>.generate(
      headers.length,
      (i) =>
          _measure(headers[i], _headerStyle) +
          _cellPadH.horizontal, // add left+right padding
    );

    // data widths
    for (final e in entries) {
      final cells = <String>[
        e.date,
        e.time,
        e.description,
        "₹ ${e.previousAmount}",
        "${e.isCredit ? '+' : '-'}₹${e.transactionAmount}",
        "₹ ${e.currentAmount}",
      ];

      for (int i = 0; i < cells.length; i++) {
        // choose appropriate style for measuring
        final style = (i == 4 || i == 5) ? _cellBoldStyle : _cellStyle;
        final mw = _measure(cells[i], style) + _cellPadH.horizontal;
        if (mw > w[i]) w[i] = mw;
      }
    }

    // sensible minimums (esp. if list empty)
    const mins = [110.0, 110.0, 220.0, 120.0, 120.0, 120.0];
    for (int i = 0; i < w.length; i++) {
      w[i] = w[i] < mins[i] ? mins[i] : w[i];
    }

    // apply
    setState(() => _colW = w);
  }

  void _toggleOrientation() {
    isLandscape = !isLandscape;
    SystemChrome.setPreferredOrientations(
      isLandscape
          ? [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]
          : [DeviceOrientation.portraitUp, DeviceOrientation.portraitDown],
    );
    // orientation change won't change text sizes, but keep it consistent:
    setState(() {});
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
    super.dispose();
  }

  void _goHome(BuildContext context) {
    // ❌ Do NOT pop then push using same context.
    // ✅ Use pushAndRemoveUntil to replace the stack safely.
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const HomeScreen()),
      (route) => false,
    );
  }

  // ---------- UI ----------
  @override
  Widget build(BuildContext context) {
    final tableWidth = _colW.fold<double>(0, (s, v) => s + v);

    return Scaffold(
      backgroundColor: _surface,
      appBar: AppBar(
        backgroundColor: _surface,
        elevation: 0,
        leadingWidth: 52,
        leading: Padding(
          padding: const EdgeInsets.only(left: 12),
          child: InkWell(
            onTap: () => _goHome(context),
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
          "Passbook",
          style: TextStyle(
            color: Colors.black87,
            fontWeight: FontWeight.w800,
            fontSize: 18,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(
              Icons.screen_rotation_alt_rounded,
              color: Colors.black87,
            ),
            onPressed: _toggleOrientation,
            tooltip: 'Rotate',
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          color: _brandRed,
          onRefresh: fetchEntries,
          child: Column(
            children: [
              Expanded(
                child: loading
                    ? const Center(
                        child: SizedBox(
                          width: 28,
                          height: 28,
                          child: CircularProgressIndicator(
                            strokeWidth: 3,
                            color: _brandRed,
                          ),
                        ),
                      )
                    : SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(minWidth: tableWidth),
                          child: SingleChildScrollView(
                            child: Column(
                              children: [
                                const SizedBox(height: 6),
                                _buildHeader(),
                                if (entries.isEmpty)
                                  Container(
                                    width: tableWidth,
                                    height: 120,
                                    alignment: Alignment.center,
                                    color: Colors.white,
                                    child: const Text(
                                      "No entries found.",
                                      style: TextStyle(
                                        color: Colors.black87,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  )
                                else
                                  for (int i = 0; i < entries.length; i++)
                                    _buildRow(entries[i], i.isEven),
                                const SizedBox(height: 6),
                              ],
                            ),
                          ),
                        ),
                      ),
              ),
              _buildPagination(),
            ],
          ),
        ),
      ),
    );
  }

  // Header uses measured widths
  Widget _buildHeader() {
    return Container(
      decoration: BoxDecoration(
        color: _brandRed,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          _HeaderCell("Date", width: _colW[0]),
          _HeaderCell("Time", width: _colW[1]),
          _HeaderCell("Description", width: _colW[2]),
          _HeaderCell("Prev Amt", width: _colW[3]),
          _HeaderCell("Txn Amt", width: _colW[4]),
          _HeaderCell("Cur Amt", width: _colW[5]),
        ],
      ),
    );
  }

  // Rows use measured widths; no ellipsis, no hiding
  Widget _buildRow(PassbookEntry e, bool isEven) {
    final bg = isEven ? Colors.white : const Color(0xFFFCFCFD);

    final txnColor = e.isCredit ? const Color(0xFF2E7D32) : _brandRed;
    final txnSign = e.isCredit ? '+' : '-';

    return Container(
      decoration: BoxDecoration(
        color: bg,
        border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
      ),
      child: Row(
        children: [
          _DataCell(e.date, width: _colW[0]),
          _DataCell(e.time, width: _colW[1]),
          _DataCell(e.description, width: _colW[2]),
          _DataCell("₹ ${e.previousAmount}", width: _colW[3]),
          _DataCell(
            "$txnSign₹${e.transactionAmount}",
            width: _colW[4],
            color: txnColor,
            isBold: true,
          ),
          _DataCell("₹ ${e.currentAmount}", width: _colW[5], isBold: true),
        ],
      ),
    );
  }

  // Pagination
  Widget _buildPagination() {
    final enablePrev = pageIndex > 1;
    final enableNext = pageIndex < _totalPages;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Row(
        children: [
          _pageBtn(
            icon: Icons.chevron_left,
            label: "Previous",
            enabled: enablePrev,
            onTap: () {
              setState(() => pageIndex--);
              fetchEntries();
            },
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFECECEC)),
                ),
                child: Text(
                  "Page $pageIndex of $_totalPages",
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: Colors.black87,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          _pageBtn(
            icon: Icons.chevron_right,
            label: "Next",
            enabled: enableNext,
            onTap: () {
              setState(() => pageIndex++);
              fetchEntries();
            },
          ),
        ],
      ),
    );
  }

  Widget _pageBtn({
    required IconData icon,
    required String label,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          height: 44,
          decoration: BoxDecoration(
            color: enabled ? _brandRed : Colors.grey.shade400,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: Colors.white),
                const SizedBox(width: 6),
                Text(
                  label.toUpperCase(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/* ---------------- Data + Cells ---------------- */

class PassbookEntry {
  final String date;
  final String time;
  final String description;
  final String previousAmount;
  final String transactionAmount;
  final String currentAmount;
  final String type; // "credit" or "debit"

  PassbookEntry.fromJson(Map<String, dynamic> json)
    : date = json['date'] ?? '',
      time = json['time'] ?? '',
      description = json['description'] ?? '',
      previousAmount = json['previousAmount']?.toString() ?? '',
      transactionAmount = json['transactionAmount']?.toString() ?? '',
      currentAmount = json['currentAmount']?.toString() ?? '',
      type = json['type'] ?? '';

  bool get isCredit => type.toLowerCase() == 'credit';
}

class _HeaderCell extends StatelessWidget {
  final String text;
  final double width;
  const _HeaderCell(this.text, {required this.width});
  @override
  Widget build(BuildContext context) => Container(
    width: width,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: const BoxDecoration(
      border: Border(right: BorderSide(color: Colors.white, width: 1)),
    ),
    child: Text(
      text,
      // no ellipsis
      softWrap: false,
      style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.white),
    ),
  );
}

class _DataCell extends StatelessWidget {
  final String text;
  final double width;
  final Color? color;
  final bool isBold;
  const _DataCell(
    this.text, {
    required this.width,
    this.color,
    this.isBold = false,
  });

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(right: BorderSide(color: Color(0xFFECECEC))),
    ),
    // IMPORTANT: no ellipsis, no maxLines limit
    child: Text(
      text,
      softWrap: false,
      overflow: TextOverflow.visible,
      style: TextStyle(
        color: color ?? Colors.black87,
        fontWeight: isBold ? FontWeight.w800 : FontWeight.w600,
      ),
    ),
  );
}
