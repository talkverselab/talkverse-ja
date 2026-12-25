import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:japanese_universe/services/purchase.dart';

GooglePlayPurchaseDetails _p(String id, int time, {PurchaseStateWrapper state = PurchaseStateWrapper.purchased}) =>
    GooglePlayPurchaseDetails.fromPurchase(PurchaseWrapper(
      orderId: 'o$time',
      packageName: 'app',
      purchaseTime: time,
      purchaseToken: 't$time',
      signature: '',
      products: [id],
      isAutoRenewing: true,
      originalJson: '{}',
      isAcknowledged: true,
      purchaseState: state,
    )).first;

void main() {
  setUp(() => Purchase.lang = 'ja');

  test('프로와 프로+시험은 구독, 평생·종합·다른 언어는 아님', () {
    for (final id in ['lang_ja_1m', 'lang_ja_3m', 'lang_ja_1y', 'lang_ja_exam_1m', 'lang_ja_exam_1y']) {
      expect(Purchase.isLangSub(id), isTrue, reason: id);
    }
    for (final id in ['lang_ja_life', 'all_1y', 'all_life', 'lang_ko_1m']) {
      expect(Purchase.isLangSub(id), isFalse, reason: id);
    }
  });

  test('프로 ↔ 프로+시험도 옛 구독을 넘긴다', () {
    expect(Purchase.subToReplace('lang_ja_exam_1m', [_p('lang_ja_1m', 1)])?.productID, 'lang_ja_1m');
    expect(Purchase.subToReplace('lang_ja_1y', [_p('lang_ja_exam_1m', 1)])?.productID, 'lang_ja_exam_1m');
  });

  test('가장 최근 구독을 넘기고, 같은 상품·결제 대기·평생은 넘기지 않는다', () {
    expect(Purchase.subToReplace('lang_ja_1y', [_p('lang_ja_1m', 1), _p('lang_ja_3m', 2)])?.productID, 'lang_ja_3m');
    expect(Purchase.subToReplace('lang_ja_1m', [_p('lang_ja_1m', 1), _p('lang_ja_life', 2)]), isNull);
    expect(Purchase.subToReplace('lang_ja_1y', [_p('lang_ja_1m', 1, state: PurchaseStateWrapper.pending)]), isNull);
    expect(Purchase.subToReplace('lang_ja_life', [_p('lang_ja_1m', 1)]), isNull);
  });

  test('바꾼 새 구독이 들어오면 옛 구독만 기록에서 빠진다', () {
    const owned = {'lang_ja_1m': 5, 'all_1y': 9};
    expect(Purchase.dropReplaced(owned, 'lang_ja_1y', ('lang_ja_1y', 'lang_ja_1m')), {'all_1y': 9});
    expect(Purchase.dropReplaced(owned, 'lang_ja_3m', ('lang_ja_1y', 'lang_ja_1m')), owned);
    expect(Purchase.dropReplaced(owned, 'lang_ja_1y', null), owned);
  });
}
