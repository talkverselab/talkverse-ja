import 'package:flutter/material.dart' hide Text;

import '../core/l10n.dart';
import '../core/platform.dart';
import '../core/theme.dart';
import '../services/account.dart';
import '../services/purchase.dart';
import '../widgets/legal_links.dart';
import 'custom_script_screen.dart' show kCustomScriptLive;
import 'login_screen.dart';
import '../core/tr_text.dart';

/// 유료 잠금 시트 — 상품 고르기 + 인앱 결제(출시 점검 2026-11-09).
/// 스토어 규정: 가격·기간·자동 갱신·해지 방법을 구매 버튼 가까이, 평생은 「서비스 운영 기간 동안」, 구매 복원, 미리 선택된 상품 없음,
/// 약관·개인정보처리방침 링크. 앱 안에서 사이트 가격을 안내·유도하지 않는다.
class PaywallScreen extends StatefulWidget {
  /// N1·N2 잠금에서 열었을 때 — 그 급을 여는 상품(프로+JLPT·평생·종합)만 보인다(외부 리뷰 12-13).
  final bool exam;
  const PaywallScreen({super.key, this.exam = false});

  static Future<void> show(BuildContext context, {bool exam = false}) {
    Purchase.status.value = null;
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppColors.washi,
      constraints: const BoxConstraints(maxWidth: 640),
      builder: (_) => PaywallScreen(exam: exam),
    );
  }

  @override
  State<PaywallScreen> createState() => _PaywallScreenState();
}

class _PaywallScreenState extends State<PaywallScreen> {
  String? _sel; // 미리 고르지 않는다
  bool _restoreTap = false; // 마지막 동작이 복원이었나(오류 문구를 가른다)

  @override
  void initState() {
    super.initState();
    // 상품이 없으면 열 때 다시 받는다 — 시작 때 받기가 걸려 있어도 10초 안에 「다시 시도·닫기」로 넘어간다(uk 리뷰 12-09)
    if (Purchase.products.value.isEmpty) Purchase.loadProducts();
  }

  String _title(Plan p) => p.exam ? '${tr('프로+JLPT')} ${_base(p)} · ${tr('JLPT N1·N2 포함')}' : (p.lifetime && !p.bundle ? '${_base(p)} · ${tr('JLPT N1·N2 포함')}' : _base(p));

  String _base(Plan p) => switch ((p.bundle, p.months)) {
    (false, 1) => tr('1개월'),
    (false, 3) => tr('3개월'),
    (false, 12) => tr('1년'),
    (false, _) => tr('평생 이용권(서비스 운영 기간 동안)'),
    (true, 12) => tr('종합 패키지 1년 — 모든 언어'),
    (true, _) => tr('종합 패키지 평생 — 모든 언어(서비스 운영 기간 동안)'),
  };

  String _terms(Plan p) => p.lifetime
      ? tr('한 번 결제 · 자동 갱신 없음')
      : trf('{0}마다 자동 갱신 · 언제든 해지', [
          p.months == 12
              ? tr('1년')
              : p.months == 1
              ? tr('1개월')
              : p.months == 3
              ? tr('3개월')
              : trf('{0}개월', [p.months]),
        ]);

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String?>(
      valueListenable: Purchase.status,
      builder: (c, st, _) {
        if (st == 'done' || st == 'restored') {
          final m = ScaffoldMessenger.maybeOf(c);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (Navigator.canPop(c)) Navigator.pop(c);
            if (st == 'restored') m?.showSnackBar(SnackBar(content: Text(tr('구매를 복원했어요.'))));
          });
        }
        final busy = st == 'pending';
        return ValueListenableBuilder(
          valueListenable: Purchase.products,
          builder: (c, _, _) {
            final sel = _sel == null ? null : Purchase.plan(_sel!);
            final selPrice = sel == null ? null : Purchase.price(sel.id);
            return SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + bottomInset(context)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            tr('유료 기능입니다'),
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.beni),
                          ),
                        ),
                        // 닫기 단추는 언제나 보이게(스토어 심사 — 끌어내리기만으로 닫히지 않게)
                        IconButton(
                          tooltip: tr('닫기'),
                          icon: const Icon(Icons.close, color: AppColors.sumi),
                          onPressed: () => Navigator.maybePop(context),
                        ),
                      ],
                    ),
                    Text(
                      tr('이용권 선택'),
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppColors.sumi),
                    ),
                    const SizedBox(height: 10),
                    // 혜택 = PAYWALL_SPEC §2 유료 목록 그대로
                    _row(Icons.check_circle, tr('토크버스 커리큘럼 2단계 이상')),
                    _row(Icons.check_circle, tr('회화 2단계(L2) 이상 모든 편')),
                    if (widget.exam) _row(Icons.workspace_premium, tr('이 메뉴(JLPT N1·N2)는 「JLPT N1·N2 포함」 이용권부터 열려요')) else _row(Icons.check_circle, tr('JLPT N3 대비 (N1·N2 는 「JLPT N1·N2 포함」 이용권)')),
                    _row(Icons.check_circle, tr('언어감각 익히기 S6부터')),
                    if (kCustomScriptLive) _row(Icons.check_circle, tr('맞춤 회화 만들기 무제한 (주제·상황·레벨을 골라 나만의 회화)')),
                    _row(Icons.check_circle, tr('로그인하면 다른 기기에서도')),
                    _row(Icons.check_circle_outline, tr('회화 L0 전부·L1 절반·L2~L4 다섯 편씩, 글자·발음·단어 기본은 무료'), muted: true),
                    const SizedBox(height: 10),
                    ValueListenableBuilder<String>(
                      valueListenable: Purchase.loadState,
                      builder: (c, ls, _) {
                        final shown = Purchase.plans.where((p) => Purchase.price(p.id) != null).toList(); // 가격은 스토어 값만 — 못 받은 상품은 안 보임
                        if (ls == 'loading' && shown.isEmpty) {
                          return const Padding(
                            padding: EdgeInsets.all(20),
                            child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
                          );
                        }
                        if (shown.isEmpty) {
                          // 스토어 연결 실패 — 끝없이 돌지 않고 다시 시도·닫기(PAYWALL_SPEC §3)
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                tr('스토어에 연결하지 못했어요. 잠시 뒤 다시 시도해 주세요.'),
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 13.5, color: AppColors.sumi, fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  OutlinedButton(onPressed: Purchase.loadProducts, child: Text(tr('다시 시도'))),
                                  const SizedBox(width: 8),
                                  TextButton(onPressed: () => Navigator.maybePop(context), child: Text(tr('닫기'))),
                                ],
                              ),
                            ],
                          );
                        }
                        // 묶음: 일반(구독) · JLPT N1·N2 포함(프로+JLPT·평생) · 종합. N1·N2 잠금에서 열면 일반은 빼고 시험 포함을 맨 위로.
                        final general = shown.where((x) => !x.bundle && !x.opensExam).toList();
                        final exam = shown.where((x) => !x.bundle && x.opensExam).toList();
                        final bundle = shown.where((x) => x.bundle).toList();
                        Widget group(String head, List<Plan> l) => l.isEmpty
                            ? const SizedBox.shrink()
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    head,
                                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColors.sumiLight),
                                  ),
                                  const SizedBox(height: 6),
                                  for (final p in l) _planTile(p, busy),
                                  const SizedBox(height: 8),
                                ],
                              );
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [if (!widget.exam) group(tr('일본어 프로 — JLPT N3 까지'), general), group(tr('일본어 프로+JLPT — N1·N2 포함'), exam), group(tr('종합 패키지 — Talkverse 모든 언어 앱'), bundle)],
                        );
                      },
                    ),
                    const SizedBox(height: 10),
                    if (st == 'error')
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          _restoreTap ? tr('스토어에 연결하지 못했어요. 잠시 뒤 다시 시도해 주세요.') : tr('결제를 마치지 못했습니다. 다시 시도해 주세요.'),
                          style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w700),
                        ),
                      ),
                    if (st == 'expired')
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          tr('기간이 끝난 구독이라 다시 열 수 없어요. 새로 구독하면 열립니다.'),
                          style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700),
                        ),
                      ),
                    if (st == 'nothing')
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          tr('복원할 구매가 없습니다.'),
                          style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700),
                        ),
                      ),
                    // 구매 버튼 바로 위: 고른 상품의 가격·기간·갱신·해지
                    if (sel != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          sel.lifetime
                              ? trf('{0} · {1} · 한 번 결제, 자동 갱신 없음', [_title(sel), selPrice ?? ''])
                              : trf('{0} · {1} · 기간이 끝나면 같은 가격으로 자동 갱신됩니다. 갱신 24시간 전까지 해지하면 다음 결제가 되지 않습니다.', [_title(sel), selPrice ?? '']),
                          style: const TextStyle(fontSize: 12, color: AppColors.sumi, height: 1.45, fontWeight: FontWeight.w600),
                        ),
                      ),
                    // 상품을 못 받았으면 구매 단추·해지 안내는 숨긴다(위 「다시 시도·닫기」만)
                    if (Purchase.plans.any((p) => Purchase.price(p.id) != null)) ...[
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.beni,
                          foregroundColor: Colors.white,
                          minimumSize: const Size.fromHeight(54),
                          textStyle: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w900),
                          shape: const StadiumBorder(),
                        ),
                        onPressed: busy || sel == null || selPrice == null
                            ? null
                            : () {
                                _restoreTap = false;
                                Purchase.buy(sel.id);
                              },
                        child: busy
                            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                            : Text(
                                sel == null
                                    ? tr('이용권을 골라 주세요')
                                    : selPrice == null
                                    ? tr('스토어에 연결하는 중…')
                                    : '${tr('구매')} · $selPrice',
                              ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        isIOS ? tr('구독 해지: 설정 → 내 이름(Apple ID) → 구독 → 일본어 유니버스 → 구독 취소') : tr('구독 해지: Google Play → 프로필 → 결제 및 정기 결제 → 정기 결제 → 일본어 유니버스 → 해지'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 11.5, color: AppColors.sumiLight, height: 1.4),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      tr('환불은 구입한 스토어의 정책에 따릅니다.'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 11.5, color: AppColors.sumiLight, height: 1.4),
                    ),
                    const SizedBox(height: 6),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        shape: const StadiumBorder(),
                        side: const BorderSide(color: AppColors.line),
                      ),
                      onPressed: busy
                          ? null
                          : () {
                              _restoreTap = true;
                              Purchase.restore();
                            },
                      child: Text(
                        tr('이전 구매 복원'),
                        style: const TextStyle(color: AppColors.sumi, fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(height: 6),
                    ValueListenableBuilder(
                      valueListenable: Account.user,
                      builder: (c, u, _) => u == null
                          ? TextButton(
                              onPressed: () => LoginScreen.open(context),
                              child: Text(tr('로그인하면 다른 기기에서도 이용권이 열립니다 (선택)'), style: const TextStyle(fontSize: 12.5, color: AppColors.ai)),
                            )
                          : Text(
                              tr('로그인됨 — 구매는 Talkverse 계정에 기록되어 다른 기기에서도 열립니다.'),
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
                            ),
                    ),
                    Text(
                      isIOS ? tr('결제는 App Store 에서 처리됩니다. 표시 가격은 스토어 가격을 따르며 세금이 포함될 수 있습니다. 숨은 요금은 없습니다.') : tr('결제는 Google Play 에서 처리됩니다. 표시 가격은 스토어 가격을 따르며 세금이 포함될 수 있습니다. 숨은 요금은 없습니다.'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 11, color: AppColors.muted, height: 1.4),
                    ),
                    const LegalLinks(),
                    Text(
                      tr('JLPT(일본어능력시험)는 일본국제교육지원협회·국제교류기금의 시험이며, 이 앱은 시험 주관 기관과 관계가 없습니다.'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 10.5, color: AppColors.muted, height: 1.4),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _planTile(Plan p, bool busy) {
    final on = _sel == p.id;
    final price = Purchase.price(p.id) ?? '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Semantics(
        selected: on,
        button: true,
        label: '${_title(p)} $price ${_terms(p)}',
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: busy ? null : () => setState(() => _sel = p.id),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: on ? AppColors.beni.withValues(alpha: 0.08) : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: on ? AppColors.beni : AppColors.line, width: on ? 2 : 1),
            ),
            child: Row(
              children: [
                Icon(on ? Icons.radio_button_checked : Icons.radio_button_off, size: 20, color: on ? AppColors.beni : AppColors.muted),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _title(p),
                        style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: AppColors.sumi),
                      ),
                      Text(_terms(p), style: const TextStyle(fontSize: 11.5, color: AppColors.sumiLight)),
                    ],
                  ),
                ),
                Text(
                  price,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.sumi),
                ), // 스토어 가격만(코드 원화·할인 표시 없음)
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(IconData icon, String text, {bool muted = false}) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: muted ? AppColors.muted : AppColors.matcha),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(fontSize: 13.5, height: 1.35, color: muted ? AppColors.muted : AppColors.sumi, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}
