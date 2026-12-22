import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lte_cam_sender/ui/live_screen.dart';

void main() {
  const portrait = Size(390, 844);
  const landscape = Size(844, 390);
  const safeBottom = 34.0;

  Future<void> pumpChrome(WidgetTester tester, Size size, {required bool locked}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(bottom: safeBottom);
    tester.view.viewPadding = const FakeViewPadding(bottom: safeBottom);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          backgroundColor: Colors.black,
          body: Stack(
            fit: StackFit.expand,
            children: [
              const SizedBox.expand(),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: LiveBottomChrome(
                  audioDb: -20,
                  locked: locked,
                  live: locked,
                  muted: false,
                  failMessage: null,
                  intercomStatus: '인터컴 연결',
                  intercomMessages: const ['조준: 잘 보이나', '감독: 소리 확인'],
                  intercomRooms: const [],
                  onOpenSettings: () {},
                  onToggleMute: () {},
                  onToggleLive: () {},
                  onUnlock: () {},
                  onPickRoom: (_) {},
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void expectPinnedToBottom(WidgetTester tester, Size size) {
    final screen = tester.getRect(find.byType(Scaffold));
    final bar = tester.getRect(find.byKey(const Key('live-intercom-bar')));
    final mic = tester.getRect(find.byKey(const Key('live-mic-button')));
    expect(screen.size, size);
    // 세이프에어리어(34) + 여백(8) 바로 위
    expect(bar.bottom, closeTo(screen.bottom - safeBottom - 8, 1.5));
    expect(mic.bottom, lessThanOrEqualTo(bar.top + 0.5));
    expect(find.text('조준: 잘 보이나\n감독: 소리 확인'), findsOneWidget);
  }

  testWidgets('세로: 인터컴은 맨 아래, 마이크·잠금과 겹치지 않음', (tester) async {
    await pumpChrome(tester, portrait, locked: true);
    expectPinnedToBottom(tester, portrait);
    final bar = tester.getRect(find.byKey(const Key('live-intercom-bar')));
    final lock = tester.getRect(find.byKey(const Key('live-lock-bar')));
    expect(lock.bottom, lessThanOrEqualTo(bar.top + 0.5));
  });

  testWidgets('가로: 인터컴은 맨 아래, 마이크·잠금과 겹치지 않음', (tester) async {
    await pumpChrome(tester, landscape, locked: true);
    expectPinnedToBottom(tester, landscape);
    final bar = tester.getRect(find.byKey(const Key('live-intercom-bar')));
    final lock = tester.getRect(find.byKey(const Key('live-lock-bar')));
    expect(lock.bottom, lessThanOrEqualTo(bar.top + 0.5));
  });

  testWidgets('GO LIVE 버튼도 인터컴 위에 있음', (tester) async {
    await pumpChrome(tester, portrait, locked: false);
    expectPinnedToBottom(tester, portrait);
    final bar = tester.getRect(find.byKey(const Key('live-intercom-bar')));
    final go = tester.getRect(find.byKey(const Key('live-go-button')));
    expect(go.bottom, lessThanOrEqualTo(bar.top + 0.5));
  });
}
