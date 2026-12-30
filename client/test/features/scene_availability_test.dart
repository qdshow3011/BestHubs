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
      'https://cp.cloudflare.com/generate_204',
    ]);
    expect(sceneTargetsFor(OverseasScenario.work).urls, [
      'https://www.google.com',
      'https://github.com',
      'https://cp.cloudflare.com/generate_204',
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

  test(
    'sort: available by measured delay, unknown, unavailable last (v0.2.28)',
    () {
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
        ['slow', 'fast', 'unknown', 'dead'],
      );
      expect(state.isKnownUnavailable(dead, OverseasScenario.ai), isTrue);
      expect(state.isKnownUnavailable(fast, OverseasScenario.ai), isFalse);
      expect(state.isKnownUnavailable(unknown, OverseasScenario.ai), isFalse);
    },
  );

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

  test('visible: unsupported hidden, delay order, scene switch (v0.2.27)', () {
    final now = DateTime.now();
    SceneNodeVerdict ok(int delay) => SceneNodeVerdict(
      availability: SceneAvailability.available,
      probeDelayMs: delay,
      passedTargets: 3,
      totalTargets: 3,
      checkedAt: now,
    );
    SceneNodeVerdict bad() => SceneNodeVerdict(
      availability: SceneAvailability.unavailable,
      passedTargets: 0,
      totalTargets: 3,
      checkedAt: now,
      reason: 'probe',
    );
    final nodes = [
      node('hk', region: 'HK', delayMs: 5),
      node('slow-ok', delayMs: 900),
      node('fast-ok', delayMs: 800),
      node('dead', delayMs: 10),
      node('unknown', delayMs: 20),
      node('maint', delayMs: 1),
    ];
    const maint = CatalogNode(
      name: 'maint',
      groupName: 'main',
      groupType: GroupType.Selector,
      region: 'US',
      delayMs: 1,
      maintenance: true,
    );
    final catalog = [...nodes.take(5), maint];
    final state = SceneAvailabilityState(
      verdicts: {
        'ai': {'slow-ok': ok(400), 'fast-ok': ok(100), 'dead': bad()},
        'general': {'dead': ok(30), 'hk': ok(40)},
      },
    );
    // AI: hk region-excluded, dead probe-failed and maint are hidden
    // (not greyed); available by probe delay, then unknown.
    expect(
      [
        for (final item in visibleNodesForScene(
          catalog,
          OverseasScenario.ai,
          state,
        ))
          item.name,
      ],
      ['fast-ok', 'slow-ok', 'unknown'],
    );
    // Switching scene re-shows nodes supporting the new scene;
    // maint stays hidden everywhere. Order is by the measured node
    // delay (v0.2.28 connectivity test), scene-available first:
    // hk 5ms, dead 10ms, then unknown, then the slow pair.
    expect(
      [
        for (final item in visibleNodesForScene(
          catalog,
          OverseasScenario.general,
          state,
        ))
          item.name,
      ],
      ['hk', 'dead', 'unknown', 'fast-ok', 'slow-ok'],
    );
  });

  test('visible: unprobed catalog stays shown before connect', () {
    final catalog = [node('b', delayMs: 200), node('a', delayMs: 50)];
    expect(
      [
        for (final item in visibleNodesForScene(
          catalog,
          OverseasScenario.work,
          const SceneAvailabilityState(),
        ))
          item.name,
      ],
      ['a', 'b'],
    );
  });
  test('fresh measured delay re-orders, failure last (v0.2.28)', () {
    final now = DateTime.now();
    SceneNodeVerdict ok(int probe) => SceneNodeVerdict(
      availability: SceneAvailability.available,
      probeDelayMs: probe,
      passedTargets: 3,
      totalTargets: 3,
      checkedAt: now,
    );
    // Probe order would be a(50) b(100) c(200); after testing every
    // node the measured delays are a=300, b=80, c=failed(-1).
    final nodes = [
      node('a', delayMs: 300),
      node('b', delayMs: 80),
      node('c', delayMs: -1),
      node('d'),
    ];
    final state = SceneAvailabilityState(
      verdicts: {
        'ai': {'a': ok(50), 'b': ok(100), 'c': ok(200)},
      },
    );
    expect(
      [
        for (final item in visibleNodesForScene(
          nodes,
          OverseasScenario.ai,
          state,
        ))
          item.name,
      ],
      ['b', 'a', 'c', 'd'],
    );
  });
}
