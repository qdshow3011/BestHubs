import 'dart:async';

import 'package:shtong/common/common.dart';
import 'package:shtong/enum/enum.dart';
import 'package:shtong/features/quick_connect/auto_connect.dart';
import 'package:shtong/features/quick_connect/scenario.dart';
import 'package:shtong/features/quick_connect/logic.dart';
import 'package:shtong/features/quick_connect/scene_availability.dart';
import 'package:shtong/features/quick_connect/scene_pick.dart';
import 'package:shtong/features/quick_connect/state.dart';
import 'package:shtong/features/xboard/state.dart';
import 'package:shtong/features/xboard/view.dart';
import 'package:shtong/providers/providers.dart';
import 'package:shtong/ui/icons/icons.dart';
import 'package:shtong/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'stats_logic.dart';

/// Cold-start routing (v0.2.25, BestHubs):
/// - not registered / not logged in: the startup home IS the
///   register/login page;
/// - registered history account: auto-login from the persisted
///   session, then the startup function page (scene selection,
///   node list, connection start); confirming there enters home.
/// No signing terms are shown on any startup page (user ruling
/// 2026-12-27); the full text stays viewable from the tools page.
/// Other flavors keep the previous gate (login pushed over home).
class StartupGate extends ConsumerStatefulWidget {
  const StartupGate({super.key, required this.child});

  static var enabled = true;

  final Widget child;

  @override
  ConsumerState<StartupGate> createState() => _StartupGateState();
}

enum _StartupPhase { loading, auth, function, done }

class _StartupGateState extends ConsumerState<StartupGate> {
  var _handled = false;
  var _open = false;
  var _phase = _StartupPhase.loading;

  @override
  void initState() {
    super.initState();
    if (StartupGate.enabled) unawaited(_check());
  }

  Future<void> _check() async {
    final notifier = ref.read(xboardProvider.notifier);
    await notifier.init().catchError((Object _) {});
    if (!mounted || _handled) return;
    final state = ref.read(xboardProvider);
    if (state.authed) {
      await notifier.syncAccount().catchError((Object _) {});
      if (!mounted || _handled) return;
    }
    _handled = true;
    if (!isPureVpnFlavor) {
      final gate = startupGateOf(
        initialized: ref.read(xboardProvider).initialized,
        authed: ref.read(xboardProvider).authed,
      );
      if (gate == StartupGateKind.login) await _openLogin();
      return;
    }
    setState(() {
      _phase = ref.read(xboardProvider).authed
          ? _StartupPhase.function
          : _StartupPhase.auth;
    });
  }

  Future<void> _openLogin() async {
    if (_open || !mounted) return;
    _open = true;
    await pushNestedPage<void>(context, const XboardView());
    _open = false;
  }

  @override
  Widget build(BuildContext context) {
    if (!isPureVpnFlavor || !StartupGate.enabled) return widget.child;
    return switch (_phase) {
      _StartupPhase.loading => Scaffold(
        title: 'BestHubs',
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 16,
            children: [
              Text(
                'BestHubs',
                style: AppTextStyle.title1.of(context, emphasized: true),
              ),
              const ActivityIndicator(size: 24),
            ],
          ),
        ),
      ),
      _StartupPhase.auth => XboardView(
        onAuthed: () {
          if (mounted) setState(() => _phase = _StartupPhase.function);
        },
      ),
      _StartupPhase.function => _StartupFunctionPage(
        onEnter: () {
          if (mounted) setState(() => _phase = _StartupPhase.done);
        },
      ),
      _StartupPhase.done => widget.child,
    };
  }
}

/// Startup function page: scene selection, the account node list
/// and the connection start; confirming enters the app home.
/// Shown once per cold start after auto-login / login / register.
/// Nodes come from the panel list before connection (unknown, not
/// greyed) and from the subscription groups once connected, when
/// the through-node scene sweep sorts available first and greys
/// unavailable. No signing terms on this page.
class _StartupFunctionPage extends ConsumerStatefulWidget {
  const _StartupFunctionPage({required this.onEnter});

  final VoidCallback onEnter;

  @override
  ConsumerState<_StartupFunctionPage> createState() =>
      _StartupFunctionPageState();
}

class _StartupFunctionPageState extends ConsumerState<_StartupFunctionPage> {
  @override
  void initState() {
    super.initState();
    unawaited(ref.read(overseasScenarioProvider.notifier).ensureLoaded());
    ref.listenManual(coreStatusProvider, (_, next) {
      if (next == CoreStatus.connected) {
        unawaited(ref.read(proxiesActionProvider.notifier).updateGroups());
        unawaited(
          ref
              .read(sceneAvailabilityProvider.notifier)
              .sweep(ref.read(overseasScenarioProvider).canonical),
        );
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (ref.read(coreStatusProvider) == CoreStatus.connected) {
        unawaited(
          ref
              .read(sceneAvailabilityProvider.notifier)
              .sweep(ref.read(overseasScenarioProvider).canonical),
        );
      }
    });
  }

  String _sceneLabel(OverseasScenario scenario) {
    final l10n = context.appLocalizations;
    return switch (scenario.canonical) {
      OverseasScenario.general => l10n.sceneGeneral,
      OverseasScenario.work => l10n.sceneOfficeSocial,
      _ => l10n.overseasScenarioAi,
    };
  }

  void _setRunning(bool value) {
    if (value) {
      ref.read(autoConnectProvider.notifier).markManualConnect();
      ref.read(scenePickProvider.notifier).syncFocusSelection();
    } else {
      ref.read(autoConnectProvider.notifier).markManualDisconnect();
    }
    final act = homeConnectAction(isAndroid: system.isAndroid, value: value);
    if (act.enableVpnSetting) {
      ref
          .read(vpnSettingProvider.notifier)
          .update((state) => state.copyWith(enable: true));
    }
    unawaited(
      ref
          .read(setupActionProvider.notifier)
          .setRunning(value)
          .then<void>((_) {}, onError: (Object _) {}),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.appLocalizations;
    final scenario = ref.watch(overseasScenarioProvider).canonical;
    final pick = ref.watch(scenePickProvider);
    final running = ref.watch(isStartProvider);
    final coreStatus = ref.watch(coreStatusProvider);
    final email = ref.watch(xboardProvider.select((state) => state.email));
    final xboard = ref.watch(xboardProvider);
    final delayMap = ref.watch(delayDataSourceProvider);
    final catalog = buildNodeCatalog(
      groups: ref.watch(groupsProvider),
      selectedMap: ref.watch(selectedMapProvider),
      panelNodes: xboard.servers,
      delays: {for (final byName in delayMap.values) ...byName},
      marks: ref.watch(proxyMarksProvider),
    );
    final availability = ref.watch(sceneAvailabilityProvider);
    final inSubscription = [
      for (final node in catalog)
        if (node.inSubscription) node,
    ];
    // Before the core loads subscription groups, the panel list is
    // the node list: show it instead of an empty page.
    final nodes = sortNodesForScene(
      inSubscription.isNotEmpty ? inSubscription : catalog,
      scenario,
      availability,
    );
    final connected = running && coreStatus == CoreStatus.connected;
    return Scaffold(
      title: 'BestHubs',
      body: ListView(
        padding: context.listInsets.page().copyWith(
          top: context.sectionsTopPadding,
          bottom: 20 + context.bottomInset,
        ),
        children: [
          generateSection(
            title: localizeZh('启动'),
            items: [
              DecorationListItem(
                leading: const GlyphIcon(AppGlyphs.account),
                title: Text(
                  email.isEmpty
                      ? localizeZh('已自动登录')
                      : localizeZh('已自动登录：$email'),
                ),
                subtitle: Text(localizeZh('选择场景并启动连接，确定后进入首页。')),
              ),
            ],
          ),
          generateSection(
            title: l10n.homeScenePick,
            footer: localizeZh('点场景即启动连接并经节点探测优选；AI应用只保留能连通美国顶级大模型服务的节点。'),
            items: [
              for (final item in sceneChoices)
                DecorationListItem(
                  leading: GlyphIcon(
                    item == scenario ? AppGlyphs.checkCircle : AppGlyphs.target,
                    color: item == scenario
                        ? context.colorScheme.primary
                        : null,
                  ),
                  title: Text(_sceneLabel(item)),
                  subtitle: item == scenario && pick.verifying
                      ? Text(l10n.sceneVerifying)
                      : item == scenario && pick.phase == ScenePickPhase.failed
                      ? Text(pick.detail ?? localizeZh('优选失败，请重试或手工选节点。'))
                      : item == scenario && pick.nodeName != null
                      ? Text(pick.nodeName!)
                      : null,
                  isSelected: item == scenario,
                  onPressed: () => unawaited(
                    ref.read(scenePickProvider.notifier).apply(item),
                  ),
                ),
            ],
          ),
          generateSection(
            items: [
              ListItem.toggle(
                leading: const GlyphIcon(AppGlyphs.vpn),
                title: Text(
                  connected ? l10n.homeConnected : l10n.homeNotConnected,
                ),
                subtitle: Text(localizeZh('连接启动开关')),
                value: running,
                onChanged: _setRunning,
              ),
            ],
          ),
          generateSection(
            title: l10n.homeAllNodes,
            footer: localizeZh(
              availability.sweeping
                  ? '正在经节点探测当前场景目标…'
                  : connected
                  ? '可用节点按经节点探测场景目标的延迟排序，不可用节点置灰不可选（探测结果缓存30分钟）。'
                  : '未连接：先显示账号节点，点场景或打开连接后经节点探测排序。',
            ),
            items: [
              if (nodes.isEmpty)
                DecorationListItem(
                  title: Text(localizeZh('暂无节点，正在同步账号…')),
                  onPressed: () => unawaited(
                    ref.read(xboardProvider.notifier).syncAccount(),
                  ),
                ),
              for (final node in nodes.take(120))
                _nodeRow(node, scenario, availability),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: SizedBox(
              height: 52,
              child: FilledButton(
                style: ButtonStyle.from(shape: AppShape.all(20)),
                onPressed: widget.onEnter,
                child: Text(localizeZh('确定，进入首页')),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _nodeRow(
    CatalogNode node,
    OverseasScenario scenario,
    SceneAvailabilityState availability,
  ) {
    final verdict = availability.verdictFor(node, scenario);
    final unavailable = verdict.availability == SceneAvailability.unavailable;
    return DecorationListItem(
      leading: GlyphIcon(
        unavailable ? AppGlyphs.block : AppGlyphs.status,
        color: unavailable ? context.colorScheme.onSurfaceVariant : null,
      ),
      title: Text(
        node.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: unavailable
            ? TextStyle(color: context.colorScheme.onSurfaceVariant)
            : null,
      ),
      subtitle: Text(
        [
          if (node.region.isNotEmpty) node.regionLabel,
          if (unavailable)
            localizeZh(
              verdict.reason == 'region'
                  ? '该场景不可用（地区排除）'
                  : verdict.reason == 'maintenance'
                  ? '该场景不可用（维护中）'
                  : '该场景不可用（探测未连通）',
            )
          else if (verdict.availability == SceneAvailability.available)
            localizeZh('场景可用 · 探测 ${verdict.probeDelayMs} ms')
          else
            localizeZh('场景未检测'),
        ].join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onPressed: unavailable
          ? null
          : () {
              ref.read(autoConnectProvider.notifier).markManual(node.name);
              unawaited(
                ref
                    .read(scenePickProvider.notifier)
                    .applyManual(scenario, node.name),
              );
            },
    );
  }
}
