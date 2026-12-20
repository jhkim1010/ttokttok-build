// TtokTtok: 이 컴퓨터에 들어오는 두 개의 문
//  - 똑똑 모드: 켜면 10분 뒤 저절로 꺼진다 (옵션 knock-until = 꺼지는 시각, 유닉스 초)
//  - 신뢰 모드: 고정 암호를 아는 사람은 묻지 않고 들어온다 (옵션 trust-mode = "Y")
// 실제 허락 여부는 Rust 서버(src/server/connection.rs)가 같은 옵션으로 판단한다.
import 'dart:async';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/desktop/pages/desktop_home_page.dart';
import 'package:flutter_hbb/models/platform_model.dart';

const String kOptionKnockUntil = 'knock-until';
const String kOptionTrustMode = 'trust-mode';
const int kKnockStepSeconds = 600;

const Color _knockColor = Color(0xFFC2410C);
const Color _knockSoft = Color(0xFFFFF4EC);
const Color _trustColor = Color(0xFF2F6B4F);
const Color _trustSoft = Color(0xFFE8F3EC);

int _nowSecs() => DateTime.now().millisecondsSinceEpoch ~/ 1000;

/// 똑똑 모드 남은 초 (0 이면 꺼짐)
int knockSecondsLeft() {
  final until =
      int.tryParse(bind.mainGetOptionSync(key: kOptionKnockUntil)) ?? 0;
  final left = until - _nowSecs();
  return left > 0 ? left : 0;
}

bool trustModeOn() => bind.mainGetOptionSync(key: kOptionTrustMode) == 'Y';

Future<void> knockAddTenMinutes() async {
  final until = _nowSecs() + knockSecondsLeft() + kKnockStepSeconds;
  await bind.mainSetOption(key: kOptionKnockUntil, value: until.toString());
}

Future<void> knockTurnOff() async {
  await bind.mainSetOption(key: kOptionKnockUntil, value: '');
}

String _mmss(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';

class TtokDoorsCard extends StatefulWidget {
  const TtokDoorsCard({Key? key}) : super(key: key);

  @override
  State<TtokDoorsCard> createState() => _TtokDoorsCardState();
}

class _TtokDoorsCardState extends State<TtokDoorsCard> {
  Timer? _timer;
  int _left = 0;
  bool _trust = false;
  bool _hasPassword = false;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    // 앱 창이 열려 있으면 깨어 있는 상태다 (자동 시작을 끈 경우 부팅 뒤 잠들어 있다)
    if (bind.mainGetOptionSync(key: 'ttok-asleep') == 'Y') {
      await bind.mainSetOption(key: 'ttok-asleep', value: '');
    }
    final hasPw =
        (await bind.mainGetCommon(key: 'permanent-password-set')) == 'true';
    if (!mounted) return;
    setState(() {
      _left = knockSecondsLeft();
      _trust = trustModeOn();
      _hasPassword = hasPw;
    });
  }

  Future<void> _setTrust(bool on) async {
    if (on && !_hasPassword) {
      // 고정 암호가 없으면 먼저 정한다. 정해지면 신뢰 모드를 켠다.
      setPasswordDialog(notEmptyCallback: () async {
        await bind.mainSetOption(key: kOptionTrustMode, value: 'Y');
        _refresh();
      });
      return;
    }
    await bind.mainSetOption(key: kOptionTrustMode, value: on ? 'Y' : '');
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final knockOn = _left > 0;
    final trustOn = _trust && _hasPassword;
    final textColor = Theme.of(context).textTheme.titleLarge?.color;
    final sub = TextStyle(fontSize: 11, color: textColor?.withOpacity(0.6));
    final locked = bind.isDisableSettings();

    Widget door({
      required String title,
      required String desc,
      required bool on,
      required Color color,
      required Color soft,
      required ValueChanged<bool>? onChanged,
      Widget? extra,
    }) {
      return Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(10, 6, 4, 8),
        decoration: BoxDecoration(
          color: on ? soft.withOpacity(0.6) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
              color: on ? color : Theme.of(context).dividerColor,
              width: on ? 1.5 : 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(
                  child: Text(title,
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: on ? color : textColor))),
              Transform.scale(
                scale: 0.8,
                child: Switch(
                  value: on,
                  activeColor: color,
                  onChanged: locked ? null : onChanged,
                ),
              ),
            ]),
            Text(desc, style: sub),
            if (extra != null) extra,
          ],
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(left: 20, right: 16, top: 10, bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!knockOn && !trustOn)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF1B2433),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(children: [
                const Icon(Icons.lock_outline, color: Colors.white, size: 18),
                const SizedBox(width: 8),
                Expanded(
                    child: Text(translate('ttok_doors_closed_here'),
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.bold))),
              ]),
            ),
          door(
            title: translate('Knock mode'),
            desc: knockOn
                ? translate('knock_mode_desc_on')
                : translate('knock_mode_desc_off'),
            on: knockOn,
            color: _knockColor,
            soft: _knockSoft,
            onChanged: (v) async {
              if (v) {
                await knockAddTenMinutes();
              } else {
                await knockTurnOff();
              }
              _refresh();
            },
            extra: knockOn
                ? Padding(
                    padding: const EdgeInsets.only(top: 6, right: 6),
                    child: Row(children: [
                      Text(_mmss(_left),
                          style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                              color: _knockColor,
                              fontFeatures: [FontFeature.tabularFigures()])),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: LinearProgressIndicator(
                            value: (_left / kKnockStepSeconds).clamp(0.0, 1.0),
                            minHeight: 5,
                            color: _knockColor,
                            backgroundColor: const Color(0xFFFBD9C2),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _knockColor,
                          side: const BorderSide(color: Color(0xFFE8B392)),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(0, 30),
                        ),
                        onPressed: locked
                            ? null
                            : () async {
                                await knockAddTenMinutes();
                                _refresh();
                              },
                        child: Text(translate('knock_plus_10'),
                            style: const TextStyle(
                                fontSize: 12, fontWeight: FontWeight.bold)),
                      ),
                    ]),
                  )
                : null,
          ),
          door(
            title: translate('trust_mode'),
            desc: _hasPassword
                ? translate('trust_mode_desc')
                : translate('trust_mode_need_password'),
            on: trustOn,
            color: _trustColor,
            soft: _trustSoft,
            onChanged: (v) => _setTrust(v),
            extra: _hasPassword && !locked
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: _trustColor,
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(0, 28),
                      ),
                      onPressed: () => setPasswordDialog(),
                      child: Text(translate('trust_change_password'),
                          style: const TextStyle(fontSize: 12)),
                    ),
                  )
                : null,
          ),
        ],
      ),
    );
  }
}
