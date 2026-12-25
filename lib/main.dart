import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/theme.dart';
import 'embed.dart';

export 'embed.dart' show appDb, JapaneseUniverseApp;

/// 단독 앱(일본어 유니버스). 초기화와 화면은 embed.dart — 통합 앱 Talkverse 도 같은 두 함수를 쓴다(2026-11-09).
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _setOrientations(); // 폰은 세로 고정, 태블릿·폴드 펼침(짧은 변 600 이상)은 회전 허용
  runApp(const BootScreen()); // 준비(자료 넣기·서버 확인)를 기다리는 동안 빈 로고에 멈춰 보이지 않게 먼저 그린다(2026-12-25)
  await embedInit(standalone: true);
  runApp(embedApp(onOrientation: _setOrientations));
}

/// 준비하는 동안 보이는 첫 화면. 화면 언어를 아직 모르므로 글자는 앱 이름(일본어)만.
class BootScreen extends StatelessWidget {
  const BootScreen({super.key});
  @override
  Widget build(BuildContext context) => const Directionality(
        textDirection: TextDirection.ltr,
        child: ColoredBox(
          color: AppColors.washi,
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('日本語', locale: Locale('ja', 'JP'), style: TextStyle(fontSize: 40, fontWeight: FontWeight.w800, color: AppColors.sumi)),
              SizedBox(height: 24),
              SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3, color: AppColors.muted)),
            ]),
          ),
        ),
      );
}

bool? _wide;

/// 짧은 변 600 이상(아이패드·태블릿·폴드 펼침)이면 가로 회전 허용, 아니면 세로 고정.
/// 폴드를 접고 펼 때마다 builder 에서 다시 계산한다.
Future<void> _setOrientations([double? shortest]) async {
  shortest ??= () {
    final v = WidgetsBinding.instance.platformDispatcher.views.first;
    return v.physicalSize.shortestSide / v.devicePixelRatio;
  }();
  final wide = shortest >= 600;
  if (wide == _wide && shortest != 0) return;
  _wide = wide;
  await SystemChrome.setPreferredOrientations(wide ? DeviceOrientation.values : [DeviceOrientation.portraitUp]);
}
