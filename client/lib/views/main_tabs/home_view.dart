import 'dart:async';

import 'package:shtong/common/common.dart';
import 'package:shtong/enum/enum.dart';
import 'package:shtong/features/form/form.dart';
import 'package:shtong/features/quick_connect/auto_connect.dart';
import 'package:shtong/features/quick_connect/logic.dart';
import 'package:shtong/features/quick_connect/node_edit_view.dart';
import 'package:shtong/features/quick_connect/scenario.dart';
import 'package:shtong/features/quick_connect/scene_availability.dart';
import 'package:shtong/features/quick_connect/scene_pick.dart';
import 'package:shtong/features/quick_connect/state.dart';
import 'package:shtong/features/xboard/balance_view.dart';
import 'package:shtong/features/xboard/models.dart';
import 'package:shtong/features/xboard/scheme4.dart';
import 'package:shtong/features/xboard/state.dart';
import 'package:shtong/models/models.dart';
import 'package:shtong/pages/scan.dart';
import 'package:shtong/providers/providers.dart';
import 'package:shtong/ui/icons/icons.dart';
import 'package:shtong/views/dashboard/widgets/scene_pick.dart';
import 'package:shtong/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 联网 page (Shadowrocket-style): one top card with node connect, routing
/// rule, scene pick and connectivity test, then every node in one flat
/// list (no region grouping or folding), exactly one checked. The
/// routing rule （智能分流 / 全局代理 / 直连） is the core mode itself,
/// independent of the scene; blocks are focusable in visual order.
/// 方案十一 1.7: connectivity results render as one paragraph —
/// fragments joined with规范标点 (full-width for Chinese, half-width
/// inside English/numbers), one final full stop, no doubled marks.
String homeConnectivityParagraph(
  List<String> fragments, {
  bool chinese = true,
}) {
  final cleaned = [
    for (final fragment in fragments)
      if (fragment.trim().isNotEmpty)
        fragment.trim().replaceAll(RegExp(r'[。；;，,、]+$'), ''),
  ];
  if (cleaned.isEmpty) return '';
  if (chinese) return '${cleaned.join('；')}。';
  return '${cleaned.join('; ')}.';
}

/// Connectivity-test verdict (v0.2.33): [measured] counts delay
/// results actually recorded, [hasNodes] whether any leaf node was
/// loaded. Zero measured with no nodes means the subscription never
/// landed (the v0.2.32 template duplicate-key outage); zero measured
/// with nodes means the core refused every probe. Neither may claim
/// "已测试全部节点".
({String text, bool ok}) connectivityVerdict({
  required int measured,
  required bool hasNodes,
  bool authed = true,
  bool? networkOk,
}) {
  final verdict = probeVerdict(
    measured: measured,
    hasNodes: hasNodes,
    authed: authed,
    networkOk: networkOk,
  );
  return (text: localizeZh(verdict.text), ok: verdict.ok);
}

class HomeView extends ConsumerStatefulWidget {
  const HomeView({super.key});

  @override
  ConsumerState<HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends ConsumerState<HomeView> {
  late final ScrollController _scrollController;
  final _nodeKeys = <String, GlobalKey>{};
  var _nodeQuery = '';
  var _testing = false;
  var _testGeneration = 0;
  String? _testStep;
  var _testResults = <({String text, bool ok})>[];
  var _firstConnectReported = false;

  @override
  void initState() {
    super.initState();
    _scrollController = sheetScrollController(context);
    // Scene availability sweep (v0.2.24): probe through nodes when
    // the scene changes or the connection comes up; the notifier
    // itself refuses while the core is not connected.
    ref.listenManual(overseasScenarioProvider, (_, next) {
      unawaited(
        ref.read(sceneAvailabilityProvider.notifier).sweep(next.canonical),
      );
    });
    ref.listenManual(coreStatusProvider, (_, next) {
      if (next == CoreStatus.connected) {
        unawaited(
          ref
              .read(sceneAvailabilityProvider.notifier)
              .sweep(ref.read(overseasScenarioProvider).canonical),
        );
        _reportFirstConnect();
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        ref
            .read(sceneAvailabilityProvider.notifier)
            .sweep(ref.read(overseasScenarioProvider).canonical),
      );
    });
  }

  /// First successful connection in this session reports once;
  /// the server grants the invite-register segment idempotently.
  void _reportFirstConnect() {
    if (_firstConnectReported) return;
    _firstConnectReported = true;
    unawaited(
      ref
          .read(xboardProvider.notifier)
          .rewardFirstConnect()
          .catchError((Object _) => <String, Object?>{}),
    );
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  /// 方案八第6项： when the focus jumps (scene/routing auto pick or a
  /// manual tap elsewhere), scroll the node list to it and let the
  /// checked row show where it landed.
  void _scrollToNode(String name) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final keyContext = _nodeKeys[name]?.currentContext;
      if (keyContext != null) {
        unawaited(
          Scrollable.ensureVisible(
            keyContext,
            alignment: 0.35,
            duration: const Duration(milliseconds: 300),
          ),
        );
        return;
      }
      // The row is beyond the built window: jump near it by index,
      // then ensureVisible once it exists.
      final index = _visibleNodeNames.indexOf(name);
      if (index < 0 || !_scrollController.hasClients) return;
      final target = (index * 57.0).clamp(
        0.0,
        _scrollController.position.maxScrollExtent,
      );
      _scrollController.jumpTo(target);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final retryContext = _nodeKeys[name]?.currentContext;
        if (retryContext != null) {
          unawaited(
            Scrollable.ensureVisible(
              retryContext,
              alignment: 0.35,
              duration: const Duration(milliseconds: 300),
            ),
          );
        }
      });
    });
  }

  var _visibleNodeNames = <String>[];

  void _setRunning(bool value) {
    // 方案十二第6项： a manual disconnect is never auto-reconnected;
    // a manual connect clears that suppression.
    if (value) {
      ref.read(autoConnectProvider.notifier).markManualConnect();
    } else {
      ref.read(autoConnectProvider.notifier).markManualDisconnect();
    }
    if (value) {
      // 方案八第4项： starting reads the focused node.
      ref.read(scenePickProvider.notifier).syncFocusSelection();
    }
    final act = homeConnectAction(isAndroid: system.isAndroid, value: value);
    if (act.enableVpnSetting) {
      ref
          .read(vpnSettingProvider.notifier)
          .update((state) => state.copyWith(enable: true));
    }
    // The restart lifecycle already banners its own failure.
    final lifecycleReports =
        value && ref.read(coreStatusProvider) == CoreStatus.disconnected;
    unawaited(
      ref
          .read(setupActionProvider.notifier)
          .setRunning(value)
          .then<void>(
            (_) {},
            onError: (Object error) {
              if (mounted && !lifecycleReports) {
                dialogs.showBanner(error.toString(), level: BannerLevel.error);
              }
            },
          ),
    );
  }

  /// Stepwise test of the selected node only: connectivity/delay, then
  /// a real overseas domain through it, each result shown as it lands.
  /// The old version delay-tested every proxy in every group behind a
  /// lone ellipsis (minutes, no verdict) and silently disabled the row
  /// when no groups had loaded, so a tap looked like nothing happened.
  Future<void> _connectivityTest(String? nodeName) async {
    if (_testing) return;
    try {
      await ref
          .read(coreActionProvider.notifier)
          .withProbeCore(() => _connectivityTestInner(nodeName));
    } catch (error) {
      if (mounted) {
        setState(() {
          _testing = false;
          _testStep = null;
          _testResults = [(text: localizeZh('探活核心未启动，未测成：$error'), ok: false)];
        });
      }
    }
  }

  Future<void> _connectivityTestInner(String? nodeName) async {
    final l10n = context.appLocalizations;
    // No selected node still measures every node (v0.2.29): the press
    // always refreshes all delays and the sort order; only the
    // selected-node probes below are skipped.
    final hasNode = nodeName != null && nodeName.isNotEmpty;
    final generation = ++_testGeneration;
    bool stale() => generation != _testGeneration || !mounted;
    setState(() {
      _testing = true;
      _testResults = [];
      _testStep = '1/2 ${l10n.homeConnectivityStepNode}';
    });
    // Every press measures every node and the list re-orders by the
    // fresh delays, shortest first (v0.2.28). It runs alongside the
    // selected-node probes and is awaited before the verdict, so the
    // test is not "done" while node delays are still stale. With the
    // core down each probe errors without stamping, so no fake
    // timeouts land on the list.
    // No groups loaded (cold start, or a subscription import that
    // failed server-side) used to measure zero nodes and report
    // a no-delay-data verdict. Resync the account once and reload groups
    // before judging (v0.2.33); never starts the VPN by itself.
    if (ref.read(groupsProvider).isEmpty) {
      setState(() => _testStep = localizeZh('正在刷新订阅…'));
      try {
        await ref.read(xboardProvider.notifier).syncAccount();
      } catch (_) {}
      if (stale()) return;
      await ref.read(proxiesActionProvider.notifier).updateGroups();
      if (stale()) return;
      setState(() {
        _testStep = '1/2 ${l10n.homeConnectivityStepNode}';
      });
    }
    final authed = ref.read(xboardProvider).authed;
    final hasAnyNode = ref
        .read(groupsProvider)
        .any((group) => group.all.isNotEmpty);
    if (probeGate(authed: authed, hasNodes: hasAnyNode) != ProbeGate.run) {
      setState(() {
        _testing = false;
        _testStep = null;
        _testResults = [
          connectivityVerdict(
            measured: 0,
            hasNodes: hasAnyNode,
            authed: authed,
          ),
        ];
      });
      return;
    }
    final allNodesTest = ref
        .read(proxiesActionProvider.notifier)
        .testAllNodes()
        .catchError((Object _) => 0);
    final probe = ref.read(proxiesActionProvider.notifier).probeProxy;
    if (hasNode) {
      await probe(
        proxyName: nodeName,
        testUrl: defaultTestUrl,
        timeout: const Duration(seconds: 5),
      );
      if (stale()) return;
      // No per-node delay line is shown any more (v0.2.30); the
      // completion note below is the whole verdict.
      setState(() {
        _testStep = '2/2 ${l10n.homeConnectivityStepOverseas}';
      });
      await probe(
        proxyName: nodeName,
        testUrl: 'https://www.google.com',
        timeout: const Duration(seconds: 5),
      );
      if (stale()) return;
    }
    setState(() => _testStep = localizeZh('正在测试全部节点延迟…'));
    final testedCount = await allNodesTest;
    if (stale()) return;
    setState(() => _testStep = localizeZh('正在检测当前场景可用节点…'));
    await ref
        .read(sceneAvailabilityProvider.notifier)
        .sweep(
          ref.read(overseasScenarioProvider).canonical,
          force: true,
          manual: true,
        )
        .catchError((Object _) {});
    if (stale()) return;
    bool? networkOk;
    if (testedCount == 0) {
      try {
        await ref.read(xboardProvider.notifier).syncAccount();
        networkOk = true;
      } catch (_) {
        networkOk = false;
      }
      if (stale()) return;
    }
    setState(() {
      _testing = false;
      _testStep = null;
      _testResults = [
        connectivityVerdict(
          measured: testedCount,
          hasNodes: ref
              .read(groupsProvider)
              .any((group) => group.all.isNotEmpty),
          authed: ref.read(xboardProvider).authed,
          networkOk: networkOk,
        ),
      ];
    });
  }

  void _cancelConnectivityTest() {
    if (!_testing) return;
    _testGeneration++;
    ref.read(sceneAvailabilityProvider.notifier).cancelSweep();
    ref.read(proxiesActionProvider.notifier).cancelDelayTests();
    setState(() {
      _testing = false;
      _testStep = null;
      _testResults = [
        ..._testResults,
        (text: context.appLocalizations.homeConnectivityCancelled, ok: false),
      ];
    });
  }

  /// 路由规则： 智能分流 (rule, domestic direct and overseas proxied),
  /// 全局代理 (global, everything through the selected node) or 直连
  /// (direct, nothing proxied). changeMode writes the persisted patch
  /// config and pushes it to the running core, so a switch applies at
  /// once and survives a restart.
  void _openRoutingRule(Mode current) {
    unawaited(
      showNestedSheet<void>(
        context,
        builder: (sheetContext) => ListView(
          shrinkWrap: true,
          padding: context.listInsets.page().copyWith(top: 12, bottom: 20),
          children: [
            generateSection(
              title: context.appLocalizations.homeRoutingRule,
              items: [
                for (final mode in Mode.values)
                  DecorationListItem(
                    leading: GlyphIcon(
                      mode == current ? AppGlyphs.checkCircle : AppGlyphs.rules,
                      color: mode == current
                          ? context.colorScheme.primary
                          : null,
                    ),
                    title: Text(mode.label),
                    subtitle: Text(mode.description),
                    isSelected: mode == current,
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      if (mode != current) {
                        ref.read(setupActionProvider.notifier).changeMode(mode);
                        // 方案八第6项： the routing rule names the
                        // same focused node as everywhere else.
                        ref
                            .read(scenePickProvider.notifier)
                            .syncFocusSelection();
                      }
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Scene panel (v0.2.41): tapping the blank area below the card
  /// hides the panel. The tap area is a plain GestureDetector, so
  /// scrolling the list never dismisses, and closing mid-test
  /// leaves the verification running in the background — the
  /// result and the picked node are kept for the next open.
  /// First open carries one hint line, shown once.
  void _openScenePick() {
    unawaited(
      showNestedSheet<void>(
        context,
        builder: (sheetContext) => ListView(
          shrinkWrap: true,
          padding: context.listInsets.page().copyWith(top: 12, bottom: 20),
          children: [
            const ScenePickCard(),
            const _ScenePickFirstHint(),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(sheetContext).pop(),
              child: const SizedBox(height: 260, width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }

  String _scenarioLabel(OverseasScenario scenario) {
    final l10n = context.appLocalizations;
    return switch (scenario.canonical) {
      OverseasScenario.general => l10n.sceneGeneral,
      OverseasScenario.work => l10n.sceneOfficeSocial,
      _ => l10n.overseasScenarioAi,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.appLocalizations;
    final running = ref.watch(isStartProvider);
    final runTime = ref.watch(runTimeProvider);
    final mode = ref.watch(
      patchClashConfigProvider.select((state) => state.mode),
    );
    final groups = ref.watch(groupsProvider);
    final selectedMap = ref.watch(selectedMapProvider);
    final selection = currentSelectionOf(
      mode: mode,
      groups: groups,
      selectedMap: selectedMap,
    );
    final traffic = ref.watch(
      trafficsProvider.select((state) => state.list.safeLast(const Traffic())),
    );
    final scenario = ref.watch(overseasScenarioProvider).canonical;
    // Scheme 5 section 15: the connect row names the current scene's
    // node, so a scene pick that lands a new node shows here at once
    // (the group selection updates before the core switch debounces).
    // Global routing names the GLOBAL selection instead, which is what
    // actually carries the traffic then.
    final sceneGroup = scenarioGroupFor(
      groups,
      scenario,
      app: ref.watch(aiAppProvider),
    );
    final sceneNode = sceneGroup?.getCurrentSelectedName(
      selectedMap[sceneGroup.name] ?? '',
    );
    // 方案八第4项： one focused node for the whole system. The focus
    // wins whenever it still exists; group selections only seed it
    // before the first pick.
    final focused = ref.watch(focusedNodeProvider);
    final focusExists =
        focused != null &&
        groups.any((group) => group.all.any((proxy) => proxy.name == focused));
    final nodeName = focusExists
        ? focused
        : mode == Mode.global
        ? selection?.node
        : (sceneNode == null || sceneNode.isEmpty
              ? selection?.node
              : sceneNode);
    ref.listen(focusedNodeProvider, (previous, next) {
      if (next != null && next != previous) {
        _scrollToNode(next);
      }
    });
    final scenePick = ref.watch(scenePickProvider);
    final connection = homeConnectionStateOf(
      isStart: running,
      coreStatus: ref.watch(coreStatusProvider),
    );
    final stopReason = ref.watch(coreStopReasonProvider);
    final status = switch (connection) {
      HomeConnectionState.connected => [
        l10n.homeConnected,
        if (mode == Mode.direct) l10n.modeDirectConnection,
        if (runTime != null) getTimeText(runTime),
        '↑ ${traffic.up.traffic.show}/s ↓ ${traffic.down.traffic.show}/s',
      ].join(' · '),
      HomeConnectionState.connecting => l10n.connecting,
      HomeConnectionState.disconnected =>
        stopReason == null || stopReason.isEmpty
            ? l10n.homeNotConnected
            : '${l10n.homeNotConnected} · $stopReason',
    };
    final accountStrip = _accountStrip(context);
    return Scaffold(
      title: l10n.appDisplayTitle,
      iconActions: [
        IconButtonData(
          glyph: AppGlyphs.qrCode,
          tooltip: l10n.qrcode,
          onPressed: () =>
              unawaited(BaseNavigator.push(context, const ScanPage())),
        ),
      ],
      body: FocusTraversalGroup(
        policy: OrderedTraversalPolicy(),
        child: Shortcuts(
          shortcuts: const {
            SingleActivator(LogicalKeyboardKey.arrowDown):
                DirectionalFocusIntent(TraversalDirection.down),
            SingleActivator(LogicalKeyboardKey.arrowUp): DirectionalFocusIntent(
              TraversalDirection.up,
            ),
            SingleActivator(LogicalKeyboardKey.arrowLeft):
                DirectionalFocusIntent(TraversalDirection.left),
            SingleActivator(LogicalKeyboardKey.arrowRight):
                DirectionalFocusIntent(TraversalDirection.right),
            SingleActivator(LogicalKeyboardKey.tab): NextFocusIntent(),
            SingleActivator(LogicalKeyboardKey.tab, shift: true):
                PreviousFocusIntent(),
          },
          child: ListView(
            controller: _scrollController,
            padding: context.listInsets.page().copyWith(
              top: context.sectionsTopPadding,
              bottom: 20 + context.bottomInset,
            ),
            children: [
              HomeFocusBlock(
                order: 1,
                onActivate: () =>
                    _setRunning(connection == HomeConnectionState.disconnected),
                // Scheme 5 section 9: the top block's text runs one
                // size smaller than the node list below it.
                child: ListTextScope(
                  scale: ListTextScale.compact,
                  child: generateSection(
                    items: [
                      ListItem.toggle(
                        leading: const GlyphIcon(AppGlyphs.vpn),
                        // 方案八第4项： the first row is connection
                        // state only — 未连接 with no node stored in
                        // it; the node, timer and rates appear once
                        // connected.
                        title: EmojiText(
                          switch (connection) {
                            HomeConnectionState.connected =>
                              mode == Mode.direct
                                  ? l10n.modeDirectConnection
                                  : nodeName ?? l10n.homeConnected,
                            HomeConnectionState.connecting => l10n.connecting,
                            HomeConnectionState.disconnected =>
                              l10n.homeNotConnected,
                          },
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          connection == HomeConnectionState.disconnected &&
                                  (stopReason == null || stopReason.isEmpty)
                              ? localizeZh('选好节点后点按开关连接')
                              : status,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        value: connection != HomeConnectionState.disconnected,
                        onChanged: _setRunning,
                      ),
                      DecorationListItem(
                        leading: const GlyphIcon(AppGlyphs.rules),
                        title: Text(l10n.homeRoutingRule),
                        subtitle: Text(
                          mode == Mode.direct
                              ? '${mode.label} · ${mode.description}'
                              : mode.label,
                        ),
                        trailing: const GlyphIcon(AppGlyphs.chevronForward),
                        onPressed: () => _openRoutingRule(mode),
                      ),
                      DecorationListItem(
                        leading: const GlyphIcon(AppGlyphs.target),
                        title: Text(l10n.homeScenePick),
                        subtitle: Text(
                          scenePick.verifying
                              ? '${_scenarioLabel(scenario)} · '
                                    '${l10n.sceneVerifying}'
                              : scenePick.phase == ScenePickPhase.failed
                              ? '${_scenarioLabel(scenario)} · '
                                    '${l10n.homeScenePickFailedKeepNode}'
                              : nodeName == null
                              ? _scenarioLabel(scenario)
                              : '${_scenarioLabel(scenario)} · $nodeName',
                        ),
                        trailing: const GlyphIcon(AppGlyphs.chevronForward),
                        onPressed: _openScenePick,
                      ),
                      DecorationListItem(
                        leading: const GlyphIcon(AppGlyphs.bolt),
                        title: Text(l10n.homeConnectivityTest),
                        subtitle: Text(
                          _testing
                              ? homeConnectivityParagraph(
                                  ['${l10n.homeConnectivityTesting}：$_testStep'],
                                  chinese:
                                      Localizations.localeOf(
                                        context,
                                      ).languageCode ==
                                      'zh',
                                )
                              : l10n.actionDelayTest,
                        ),
                        trailing: _testing
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                spacing: 8,
                                children: [
                                  const ActivityIndicator(size: 16),
                                  Text(
                                    l10n.homeConnectivityCancel,
                                    style: AppTextStyle.subheadline.of(context),
                                  ),
                                ],
                              )
                            : null,
                        onPressed: _testing
                            ? _cancelConnectivityTest
                            : () => unawaited(_connectivityTest(nodeName)),
                      ),
                      if (_testResults.isNotEmpty)
                        DecorationListItem(
                          leading: GlyphIcon(
                            _testResults.every((result) => result.ok)
                                ? AppGlyphs.checkCircle
                                : AppGlyphs.warning,
                            color: _testResults.every((result) => result.ok)
                                ? context.colorScheme.primary
                                : context.colorScheme.error,
                          ),
                          // One paragraph, wraps naturally, never
                          // truncated or shrunk to fit one line.
                          title: Text(
                            homeConnectivityParagraph(
                              [for (final result in _testResults) result.text],
                              chinese:
                                  Localizations.localeOf(
                                    context,
                                  ).languageCode ==
                                  'zh',
                            ),
                            style: AppTextStyle.caption1
                                .of(context)
                                .copyWith(
                                  color:
                                      _testResults.every((result) => result.ok)
                                      ? null
                                      : context.colorScheme.error,
                                ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (accountStrip != null)
                HomeFocusBlock(order: 2, child: accountStrip),
              HomeFocusBlock(
                order: 3,
                child: _nodeSection(context, selection?.node),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Only trial / insufficient / banned accounts get a banner row,
  /// with trial remainder and a recharge entry; null when hidden so
  /// no invisible focus stop is left behind.
  Widget? _accountStrip(BuildContext context) {
    final l10n = context.appLocalizations;
    final state = ref.watch(xboardProvider);
    if (!state.authed) return null;
    final status = state.accountStatus;
    if (status == 'active' || status.isEmpty) return null;
    final trial = state.trial;
    final days = state.aiLocked ? trial?.daysLeft() : null;
    final title = switch (status) {
      'trial' => localizeZh(
        isPureVpnFlavor
            ? '免费试用中 · 试用流量用完或到期后充值继续使用'
            : '免费试用中 · 试用期仅 VPN，充值后开通 AI',
      ),
      'banned' => l10n.accountStatusBanned,
      _ => l10n.accountStatusInsufficient,
    };
    final subtitle = [
      if (state.balanceCents != null)
        '${l10n.xboardBalance} ${formatCents(state.balanceCents!)}',
      if (state.aiLocked && trial != null && trial.trafficTotalBytes > 0)
        '${localizeZh('试用流量剩余 ')}${formatBytes(trial.remainingBytes)} / ${formatBytes(trial.trafficTotalBytes)}',
      if (days != null) localizeZh('剩余 $days 天'),
    ].join(' · ');
    return generateSection(
      items: [
        DecorationListItem(
          leading: const GlyphIcon(AppGlyphs.warning),
          title: Text(title),
          subtitle: subtitle.isEmpty ? null : Text(subtitle),
          trailing: status == 'banned' ? null : Text(l10n.xboardRecharge),
          onPressed: status == 'banned'
              ? null
              : () => unawaited(
                  BaseNavigator.push(context, const XboardBalanceView()),
                ),
        ),
      ],
    );
  }

  /// All nodes (login grants every node) in one flat list, pure delay
  /// ascending (plan6 item 5), region inside the row, searchable.
  /// Exactly one node carries the check, matching the effective
  /// selection; tapping selects it for the current scene, the info
  /// button opens details.
  Widget _nodeSection(BuildContext context, String? current) {
    final l10n = context.appLocalizations;
    final scenario = ref.watch(overseasScenarioProvider).canonical;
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
    // Only nodes supporting the current scene are shown, in delay
    // order (v0.2.27): known-unsupported nodes are hidden, not
    // greyed, and switching scene re-filters against that scene's
    // verdicts. The catalog itself stays complete (panel nodes
    // missing from the subscription must not be discarded, kaisheng
    // showed only 大阪-01 in v0.2.26); hiding is by scene verdict
    // only, and unprobed nodes stay visible until a verdict lands.
    var nodes = visibleNodesForScene(catalog, scenario, availability);
    final memory = ref.watch(sceneNodeMemoryProvider).of(scenario);
    final focused = ref.watch(focusedNodeProvider);
    final checked = effectiveSelectedNodeName(
      nodes,
      preferred: focused ?? memory?.nodeName ?? current,
    );
    final query = _nodeQuery.trim();
    if (query.isNotEmpty) nodes = filterCatalog(nodes, query);
    _visibleNodeNames = [for (final node in nodes) node.name];
    return generateSection(
      title: l10n.homeAllNodes,
      items: [
        FormRow(
          title: l10n.search,
          trailing: FormRowTextField(
            hintText: localizeZh('名称 / 地区'),
            autocorrect: false,
            onChanged: (value) => setState(() => _nodeQuery = value),
          ),
        ),
        DecorationListItem(
          title: Text(
            localizeZh(
              '共 ${catalog.length} 个节点，当前场景显示 ${nodes.length} 个'
              '${catalog.length > nodes.length ? '（其余为当前场景不支持或维护中，切换场景可见）' : ''}',
            ),
            // 方案2一：注释 15pt 次级色，不与节点名抢眼。
            style: AppTextStyle.custom(
              context,
              size: 15,
              leading: 20,
            ).copyWith(color: context.colorScheme.onSurfaceVariant),
          ),
        ),
        if (availability.sweeping && availability.sweepTotal > 0)
          DecorationListItem(
            title: Text(
              localizeZh(
                '场景检测中，已检测 ${availability.sweepDone}'
                '/共 ${availability.sweepTotal} 个节点',
              ),
              style: AppTextStyle.custom(
                context,
                size: 13,
                leading: 18,
              ).copyWith(color: context.colorScheme.onSurfaceVariant),
            ),
            subtitle: LinearProgressIndicator(
              value: availability.sweepTotal == 0
                  ? null
                  : availability.sweepDone / availability.sweepTotal,
            ),
          ),
        if (xboard.billingState?.quotaExhausted ?? false)
          DecorationListItem(
            leading: const GlyphIcon(AppGlyphs.warning),
            title: Text(localizeZh('本期额度已用完，超额 ¥0.80/GB')),
          ),
        if (nodes.isEmpty)
          DecorationListItem(
            title: Text(
              query.isNotEmpty
                  ? l10n.homeNoNodes
                  : catalog.isNotEmpty
                  ? localizeZh('当前场景暂无可用节点，请切换场景或重新连接探测。')
                  : xboard.servers.isNotEmpty
                  ? localizeZh(
                      '节点数据解析异常：账号有 ${xboard.servers.length} 个节点但列表为空，请重新登录或报告问题。',
                    )
                  : l10n.homeNoNodes,
            ),
          ),
        for (final node in nodes)
          _nodeRow(
            context,
            scenario: scenario,
            node: node,
            checked: node.name == checked,
            manual: memory?.manual == true && memory?.nodeName == node.name,
            trial: xboard.aiLocked,
          ),
      ],
    );
  }

  Widget _nodeRow(
    BuildContext context, {
    required OverseasScenario scenario,
    required CatalogNode node,
    required bool checked,
    required bool manual,
    required bool trial,
  }) {
    final l10n = context.appLocalizations;
    final rate = node.rate ?? 1;
    final locked = trial && rate > 1;
    final verdict = ref
        .watch(sceneAvailabilityProvider)
        .verdictFor(node, scenario);
    // Known-unsupported nodes never reach this row (hidden by
    // visibleNodesForScene); only the trial rate lock greys a row.
    final greyed = locked;
    final delay = node.delayMs;
    final edited = ref.watch(
      nodeOverridesProvider.select((state) => state.containsKey(node.name)),
    );
    return DecorationListItem(
      key: _nodeKeys.putIfAbsent(node.name, GlobalKey.new),
      isSelected: checked,
      horizontalTitleGap: 10,
      minVerticalPadding: 6,
      minHeight: 48,
      leading: _regionBadge(context, node, checked),
      title: EmojiText(
        node.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        // 方案 1.3：节点行文字缩小一号，点击区域不变。
        style: AppTextStyle.custom(context, size: 14, leading: 19).copyWith(
          color: greyed
              ? context.colorScheme.onSurfaceVariant
              : context.colorScheme.onSurface,
        ),
      ),
      subtitle: Text(
        [
          if (node.region.isNotEmpty) node.regionLabel,
          if (node.type.isNotEmpty) node.type.toUpperCase(),
          '${formatProxyRate(rate)} ${localizeZh('倍率')}',
          if (node.online == true) localizeZh('在线'),
          if (manual) localizeZh('已手动指定'),
          if (edited) localizeZh('已本地编辑'),
          if (locked) localizeZh('充值后可用'),
          if (verdict.availability == SceneAvailability.available)
            localizeZh(
              '场景可用 · 探测 ${verdict.probeDelayMs} ms（${verdict.passedTargets}/${verdict.totalTargets} 目标连通）',
            )
          else
            localizeZh('场景未检测'),
        ].join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTextStyle.custom(
          context,
          size: 11,
          leading: 15,
        ).copyWith(color: context.colorScheme.onSurfaceVariant),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            delay == null
                ? ''
                : delay > 0
                ? '$delay ms'
                : l10n.delayFailed,
            style: AppTextStyle.custom(
              context,
              size: 11,
              leading: 15,
            ).copyWith(color: context.colorScheme.delayColor(delay)),
          ),
          const SizedBox(width: 4),
          GestureDetector(
            // 方案八第7项： ⓘ opens the node edit page.
            onTap: () => unawaited(
              BaseNavigator.push(
                context,
                NodeEditView(nodeName: node.name, nodeType: node.type),
              ),
            ),
            child: const GlyphIcon(AppGlyphs.info),
          ),
        ],
      ),
      onPressed: locked
          ? () => unawaited(
              BaseNavigator.push(context, const XboardBalanceView()),
            )
          : () {
              // 方案十二第6项： hand-picking a node cancels auto
              // selection; everything runs on this node until the
              // user restores 自动联网.
              ref.read(autoConnectProvider.notifier).markManual(node.name);
              unawaited(
                ref
                    .read(scenePickProvider.notifier)
                    .applyManual(scenario, node.name),
              );
            },
    );
  }

  /// Circular region badge sized to the two text lines beside it
  /// (subheadline 20 dp + caption1 16 dp), Shadowrocket-style; the
  /// checked node keeps its check as a corner badge on the circle.
  Widget _regionBadge(BuildContext context, CatalogNode node, bool checked) {
    final colorScheme = context.colorScheme;
    final code = regionCodeOfNode(node);
    return SizedBox(
      width: 36,
      height: 36,
      child: Stack(
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: ShapeDecoration(
              color: colorScheme.secondaryContainer,
              shape: AppShape.full.copyWith(
                side: BorderSide(
                  color: checked
                      ? colorScheme.primary
                      : const Color(0x00000000),
                  width: 2,
                ),
              ),
            ),
            child: code == null
                ? GlyphIcon(
                    AppGlyphs.proxies,
                    size: 18,
                    color: colorScheme.onSecondaryContainer,
                  )
                : Text(
                    code,
                    style: AppTextStyle.custom(
                      context,
                      size: 10,
                      leading: 12,
                      weight: FontWeight.w600,
                    ).copyWith(color: colorScheme.onSecondaryContainer),
                  ),
          ),
          if (checked)
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: 14,
                height: 14,
                alignment: Alignment.center,
                decoration: ShapeDecoration(
                  color: colorScheme.primary,
                  shape: AppShape.full,
                ),
                child: GlyphIcon(
                  AppGlyphs.check,
                  size: 9,
                  color: colorScheme.onPrimary,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// One focusable home block: touch, keyboard arrows/Tab and TV remote
/// all land here in visual order, the focused block is ringed, and
/// Enter / remote select / Space runs [onActivate]. Inner controls
/// stay reachable as the next stops after the block itself, so no
/// home area is a focus dead zone.
class HomeFocusBlock extends StatefulWidget {
  const HomeFocusBlock({
    super.key,
    required this.order,
    required this.child,
    this.onActivate,
  });

  final double order;
  final Widget child;
  final VoidCallback? onActivate;

  @override
  State<HomeFocusBlock> createState() => _HomeFocusBlockState();
}

class _HomeFocusBlockState extends State<HomeFocusBlock> {
  var _focused = false;

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || widget.onActivate == null) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.space ||
        key == LogicalKeyboardKey.gameButtonA) {
      widget.onActivate!();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return FocusTraversalOrder(
      order: NumericFocusOrder(widget.order),
      child: Focus(
        onFocusChange: (value) => setState(() => _focused = value),
        onKeyEvent: _onKey,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: ShapeDecoration(
            shape: AppShape.all(16).copyWith(
              side: BorderSide(
                color: _focused
                    ? context.colorScheme.primary
                    : const Color(0x00000000),
                width: 2,
              ),
            ),
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

/// One-time hint under the scene card: tap the blank area below
/// to hide the panel. Persisted so it shows on first open only.
class _ScenePickFirstHint extends StatefulWidget {
  const _ScenePickFirstHint();

  @override
  State<_ScenePickFirstHint> createState() => _ScenePickFirstHintState();
}

class _ScenePickFirstHintState extends State<_ScenePickFirstHint> {
  static const _seenKey = 'scene_pick_blank_hint_seen';
  var _show = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    if (prefs.getBool(_seenKey) == true) return;
    setState(() => _show = true);
    await prefs.setBool(_seenKey, true);
  }

  @override
  Widget build(BuildContext context) {
    if (!_show) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Text(
        localizeZh('点下方空白处收起'),
        style: context.listSubtitleStyle,
        textAlign: TextAlign.center,
      ),
    );
  }
}
