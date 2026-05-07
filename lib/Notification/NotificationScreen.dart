import 'dart:convert';
import 'dart:developer';

import 'package:flutter/material.dart';
import 'package:get_storage/get_storage.dart';
import 'package:http/http.dart' as http;

import '../../ulits/Constents.dart';

class NoticeHistoryScreen extends StatefulWidget {
  const NoticeHistoryScreen({Key? key}) : super(key: key);

  @override
  State<NoticeHistoryScreen> createState() => _NoticeHistoryScreenState();
}

class _NoticeHistoryScreenState extends State<NoticeHistoryScreen> {
  // THEME
  static const Color _surface = Color(0xFFF9F9FB);
  static const Color _brandRed = Color(0xFFE74C3C);
  static const Color _ink = Colors.black87;

  List<NoticeEntry> entries = [];
  bool loading = false;

  @override
  void initState() {
    super.initState();
    _fetchNoticeHistory();
  }

  Future<void> _fetchNoticeHistory() async {
    setState(() => loading = true);

    final String mobileNo = (GetStorage().read("mobileNo") ?? '').toString();
    final String token = (GetStorage().read("accessToken") ?? '').toString();

    final Uri uri = Uri.parse(
      '${Constant.apiEndpoint}notice-history',
    ).replace(queryParameters: {'mobileNo': mobileNo});

    log("Fetching Notice History…");
    log("URL: $uri");

    try {
      final res = await http.get(
        uri,
        headers: {
          'deviceId': 'qwert',
          'deviceName': 'sm2233',
          'accessStatus': '1',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      log("Status: ${res.statusCode}");
      log("Body: ${res.body}");

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data['status'] == true && data['info'] is List) {
          final List<dynamic> list = data['info'];
          setState(() {
            entries = list.map((e) => NoticeEntry.fromJson(e)).toList();
          });
        } else {
          setState(() => entries = []);
        }
      } else {
        setState(() => entries = []);
      }
    } catch (e) {
      setState(() => entries = []);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      appBar: AppBar(
        backgroundColor: _surface,
        elevation: 0,
        centerTitle: true,
        leadingWidth: 58,
        leading: Padding(
          padding: const EdgeInsets.only(left: 12),
          child: InkWell(
            onTap: () => Navigator.pop(context),
            borderRadius: BorderRadius.circular(24),
            child: Container(
              width: 40,
              height: 40,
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
          "Notifications",
          style: TextStyle(
            color: Colors.black87,
            fontWeight: FontWeight.w800,
            fontSize: 18,
          ),
        ),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          color: _brandRed,
          onRefresh: _fetchNoticeHistory,
          child: loading
              ? const Center(
                  child: SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(
                      color: _brandRed,
                      strokeWidth: 3,
                    ),
                  ),
                )
              : entries.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: const [
                      Icon(
                        Icons.notifications_none_rounded,
                        size: 48,
                        color: Colors.black26,
                      ),
                      SizedBox(height: 10),
                      Text(
                        "No notifications found.",
                        style: TextStyle(color: Colors.black54, fontSize: 15),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 18),
                  itemCount: entries.length,
                  itemBuilder: (_, i) => _noticeCard(entries[i]),
                ),
        ),
      ),
    );
  }

  // ---- Formatting helpers ----

  // *bold* => bold
  List<TextSpan> _parseAndFormatText(String text) {
    final spans = <TextSpan>[];
    final exp = RegExp(r'\*(.*?)\*');
    int last = 0;

    for (final m in exp.allMatches(text)) {
      if (m.start > last) {
        spans.add(TextSpan(text: text.substring(last, m.start)));
      }
      spans.add(
        TextSpan(
          text: m.group(1),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      );
      last = m.end;
    }
    if (last < text.length) {
      spans.add(TextSpan(text: text.substring(last)));
    }
    return spans;
  }

  // ---- Card UI ----
  Widget _noticeCard(NoticeEntry e) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFECECEC)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Stack(
        children: [
          // left gradient strip
          Positioned.fill(
            left: 0,
            right: null,
            child: Container(
              width: 6,
              decoration: const BoxDecoration(
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(14),
                  bottomLeft: Radius.circular(14),
                ),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFE74C3C), Color(0xFFFF8A65)],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16 + 6, 14, 14, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // icon bubble
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFDECEA),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const Icon(
                    Icons.campaign_outlined,
                    size: 20,
                    color: _brandRed,
                  ),
                ),
                const SizedBox(width: 12),
                // content
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Title
                      Text(
                        e.title.toUpperCase(),
                        maxLines: 2,
                        overflow: TextOverflow.visible,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15.5,
                          color: _ink,
                        ),
                      ),
                      const SizedBox(height: 6),
                      // Description with *bold*
                      RichText(
                        text: TextSpan(
                          style: const TextStyle(
                            fontSize: 14,
                            height: 1.35,
                            color: Colors.black87,
                          ),
                          children: _parseAndFormatText(e.description),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// Model
class NoticeEntry {
  final String title;
  final String description;

  NoticeEntry({required this.title, required this.description});

  factory NoticeEntry.fromJson(Map<String, dynamic> json) {
    return NoticeEntry(
      title: (json['title'] ?? 'No Title').toString(),
      description: (json['msg'] ?? 'No Description').toString(),
    );
  }
}
