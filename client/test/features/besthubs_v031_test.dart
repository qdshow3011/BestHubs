import 'package:shtong/enum/enum.dart';
import 'package:shtong/features/xboard/state.dart';
import 'package:shtong/providers/providers.dart';
import 'package:shtong/state.dart';
import 'package:shtong/views/main_tabs/startup_gate.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_app.dart';

class _FakeXboard extends Xboard {
  @override
  XboardState build() => const XboardState(
    initialized: true,
    authed: true,
    email: 'a@example.com',
    baseUrl: 'https://panel.example.com',
  );

  @override
  Future<void> init() async {}
}

void main() {
  testWidgets(
    'startup confirm lands on home tab even when shell was left on mine',
    (tester) async {
      tester.view.physicalSize = const Size(412, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final container = ProviderContainer(
        overrides: [xboardProvider.overrideWith(() => _FakeXboard())],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      // Logout from 我的 leaves the shell on the mine tab.
      container.read(currentPageLabelProvider.notifier).toPage(PageLabel.mine);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const TestApp(
            locale: Locale('zh'),
            child: StartupGate(child: Text('HOME-SHELL')),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('确定，进入首页'), findsOneWidget);
      await tester.tap(find.text('确定，进入首页'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('HOME-SHELL'), findsOneWidget);
      expect(container.read(currentPageLabelProvider), PageLabel.dashboard);
    },
  );
}
