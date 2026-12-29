import 'package:flutter/material.dart';

import '../screens/paywall_screen.dart';
import 'account.dart';
import 'curriculum_plan.dart';
import 'dialogue_service.dart';
import 'entitlement.dart';
import 'purchase.dart';

/// 이용권 잠금 — 무료/유료 범위는 서버 커리큘럼 JSON(단계·급수 free, freeSenseLevels)이 정한다(PAYWALL_SPEC, 2026-11-23).
/// 잠긴 곳은 숨기지 않고 자물쇠를 보이고, 누르면 결제 화면.
class PaywallGate {
  PaywallGate._();

  /// 이용권·계정이 바뀌면 다시 그릴 것.
  static final Listenable changes = Listenable.merge([Purchase.owned, Account.user, Account.examLangs]);
  static bool get premium => Entitlement.premium;

  /// JLPT N1·N2 내용은 시험 권한으로 가른다(N3 이하는 프로).
  static bool get exam => Entitlement.exam;
  static bool examLevel(int jlpt) => jlpt <= 2;
  /// JLPT N5·N4 내용은 이용권 없이 연다(사용자 2026-11-30 「더 많이 공개해야지 N4까지는 무료야」).
  static bool levelFree(int jlpt) => jlpt >= 4;
  static bool openFor(int jlpt) => levelFree(jlpt) || paidOpen(jlpt);

  /// 급 무료를 치지 않은 잠금 — 누적 읽기처럼 무료 범위를 단원 수로 따로 정한 메뉴용.
  static bool paidOpen(int jlpt) => examLevel(jlpt) ? exam : premium;

  static CurriculumPlan? get _plan => CurriculumPlanStore.instance.plan;
  static Future<void> ensure() async => CurriculumPlanStore.instance.load();

  static bool dialogueFree(Dialogue d) => d.free ?? isDialogueFree(d.id, d.region, _plan);
  static bool dialogueOpen(Dialogue d) => premium || dialogueFree(d);

  /// 회화 첫 화면 카드(첫 대사·그림이 보인다)에 올릴 편 — 마지막으로 연 편, 잠겼으면 [level] 의 열린 첫 편(2026-12-29).
  static Dialogue? cardDialogue(Dialogue? last, List<Dialogue> level) =>
      last != null && dialogueOpen(last) ? last : level.where(dialogueOpen).firstOrNull;

  /// 언어감각 급(0부터) 이 무료인가.
  static bool senseLevelFree(int levelIndex) => levelIndex < (_plan?.freeSenseLevels ?? 1);

  /// 열 수 있으면 true. 잠겨 있으면 결제 화면을 띄우고, 산 뒤 열리면 true.
  static Future<bool> pass(BuildContext context, bool free) async {
    if (free || premium) return true;
    await PaywallScreen.show(context);
    return premium;
  }

  /// [pass] 의 급수판 — N1·N2 는 시험 권한이 있어야 열린다.
  static Future<bool> passLevel(BuildContext context, int jlpt, bool free, {bool byLevel = true}) async {
    bool ok() => byLevel ? openFor(jlpt) : paidOpen(jlpt);
    if (free || ok()) return true;
    // N1·N2 잠금은 그 급을 여는 상품(프로+JLPT·평생·종합)만 보이는 결제창(외부 리뷰 12-13 — 일반 프로를 사도 안 열리던 것)
    await PaywallScreen.show(context, exam: examLevel(jlpt));
    return ok();
  }
}

/// 잠금 표시(자물쇠).
class LockBadge extends StatelessWidget {
  final double size;
  const LockBadge({super.key, this.size = 18});
  @override
  Widget build(BuildContext context) => Icon(Icons.lock_outline, size: size, color: const Color(0xFF9A5F38));
}
