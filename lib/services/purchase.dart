import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart' show PurchaseStateWrapper, ReplacementMode;
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import '../core/prefs.dart';

import 'account.dart';

/// 판매 상품 하나(가격은 스토어가 정한다 — [krw] 는 스토어 가격을 못 받았을 때의 참고가).
/// 가격·상품 ID 규칙 = Talkverse 공통(2026-11-09 사용자 최종 확정, ~/talkverse/PRICING.md 앱 정가/할인가): 언어 1개 `lang_<코드>_1m`·`_3m`·`_1y`(자동 갱신 구독)·`_life`(비소모성),
/// 종합 패키지(모든 언어) `all_1y`·`all_life`. 앱 안에서는 사이트 가격을 안내·유도하지 않는다(스토어 규정).
class Plan {
  final String id;
  final int months; // 0 = 평생
  final bool bundle;
  final int krw; // 앱 할인가(스토어 판매가) — 스토어 가격을 못 받았을 때 표시
  final int listKrw; // 앱 정가(취소선 표기용, ~/talkverse/PRICING.md)
  final bool exam; // 프로+시험(JLPT N1·N2 포함) 구독 — 평생·종합은 [opensExam] 으로 함께 연다
  const Plan(this.id, this.months, this.krw, {this.listKrw = 0, this.bundle = false, this.exam = false});
  bool get opensExam => exam || lifetime || bundle;
  bool get lifetime => months == 0;
  bool get discounted => listKrw > krw;
  int get discountPct => discounted ? ((1 - krw / listKrw) * 100).round() : 0;
}

/// 앱 안 결제 — Talkverse 공용 클라이언트(한자앱 방식). 결제는 스토어(iOS StoreKit 2 · Android Play Billing),
/// 이용권 기록은 Talkverse ID(auth.talkverse.uk POST /me/purchases).
/// - 로그인 없이도 사고 복원할 수 있다(스토어가 기억 → 이 기기에 저장).
/// - 로그인돼 있으면 서버가 스토어에 확인해 계정 이용권으로 기록 → 다른 기기·다른 플랫폼에서도 열림. 로그인 전에 산 것은 로그인할 때 서버로 보낸다.
/// - 구독 기한(기기): iOS 는 거래마다 날짜가 새로 오므로 「거래 시각 + 기간 + 3일」. 안드로이드는 갱신돼도 첫 결제일이 그대로 와서
///   그 계산이면 첫 갱신 뒤 잠긴다 → 스토어가 「지금 가진 구독」으로 돌려주면(시작 때 조용한 복원·구매) 그때부터 3일 더 열어 두고,
///   시작할 때마다 다시 물어 늘린다(해지하면 스토어가 더는 돌려주지 않아 3일 뒤 닫힘, 외부 리뷰 12-13). 최종 판단은 서버(계정 이용권).
class Purchase {
  Purchase._();

  static String lang = 'ja';
  static List<Plan> plans = const [];
  /// 상품 ID → 만료 시각(ms, 평생이면 0)
  static final owned = ValueNotifier<Map<String, int>>(const {});
  static final products = ValueNotifier<Map<String, ProductDetails>>(const {});
  /// 스토어 상품 불러오기: 'loading' · 'ok' · 'failed'(결제 화면이 「잠시 뒤 다시 시도」를 보임 — 끝없이 돌지 않게, PAYWALL_SPEC §3)
  static final loadState = ValueNotifier<String>('loading');
  /// 구매 진행 상태 알림(화면이 듣고 안내): null = 없음, 'pending' · 'error' · 'done' · 'restored' · 'nothing'
  static final status = ValueNotifier<String?>(null);
  static StreamSubscription<List<PurchaseDetails>>? _sub;

  /// 통합 앱 연결(2026-11-09): false 면 이 패키지가 스토어 구매 스트림을 직접 듣지 않는다 —
  /// 통합 앱의 공용 결제가 스트림 하나를 듣고 [onPurchaseUpdates] 로 넘기며, completePurchase 도 통합 앱이 한다.
  /// 단독 앱은 true(예전과 같음). `embedInit()` 이 통합 앱이면 false 로 둔다.
  static bool ownStream = true;
  static bool _restoring = false, _restoredAny = false;
  /// 안드로이드 「구독 바꾸기」로 넘긴 (새 구독, 옛 구독) — 새 구독이 들어오면 옛 구독을 기기 기록에서 지운다.
  static (String, String)? _change;
  /// 옛 평생 상품 ID(2026-11-02 첫 판) — 복원·영수증에 오면 `lang_<코드>_life` 로 친다.
  static const _legacy = {'com.talkverse.japaneseUniverse.lifetime': 'lang_ja_life', 'lang_ja': 'lang_ja_life'};

  static Plan? plan(String id) => plans.where((p) => p.id == id).firstOrNull;

  /// 이 언어를 열 수 있는가 — 언어 상품(lang_<코드>_*) 또는 종합(all_*) 중 기한이 남은 것이 있으면.
  static bool owns(String code) {
    final now = DateTime.now().millisecondsSinceEpoch;
    return owned.value.entries.any((e) => (e.key.startsWith('lang_${code}_') || e.key.startsWith('all_')) && (e.value == 0 || e.value > now));
  }

  /// 시험 내용(JLPT N1·N2)을 여는 상품이 있는가 — 프로+시험(lang_<코드>_exam_*)·언어 평생(lang_<코드>_life)·종합(all_*) 중 기한이 남은 것.
  static bool ownsExam(String code) {
    final now = DateTime.now().millisecondsSinceEpoch;
    return owned.value.entries.any((e) => (e.key.startsWith('lang_${code}_exam_') || e.key == 'lang_${code}_life' || e.key.startsWith('all_')) && (e.value == 0 || e.value > now));
  }

  static Future<void> configure(String code, List<Plan> list) async {
    lang = code;
    plans = list;
    final p = await Prefs.getInstance();
    final raw = p.getString('iap_owned2');
    final m = <String, int>{if (raw != null) ...(jsonDecode(raw) as Map).map((k, v) => MapEntry('$k', (v as num).toInt()))};
    if ((p.getStringList('iap_owned') ?? const []).contains(code)) m['lang_${code}_life'] = 0; // 옛 저장 방식(평생 하나)
    owned.value = m;
    Account.user.addListener(_onAccount);
    _loadMirror(p);
    if (kIsWeb || !(Platform.isIOS || Platform.isAndroid)) {
      loadState.value = 'failed';
      return;
    }
    if (ownStream) _sub ??= InAppPurchase.instance.purchaseStream.listen(onPurchaseUpdates, onError: (_) => status.value = 'error');
    await loadProducts();
    // 안드로이드만 시작 때 조용히 다시 물어 기기 기록을 맞춘다(PAYWALL_SPEC §4). iOS 는 복원이 Apple ID 암호 창을 띄울 수 있어
    // 「구매 복원」 단추로만 — 미완료 거래는 purchaseStream 이 받는다(uk 11-23 기준 통일)
    if (ownStream && Platform.isAndroid) {
      try {
        await InAppPurchase.instance.restorePurchases();
      } catch (_) {}
    }
  }

  /// 상품 목록을 스토어에서 받는다(4초+6초 안에 못 받으면 failed).
  static Future<void> loadProducts() async {
    loadState.value = 'loading';
    try {
      if (!await InAppPurchase.instance.isAvailable().timeout(const Duration(seconds: 4))) {
        loadState.value = 'failed';
        return;
      }
      final r = await InAppPurchase.instance.queryProductDetails({for (final x in plans) x.id}).timeout(const Duration(seconds: 6));
      products.value = {for (final d in r.productDetails) d.id: d};
      loadState.value = products.value.isEmpty ? 'failed' : 'ok';
    } catch (_) {
      loadState.value = 'failed';
    }
  }

  /// 공통 저장 키(PAYWALL_SPEC §4): 이 언어 `<언어>_entitlement_v1`(Prefs 가 접두), 종합은 22개 언어 공통 `all_entitlement_v1`.
  static void _loadMirror(Prefs p) {
    final m = {...owned.value};
    for (final raw in [p.getString('entitlement_v1'), p.raw.getString('all_entitlement_v1')]) {
      if (raw == null) continue;
      try {
        (jsonDecode(raw) as Map).forEach((k, v) => m.putIfAbsent('$k', () => (v as num).toInt()));
      } catch (_) {}
    }
    owned.value = m;
  }

  static Future<void> _saveMirror(Prefs p) async {
    await p.setString('entitlement_v1', jsonEncode(owned.value));
    final all = {for (final e in owned.value.entries) if (e.key.startsWith('all_')) e.key: e.value};
    if (all.isNotEmpty) await p.raw.setString('all_entitlement_v1', jsonEncode(all));
  }

  /// 스토어 표시 가격(예 ₩3,900). 상품을 못 받았으면 null.
  static String? price(String id) => products.value[id]?.price;

  /// 이 언어의 자동 갱신 구독인가 — 프로와 프로+시험(lang_<코드>_exam_*) 모두. 평생·종합은 아니다.
  @visibleForTesting
  static bool isLangSub(String id) => RegExp('^lang_${RegExp.escape(lang)}_(exam_)?\\d+[my]\$').hasMatch(id);

  /// [id] 를 살 때 대신 끝낼 옛 구독 — 스토어가 지금 가진 것으로 준 [live] 중 이 언어의 다른 구독(가장 최근 것). 없으면 null.
  @visibleForTesting
  static GooglePlayPurchaseDetails? subToReplace(String id, List<GooglePlayPurchaseDetails> live) {
    if (!isLangSub(id)) return null;
    final subs = [
      for (final p in live)
        if (p.productID != id && isLangSub(p.productID) && p.billingClientPurchase.purchaseState == PurchaseStateWrapper.purchased) p,
    ]..sort((a, b) => b.billingClientPurchase.purchaseTime.compareTo(a.billingClientPurchase.purchaseTime));
    return subs.firstOrNull;
  }

  /// 새 구독 [id] 가 들어온 뒤의 기기 기록 — 그 구독으로 바꾼 옛 구독을 뺀다.
  @visibleForTesting
  static Map<String, int> dropReplaced(Map<String, int> owned, String id, (String, String)? change) =>
      change != null && change.$1 == id ? ({...owned}..remove(change.$2)) : owned;

  static Future<bool> buy(String id) async {
    final d = products.value[id];
    if (d == null) {
      status.value = 'error';
      return false;
    }
    status.value = 'pending';
    // 자동 갱신 구독도 이 호출로 산다(in_app_purchase 는 구독·비소모성을 같은 경로로 처리).
    // 안드로이드에서 이 언어의 다른 구독을 이미 가졌으면 「구독 바꾸기」로 넘긴다(새 구독이 하나 더 생겨 두 번 결제되지 않게).
    // 사기 직전에 스토어에 묻는다 — 기억해 둔 구독은 그사이 끝났거나 이미 바뀐 것일 수 있다(12-25).
    _change = null;
    try {
      PurchaseParam param = PurchaseParam(productDetails: d);
      if (!kIsWeb && Platform.isAndroid && isLangSub(id)) {
        final past = await InAppPurchase.instance.getPlatformAddition<InAppPurchaseAndroidPlatformAddition>().queryPastPurchases().timeout(const Duration(seconds: 10));
        if (past.error != null) {
          status.value = 'error'; // 옛 구독이 있는지 모르는 채로 새 구독을 팔지 않는다
          return false;
        }
        final old = subToReplace(id, past.pastPurchases);
        if (old != null) {
          _change = (id, old.productID);
          param = GooglePlayPurchaseParam(productDetails: d, changeSubscriptionParam: ChangeSubscriptionParam(oldPurchaseDetails: old, replacementMode: ReplacementMode.withTimeProration));
        }
      }
      final ok = await InAppPurchase.instance.buyNonConsumable(purchaseParam: param);
      if (!ok) status.value = 'error';
      return ok;
    } catch (_) {
      status.value = 'error'; // 스토어 호출 예외 — 「처리 중」에 멈추지 않게
      return false;
    }
  }

  /// 구매 복원(스토어 심사 요구). 결과는 [status] 로: 'restored' 또는 'nothing'.
  static Future<void> restore() async {
    _restoring = true;
    _restoredAny = false;
    status.value = 'pending';
    try {
      await InAppPurchase.instance.restorePurchases().timeout(const Duration(seconds: 30));
    } catch (_) {
      _restoring = false;
      status.value = _restoredAny ? 'restored' : 'error'; // 예외·시간 초과 — 「처리 중」에 멈추지 않게
      return;
    }
    // 복원할 것이 없으면 스트림에 아무것도 안 오는 플랫폼이 있다 — 잠시 뒤 결과를 정한다
    Future.delayed(const Duration(seconds: 4), () {
      if (_restoring) {
        _restoring = false;
        status.value = _restoredAny ? 'restored' : 'nothing';
      }
    });
  }

  static String? _known(String productId) {
    final id = _legacy[productId] ?? productId;
    return plan(id) != null || id.startsWith('lang_') || id.startsWith('all_') ? id : null;
  }

  /// 구매 갱신 처리. 단독 앱은 스토어 스트림이 직접 부르고, 통합 앱은 공용 결제가 이 언어 상품(lang_ja_*·all_*)만 골라 부른다.
  static Future<void> onPurchaseUpdates(List<PurchaseDetails> list) async {
    for (final pd in list) {
      final id = _known(pd.productID);
      switch (pd.status) {
        case PurchaseStatus.pending:
          status.value = 'pending';
        case PurchaseStatus.error:
          status.value = 'error';
        case PurchaseStatus.canceled:
          status.value = null;
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          if (id != null) {
            if (_change?.$1 == id) {
              owned.value = dropReplaced(owned.value, id, _change);
              _change = null;
            }
            await _grant(id, pd);
            final exp = owned.value[id] ?? 0;
            if (pd.status == PurchaseStatus.restored && exp != 0 && exp <= DateTime.now().millisecondsSinceEpoch) {
              // 기한이 끝난 옛 구독은 「복원됨」으로 세지 않는다(창을 닫지 않고 「기간이 끝난 구독」 안내)
              if (_restoring) status.value = 'expired';
              if (ownStream && pd.pendingCompletePurchase) await InAppPurchase.instance.completePurchase(pd);
              continue;
            }
            _restoredAny = true;
            status.value = pd.status == PurchaseStatus.restored ? 'restored' : 'done';
            if (_restoring) _restoring = false;
          }
      }
      if (ownStream && pd.pendingCompletePurchase) await InAppPurchase.instance.completePurchase(pd);
    }
  }

  static int _expiry(String id, PurchaseDetails pd) {
    final months = plan(id)?.months ?? (id.endsWith('_1m') ? 1 : id.endsWith('_3m') ? 3 : id.endsWith('_1y') ? 12 : 0);
    if (months == 0) return 0;
    final t = DateTime.fromMillisecondsSinceEpoch(int.tryParse(pd.transactionDate ?? '') ?? DateTime.now().millisecondsSinceEpoch);
    final byTxn = DateTime(t.year, t.month + months, t.day + 3, t.hour, t.minute).millisecondsSinceEpoch;
    // 안드로이드: 스토어가 돌려준 구독 = 지금 가진 구독(끝난 구독은 돌려주지 않음) → 지금부터 3일은 연다
    if (pd is GooglePlayPurchaseDetails) {
      final live = DateTime.now().add(const Duration(days: 3)).millisecondsSinceEpoch;
      return live > byTxn ? live : byTxn;
    }
    return byTxn;
  }

  static Future<void> _grant(String id, PurchaseDetails pd) async {
    final exp = _expiry(id, pd);
    final cur = owned.value[id];
    final keep = cur != null && (cur == 0 || (exp != 0 && cur > exp)); // 더 긴 기한이 있으면 유지
    if (!keep) owned.value = {...owned.value, id: exp};
    final p = await Prefs.getInstance();
    await p.setString('iap_owned2', jsonEncode(owned.value));
    await _saveMirror(p);
    // 서버로 보낼 영수증 — 로그인 전이면 쌓아 두었다가 로그인 때 보낸다
    final rec = {
      'platform': Platform.isIOS ? 'ios' : 'android',
      'product_id': pd.productID,
      if (Platform.isIOS) 'transaction_id': pd.purchaseID,
      if (Platform.isAndroid) 'purchase_token': pd.verificationData.serverVerificationData,
    };
    await p.setStringList('iap_pending', {...?p.getStringList('iap_pending'), jsonEncode(rec)}.toList());
    await _flush();
  }

  static void _onAccount() {
    if (Account.signedIn) _flush();
  }

  /// 쌓인 영수증을 계정에 붙인다. 실패한 것은 남겨 두고 다음에 다시.
  static Future<void> _flush() async {
    final at = Account.signedIn ? await Account.accessToken() : null;
    if (at == null) return;
    final p = await Prefs.getInstance();
    final left = <String>[];
    var sent = false;
    for (final s in [...?p.getStringList('iap_pending')]) {
      try {
        final r = await http.post(Uri.parse('${Account.base}/me/purchases'),
            headers: {'Authorization': 'Bearer $at', 'Content-Type': 'application/json'},
            body: jsonEncode({...jsonDecode(s) as Map<String, dynamic>, 'client_id': Account.clientId})).timeout(const Duration(seconds: 15));
        if (r.statusCode == 200) {
          sent = true;
        } else if (r.statusCode != 400) {
          left.add(s); // 401·403·404·409·429·5xx 등 → 남겨 두고 다시
        } // 400(잘못된 영수증)만 버린다
      } catch (_) {
        left.add(s);
      }
    }
    await p.setStringList('iap_pending', left);
    if (sent) await Account.refresh(); // 이용권 다시 받기
  }
}
