// TtokTtok: 이 컴퓨터(ID)의 구독 상태와 결제 버튼
// 상태는 결제 서버(coolpay)가 알려 준다: GET /api/ttokttok/status?id=<ID>
//   state: lifetime | active | trial | expired | unknown
// 실제로 접속을 막고 여는 것은 ID 서버(hbbs)가 같은 데이터로 판단한다.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

const String kTtokPayBase = 'https://pay.coolsistema.com';
// 만료가 이만큼 남으면 연장을 권한다
const int _kRenewHintDays = 30;

const Color _payColor = Color(0xFF0B6BCB);
const Color _paySoft = Color(0xFFE8F1FB);
const Color _badColor = Color(0xFFB42318);
const Color _badSoft = Color(0xFFFDECEC);

class _SubStatus {
  final String state;
  final int expiresAt;
  final int trialEndsAt;
  final String payUrl;
  _SubStatus(this.state, this.expiresAt, this.trialEndsAt, this.payUrl);
}

class TtokSubscriptionCard extends StatefulWidget {
  const TtokSubscriptionCard({Key? key}) : super(key: key);

  @override
  State<TtokSubscriptionCard> createState() => _TtokSubscriptionCardState();
}

class _TtokSubscriptionCardState extends State<TtokSubscriptionCard> {
  _SubStatus? _s;
  Timer? _timer;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _refresh();
    // 결제는 브라우저에서 하므로 가끔 다시 묻는다
    _timer = Timer.periodic(const Duration(minutes: 10), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_loading) return;
    _loading = true;
    try {
      final id = await bind.mainGetMyId();
      if (id.isEmpty) return;
      final uri = Uri.parse('$kTtokPayBase/api/ttokttok/status')
          .replace(queryParameters: {'id': id});
      final r = await http.get(uri).timeout(const Duration(seconds: 10));
      if (r.statusCode != 200) return;
      final j = jsonDecode(r.body) as Map<String, dynamic>;
      final s = _SubStatus(
        (j['state'] ?? 'unknown').toString(),
        (j['expires_at'] as num?)?.toInt() ?? 0,
        (j['trial_ends_at'] as num?)?.toInt() ?? 0,
        (j['pay_url'] ??
                '$kTtokPayBase/ttokttok?account=${Uri.encodeComponent(id)}')
            .toString(),
      );
      if (mounted) setState(() => _s = s);
    } catch (_) {
      // 인터넷이 없거나 결제 서버가 응답하지 않으면 카드를 그대로 둔다
    } finally {
      _loading = false;
    }
  }

  Future<void> _openPay() async {
    final s = _s;
    if (s == null) return;
    await launchUrl(Uri.parse(s.payUrl), mode: LaunchMode.externalApplication);
  }

  static int _daysLeft(int ts) {
    final left = ts - DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return left <= 0 ? 0 : (left + 86399) ~/ 86400;
  }

  static String _date(int ts) {
    final d = DateTime.fromMillisecondsSinceEpoch(ts * 1000).toLocal();
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    if (s == null || s.state == 'unknown') return const SizedBox.shrink();
    final textColor = Theme.of(context).textTheme.titleLarge?.color;
    final muted = TextStyle(fontSize: 11, color: textColor?.withOpacity(0.6));

    String text;
    String? button;
    var strong = false; // 결제가 필요한 상태: 눈에 띄게
    var bad = false;
    switch (s.state) {
      case 'lifetime':
        text = translate('ttok_sub_lifetime');
        break;
      case 'active':
        final n = _daysLeft(s.expiresAt);
        text = translate('ttok_sub_active').replaceAll('{date}', _date(s.expiresAt));
        if (n <= _kRenewHintDays) {
          text = translate('ttok_sub_expiring').replaceAll('{n}', '$n');
          button = translate('ttok_sub_renew');
          strong = true;
        }
        break;
      case 'trial':
        text = translate('ttok_sub_trial')
            .replaceAll('{n}', '${_daysLeft(s.trialEndsAt)}');
        button = translate('ttok_sub_pay');
        strong = true;
        break;
      default: // expired
        text = translate('ttok_sub_expired');
        button = translate('ttok_sub_pay');
        strong = true;
        bad = true;
    }

    final color = bad ? _badColor : _payColor;
    final soft = bad ? _badSoft : _paySoft;

    if (!strong) {
      // 기한 없음 / 넉넉히 남음: 한 줄만
      return Padding(
        padding: const EdgeInsets.only(left: 22, right: 16, top: 2, bottom: 6),
        child: Row(children: [
          Icon(Icons.verified_outlined, size: 14, color: textColor?.withOpacity(0.5)),
          const SizedBox(width: 6),
          Expanded(child: Text(text, style: muted)),
        ]),
      );
    }

    return Container(
      margin: const EdgeInsets.only(left: 20, right: 16, top: 2, bottom: 8),
      padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
      decoration: BoxDecoration(
        color: soft.withOpacity(0.7),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(bad ? Icons.block : Icons.card_membership,
                size: 18, color: color),
            const SizedBox(width: 6),
            Expanded(
                child: Text(text,
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: bad ? const Color(0xFF7A1A12) : textColor))),
          ]),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: color,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 32),
                ),
                onPressed: _openPay,
                child: Text(button ?? '',
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.bold)),
              ),
            ),
            IconButton(
              tooltip: translate('ttok_sub_refresh'),
              iconSize: 18,
              color: color,
              onPressed: _refresh,
              icon: const Icon(Icons.refresh),
            ),
          ]),
        ],
      ),
    );
  }
}
