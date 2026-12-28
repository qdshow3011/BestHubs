import 'dart:io';

import 'package:shtong/common/common.dart';
import 'package:shtong/common/task.dart';
import 'package:shtong/core/controller.dart';
import 'package:shtong/core/interface.dart';
import 'package:shtong/enum/enum.dart';
import 'package:shtong/features/quick_connect/scenario.dart';
import 'package:shtong/features/quick_connect/scene_pick.dart';
import 'package:shtong/features/xboard/state.dart';
import 'package:shtong/models/models.dart';
import 'package:shtong/providers/providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:riverpod/riverpod.dart';

import '../helpers/preferences.dart';
import '../helpers/test_profiles.dart';

class _MockCore extends Mock implements CoreHandlerInterface {}

class _FakeXboard extends Xboard {
  @override
  XboardState build() => const XboardState(initialized: true);

  @override
  Future<void> init() async {}
}

const _us = Proxy(name: 'US 01', type: 'ss');
const _groups = [
  Group(
    type: GroupType.Selector,
    name: 'BestHubs',
    now: '自动选择',
    all: [
      Proxy(name: '自动选择', type: 'url-test'),
      _us,
    ],
  ),
  Group(
    type: GroupType.Selector,
    name: 'GLOBAL',
    now: 'DIRECT',
    all: [
      Proxy(name: 'DIRECT', type: 'direct'),
      _us,
    ],
  ),
  Group(
    type: GroupType.Selector,
    name: 'AI应用',
    hidden: true,
    now: 'US 01',
    all: [_us],
  ),
  Group(
    type: GroupType.Selector,
    name: '开发办公',
    hidden: true,
    now: 'US 01',
    all: [_us],
  ),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('routing mode follows scene: AI global, others rule', () {
    expect(OverseasScenario.ai.routingMode, Mode.global);
    expect(OverseasScenario.general.routingMode, Mode.rule);
    expect(OverseasScenario.work.routingMode, Mode.rule);
  });

  test('aiProxyRules covers Muse and friends, dedupes, needs group', () {
    final rules = aiProxyRules(
      {'AI应用'},
      const ['DOMAIN-SUFFIX,meta.ai,AI应用', 'MATCH,BestHubs'],
    );
    expect(rules, contains('DOMAIN-SUFFIX,muse.ai,AI应用'));
    expect(rules, contains('DOMAIN-SUFFIX,chatgpt.com,AI应用'));
    expect(rules, contains('DOMAIN-SUFFIX,claude.ai,AI应用'));
    expect(rules, contains('DOMAIN-SUFFIX,gemini.google.com,AI应用'));
    expect(rules, isNot(contains('DOMAIN-SUFFIX,meta.ai,AI应用')));
    expect(aiProxyRules({'BestHubs'}, const []), isEmpty);
  });

  test('home carries no connection exclusion block', () {
    final home = File('lib/views/main_tabs/home_view.dart').readAsStringSync();
    expect(home, isNot(contains('连接互斥提示')));
    expect(home, isNot(contains('connectionExclusionNote')));
  });

  group('scene pick applies routing mode and pins node everywhere', () {
    late _MockCore core;

    setUpAll(() {
      registerFallbackValue(
        const TestDelayParams(proxyName: 'P', testUrl: 'U', timeout: 0),
      );
      registerFallbackValue(
        const ChangeProxyParams(groupName: 'G', proxyName: 'P'),
      );
    });

    setUp(() async {
      core = _MockCore();
      await mockPreferences();
      when(() => core.testDelay(any())).thenAnswer(
        (invocation) async => Delay(
          name:
              (invocation.positionalArguments[0] as TestDelayParams).proxyName,
          url: 'https://example.com',
          value: 42,
        ),
      );
      when(
        () => core.changeProxy(any()),
      ).thenAnswer((_) async => const ChangeProxyResult(changed: true));
      when(core.resetConnections).thenAnswer((_) async => true);
      when(core.closeConnections).thenAnswer((_) async => true);
    });

    ProviderContainer buildContainer() {
      final container = ProviderContainer(
        overrides: [
          coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
          xboardProvider.overrideWith(_FakeXboard.new),
          groupsProvider.overrideWithValue(_groups),
          selectedMapProvider.overrideWithValue(const {}),
          delayDataSourceProvider.overrideWithValue(const {
            'https://example.com': {'US 01': 100},
          }),
          profilesProvider.overrideWith(
            () => TestProfiles([
              const Profile(id: 1, autoUpdateDuration: Duration.zero),
            ]),
          ),
          currentProfileIdProvider.overrideWithBuild((_, _) => 1),
        ],
      );
      addTearDown(container.dispose);
      container.read(runTimeProvider.notifier).value = 1;
      container.read(coreStatusProvider.notifier).value = CoreStatus.connected;
      return container;
    }

    test('AI pick switches to global, GLOBAL/main pinned to node', () async {
      final container = buildContainer();
      final result = await container
          .read(scenePickProvider.notifier)
          .apply(OverseasScenario.ai);
      expect(result.phase, ScenePickPhase.done);
      expect(container.read(patchClashConfigProvider).mode, Mode.global);
      final selected = container.read(currentProfileProvider)!.selectedMap;
      expect(selected['GLOBAL'], 'US 01');
      expect(selected['BestHubs'], 'US 01');
      expect(selected['AI应用'], 'US 01');

      final back = await container
          .read(scenePickProvider.notifier)
          .apply(OverseasScenario.general);
      expect(back.phase, ScenePickPhase.done);
      expect(container.read(patchClashConfigProvider).mode, Mode.rule);
    });
  });
}
