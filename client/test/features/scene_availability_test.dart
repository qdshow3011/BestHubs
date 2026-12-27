import 'package:shtong/enum/enum.dart';
import 'package:shtong/features/quick_connect/logic.dart';
import 'package:shtong/features/quick_connect/scenario.dart';
import 'package:shtong/features/quick_connect/scene_availability.dart';
import 'package:shtong/features/quick_connect/scene_verify.dart';
import 'package:flutter_test/flutter_test.dart';

CatalogNode node(String name, {String region = 'US', int? delayMs}) {
  return CatalogNode(
    name: name,
    groupName: 'main',
    groupType: GroupType.Selector,
    region: region,
    delayMs: delayMs,
  );
}

void main() {
  test('AI targets are US top-model services, 2 of 3 must pass', () {
    final targets = sceneTargetsFor(OverseasScenario.ai);
    expect(targets.urls, [
      'https://chatgpt.com',
      'https://claude.ai',
      'https://gemini.google.com',
    ]);
    expect(targets.minPass, 2);
    expect(
      evaluateSceneVerdict(delays: [120, null, 300], minPass: 2).availability,
      SceneAvailability.available,
    );
    expect(
      evaluateSceneVerdict(delays: [120, null, null], minPass: 2).availability,
      SceneAvailability.unavailable,
    );
    expect(
      evaluateSceneVerdict(delays: [null, null, null], minPass: 2).probeDelayMs,
      isNull,
    );
    expect(
      evaluateSceneVerdict(delays: [300, 120, 200], minPass: 2).probeDelayMs,
      120,
    );
  });

  test('other scenes carry their own targets', () {
    expect(sceneTargetsFor(OverseasScenario.general).urls, [
      'https://www.google.com',
    ]);
    expect(sceneTargetsFor(OverseasScenario.work).urls, [
      'https://www.google.com',
      'https://github.com',
    ]);
  });

  test('region policy greys HK/MO/CN for AI, CN for others', () {
    expect(
      regionPolicyVerdict(
        node('hk', region: 'HK'),
        OverseasScenario.ai,
      )?.availability,
      SceneAvailability.unavailable,
    );
    expect(
      regionPolicyVerdict(
        node('cn', region: 'CN'),
        OverseasScenario.general,
      )?.availability,
      SceneAvailability.unavailable,
    );
    expect(regionPolicyVerdict(node('us'), OverseasScenario.ai), isNull);
    expect(
      regionPolicyVerdict(node('hk', region: 'HK'), OverseasScenario.general),
      isNull,
    );
  });

  test('sort: available by probe delay, unknown, unavailable last', () {
    final slow = node('slow', delayMs: 50);
    final fast = node('fast', delayMs: 900);
    final unknown = node('unknown', delayMs: 10);
    final dead = node('dead', region: 'HK', delayMs: 5);
    final now = DateTime.now();
    final state = SceneAvailabilityState(
      verdicts: {
        'ai': {
          'slow': SceneNodeVerdict(
            availability: SceneAvailability.available,
            probeDelayMs: 400,
            passedTargets: 3,
            totalTargets: 3,
            checkedAt: now,
          ),
          'fast': SceneNodeVerdict(
            availability: SceneAvailability.available,
            probeDelayMs: 100,
            passedTargets: 2,
            totalTargets: 3,
            checkedAt: now,
          ),
        },
      },
    );
    final sorted = sortNodesForScene(
      [dead, unknown, slow, fast],
      OverseasScenario.ai,
      state,
    );
    expect(
      [for (final item in sorted) item.name],
      ['fast', 'slow', 'unknown', 'dead'],
    );
    expect(state.isKnownUnavailable(dead, OverseasScenario.ai), isTrue);
    expect(state.isKnownUnavailable(fast, OverseasScenario.ai), isFalse);
    expect(state.isKnownUnavailable(unknown, OverseasScenario.ai), isFalse);
  });

  test('panel node before groups load is unknown, never grey (v0.2.25)', () {
    const panelOnly = CatalogNode(name: 'jp-panel', region: 'JP');
    expect(panelOnly.inSubscription, isFalse);
    expect(regionPolicyVerdict(panelOnly, OverseasScenario.ai), isNull);
    expect(
      const SceneAvailabilityState()
          .verdictFor(panelOnly, OverseasScenario.ai)
          .availability,
      SceneAvailability.unknown,
    );
    const maintenance = CatalogNode(
      name: 'jp-maint',
      groupName: 'main',
      region: 'JP',
      maintenance: true,
    );
    expect(
      regionPolicyVerdict(maintenance, OverseasScenario.ai)?.reason,
      'maintenance',
    );
  });

  test('stale verdict falls back to unknown, never grey', () {
    final target = node('us');
    final state = SceneAvailabilityState(
      verdicts: {
        'ai': {
          'us': SceneNodeVerdict(
            availability: SceneAvailability.unavailable,
            checkedAt: DateTime.now().subtract(const Duration(minutes: 31)),
          ),
        },
      },
    );
    expect(
      state.verdictFor(target, OverseasScenario.ai).availability,
      SceneAvailability.unknown,
    );
  });
}
