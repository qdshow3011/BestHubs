import 'package:shtong/features/xboard/models.dart';
import 'package:shtong/features/xboard/state.dart';
import 'package:shtong/features/xboard/view.dart';
import 'package:shtong/l10n/l10n_zh.dart';
import 'package:shtong/state.dart';
import 'package:shtong/views/main_tabs/usage_pages.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_app.dart';

class _FakeXboard extends Xboard {
  var logoutCalls = 0;

  @override
  XboardState build() => const XboardState(
    initialized: true,
    authed: true,
    email: 'a@example.com',
    baseUrl: 'https://panel.example.com',
    balanceInfo: XboardBalanceInfo(balance: 12345),
    vpnUsageByNode: XboardVpnUsageByNode(
      nodes: [
        XboardVpnUsageNode(
          name: 'a-very-long-node-name-that-must-not-wrap',
          type: 'vless',
          total: 1024,
        ),
      ],
    ),
  );

  @override
  Future<void> init() async {}

  @override
  Future<void> refreshVpnUsage() async {}

  @override
  Future<void> logout() async {
    logoutCalls++;
    state = const XboardState(
      initialized: true,
      baseUrl: 'https://panel.example.com',
    );
  }
}

void main() {
  test('mine renames: 充值 and 工单', () {
    final zh = AppLocalizationsZh();
    expect(zh.mineBalanceRecharge, '充值');
    expect(zh.xboardTickets, '工单');
    expect(zh.xboardBalance, '余额');
    expect(zh.xboardLogout, '退出登录');
  });

  Future<_FakeXboard> pump(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(412, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final fake = _FakeXboard();
    final container = ProviderContainer(
      overrides: [xboardProvider.overrideWith(() => fake)],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(locale: const Locale('zh'), child: child),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    return fake;
  }

  testWidgets('account page: 余额 row, 充值 row, 退出登录 works', (tester) async {
    final fake = await pump(tester, const XboardView());
    expect(find.text('余额'), findsOneWidget);
    expect(find.text('充值'), findsOneWidget);
    expect(find.text('余额充值'), findsNothing);
    expect(find.text('退出登录'), findsOneWidget);
    await tester.tap(find.text('退出登录'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(fake.logoutCalls, 1);
  });

  testWidgets('data page node name and protocol share one smaller line', (
    tester,
  ) async {
    await pump(tester, const VpnTrafficView());
    final line = find.text('a-very-long-node-name-that-must-not-wrap · vless');
    expect(line, findsOneWidget);
    expect(find.text('vless'), findsNothing);
    final text = tester.widget<Text>(line);
    expect(text.maxLines, 1);
    expect(text.softWrap, isFalse);
    expect(text.overflow, TextOverflow.ellipsis);
    expect(text.style?.fontSize, 14);
  });
}
