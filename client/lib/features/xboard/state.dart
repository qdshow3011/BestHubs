import 'dart:async';
import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:shtong/common/common.dart';
import 'package:shtong/enum/enum.dart';
import 'package:shtong/features/quick_connect/logic.dart';
import 'package:shtong/features/quick_connect/scenario.dart';
import 'package:shtong/features/quick_connect/scene_verify.dart';
import 'package:shtong/models/models.dart';
import 'package:shtong/providers/providers.dart';
import 'package:shtong/ui/ui.dart' show BannerLevel;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'ai_web_chat.dart';
import 'ai_words.dart';
import 'api_client.dart';
import 'device_identity.dart';
import 'models.dart';
import 'scheme3.dart';
import 'scheme4.dart';
import 'scheme5.dart';

part 'generated/xboard.g.dart';

class XboardState {
  const XboardState({
    this.baseUrl = '',
    this.email = '',
    this.authed = false,
    this.subscribe,
    this.userInfo,
    this.servers = const [],
    this.serversEtag,
    this.paymentMethods = const [],
    this.rechargePricing,
    this.tickets = const [],
    this.invite,
    this.vpnUsage,
    this.vpnUsageError,
    this.vpnUsageByNode,
    this.vpnUsageByNodeError,
    this.appConfig,
    this.bootstrap,
    this.announcements = const [],
    this.devices = const [],
    this.serverGroups,
    this.aiOverview,
    this.aiKeys = const [],
    this.balanceInfo,
    this.devicesUnavailable = false,
    this.syncError,
    this.lastSyncAt,
    this.busy = false,
    this.initialized = false,
    this.accountLabel = '',
    this.loginPhase = '',
    this.groupsFetchedAt,
  });

  final String baseUrl;
  final String email;
  final bool authed;
  final XboardSubscribe? subscribe;
  final XboardUserInfo? userInfo;
  final List<XboardNode> servers;
  final String? serversEtag;
  final List<XboardPaymentMethod> paymentMethods;

  /// Pricing as last sent with payment-methods; the recharge screen
  /// reads tiers and the suggested amount from here first.
  final XboardPricing? rechargePricing;
  final List<XboardTicket> tickets;
  final XboardInviteInfo? invite;
  final XboardVpnUsage? vpnUsage;
  final String? vpnUsageError;
  final XboardVpnUsageByNode? vpnUsageByNode;
  final String? vpnUsageByNodeError;
  final XboardAppConfig? appConfig;
  final XboardBootstrap? bootstrap;
  final List<XboardAnnouncement> announcements;
  final List<XboardDevice> devices;
  final XboardServerGroups? serverGroups;
  final XboardAiOverview? aiOverview;
  final List<XboardAiKey> aiKeys;
  final XboardBalanceInfo? balanceInfo;
  final bool devicesUnavailable;
  final String? syncError;
  final DateTime? lastSyncAt;
  final bool busy;
  final bool initialized;

  /// 方案3一：账号显示（手机号脱敏或 email），服务端 account_label。
  final String accountLabel;

  /// 方案3二：登录进度阶段（connecting/authenticating/nodes/syncing）。
  final String loginPhase;
  final DateTime? groupsFetchedAt;

  XboardTrialInfo? get trial => bootstrap?.trial ?? userInfo?.trial;

  /// Trial users get VPN only; AI stays locked until recharge. Any
  /// positive balance voids the trial at once (plan3 item 4): VPN and
  /// Token both bill against the balance, no re-login needed.
  bool get aiLocked =>
      trial?.active == true &&
      !trial!.expired &&
      (balanceCents == null || balanceCents! <= 0);

  int? get balanceCents =>
      balanceInfo?.balance ?? userInfo?.balance ?? bootstrap?.balanceCents;

  /// active | trial | insufficient_balance | banned; derived locally
  /// when an older panel sends no account block.
  String get accountStatus {
    final fromPanel = bootstrap?.accountStatus ?? '';
    if (fromPanel.isNotEmpty) return fromPanel;
    if (userInfo?.banned ?? false) return 'banned';
    if ((balanceCents ?? 0) > 0) return 'active';
    if (aiLocked) return 'trial';
    return authed ? 'insufficient_balance' : '';
  }

  int get rechargeMinCents =>
      bootstrap?.rechargeMinCents ?? pricing?.minRechargeCents ?? 10000;

  XboardBillingState? get billingState => bootstrap?.billingState;

  XboardPricing? get pricing =>
      rechargePricing ?? aiOverview?.pricing ?? bootstrap?.pricing;

  XboardState copyWith({
    String? baseUrl,
    String? email,
    bool? authed,
    XboardSubscribe? subscribe,
    XboardUserInfo? userInfo,
    List<XboardNode>? servers,
    String? serversEtag,
    List<XboardPaymentMethod>? paymentMethods,
    XboardPricing? rechargePricing,
    List<XboardTicket>? tickets,
    XboardInviteInfo? invite,
    XboardVpnUsage? vpnUsage,
    String? vpnUsageError,
    bool clearVpnUsageError = false,
    XboardVpnUsageByNode? vpnUsageByNode,
    String? vpnUsageByNodeError,
    bool clearVpnUsageByNodeError = false,
    XboardAppConfig? appConfig,
    XboardBootstrap? bootstrap,
    List<XboardAnnouncement>? announcements,
    List<XboardDevice>? devices,
    XboardServerGroups? serverGroups,
    XboardAiOverview? aiOverview,
    List<XboardAiKey>? aiKeys,
    bool clearAiOverview = false,
    XboardBalanceInfo? balanceInfo,
    bool? devicesUnavailable,
    String? syncError,
    bool clearSyncError = false,
    DateTime? lastSyncAt,
    bool? busy,
    bool? initialized,
    String? accountLabel,
    String? loginPhase,
    DateTime? groupsFetchedAt,
  }) {
    return XboardState(
      baseUrl: baseUrl ?? this.baseUrl,
      email: email ?? this.email,
      authed: authed ?? this.authed,
      subscribe: subscribe ?? this.subscribe,
      userInfo: userInfo ?? this.userInfo,
      servers: servers ?? this.servers,
      serversEtag: serversEtag ?? this.serversEtag,
      paymentMethods: paymentMethods ?? this.paymentMethods,
      rechargePricing: rechargePricing ?? this.rechargePricing,
      tickets: tickets ?? this.tickets,
      invite: invite ?? this.invite,
      vpnUsage: vpnUsage ?? this.vpnUsage,
      vpnUsageError: clearVpnUsageError
          ? null
          : (vpnUsageError ?? this.vpnUsageError),
      vpnUsageByNode: vpnUsageByNode ?? this.vpnUsageByNode,
      vpnUsageByNodeError: clearVpnUsageByNodeError
          ? null
          : (vpnUsageByNodeError ?? this.vpnUsageByNodeError),
      appConfig: appConfig ?? this.appConfig,
      bootstrap: bootstrap ?? this.bootstrap,
      announcements: announcements ?? this.announcements,
      devices: devices ?? this.devices,
      serverGroups: serverGroups ?? this.serverGroups,
      aiOverview: clearAiOverview ? null : (aiOverview ?? this.aiOverview),
      aiKeys: aiKeys ?? this.aiKeys,
      balanceInfo: balanceInfo ?? this.balanceInfo,
      devicesUnavailable: devicesUnavailable ?? this.devicesUnavailable,
      syncError: clearSyncError ? null : (syncError ?? this.syncError),
      lastSyncAt: lastSyncAt ?? this.lastSyncAt,
      busy: busy ?? this.busy,
      initialized: initialized ?? this.initialized,
      accountLabel: accountLabel ?? this.accountLabel,
      loginPhase: loginPhase ?? this.loginPhase,
      groupsFetchedAt: groupsFetchedAt ?? this.groupsFetchedAt,
    );
  }
}

@Riverpod(keepAlive: true)
class Xboard extends _$Xboard {
  XboardApiClient? _client;
  String? _authData;

  @override
  XboardState build() {
    return const XboardState(baseUrl: defaultPanelBaseUrl);
  }

  /// The cached client is rebuilt whenever the session it was built
  /// from no longer matches: a client created before init() loaded the
  /// saved base URL / authData (or before login) must not keep sending
  /// chat and sync requests with no Authorization header.
  XboardApiClient _api() {
    final baseUrl = state.baseUrl.isEmpty ? defaultPanelBaseUrl : state.baseUrl;
    final client = _client;
    if (client != null &&
        client.baseUrl == normalizePanelBaseUrl(baseUrl) &&
        client.authData == _authData) {
      return client;
    }
    final api = XboardApiClient(baseUrl: baseUrl, authData: _authData);
    _client = api;
    return api;
  }

  void _dropClient() {
    _client = null;
  }

  var _busyCount = 0;

  Future<T> _guarded<T>(Future<T> Function() run) async {
    _busyCount++;
    state = state.copyWith(busy: true);
    try {
      return await run();
    } finally {
      _busyCount--;
      if (_busyCount <= 0) state = state.copyWith(busy: false);
    }
  }

  Future<void> init() async {
    if (state.initialized) return;
    final preferences = Preferences();
    final (savedBaseUrlRaw, emailRaw, authDataRaw) = await (
      preferences.getXboardBaseUrl(),
      preferences.getXboardEmail(),
      preferences.getXboardAuthData(),
    ).wait;
    final savedBaseUrl = savedBaseUrlRaw ?? '';
    final baseUrl = isValidPanelBaseUrl(savedBaseUrl)
        ? normalizePanelBaseUrl(savedBaseUrl)
        : defaultPanelBaseUrl;
    if (baseUrl != savedBaseUrl) {
      unawaited(preferences.saveXboardBaseUrl(baseUrl));
    }
    final email = emailRaw ?? '';
    _authData = authDataRaw?.trim();
    if (_client?.baseUrl != normalizePanelBaseUrl(baseUrl)) _dropClient();
    _client?.authData = _authData;
    final authedNow = _authData != null && _authData!.isNotEmpty;
    state = state.copyWith(
      baseUrl: baseUrl,
      email: email,
      authed: authedNow,
      initialized: true,
    );
    // 方案4四/六：已登录冷启动第一时间并行加载订阅与同步，
    // 不等缓存读取/场景/探活；手动断开照拉，未登录不拉。
    // 面板直连，不依赖 VPN 已连接。
    if (shouldLoadSubscriptionNow(
      authed: authedNow,
      manualDisconnected: false,
    )) {
      prewarmPanel();
      unawaited(syncSelectedNodesAfterLogin(announce: false));
    }
    XboardAiOverview? cachedOverview;
    try {
      final cached = await preferences.getAiOverviewCache();
      if (cached != null && cached.isNotEmpty) {
        final decoded = jsonDecode(cached);
        if (decoded is Map<String, Object?>) {
          cachedOverview = XboardAiOverview.fromJson(decoded);
        }
      }
    } catch (_) {
      cachedOverview = null;
    }
    state = state.copyWith(aiOverview: cachedOverview);
  }

  Future<void> setBaseUrl(String raw) async {
    final normalized = normalizePanelBaseUrl(raw);
    final baseUrl = normalized.isEmpty ? defaultPanelBaseUrl : normalized;
    if (baseUrl == state.baseUrl) return;
    await Preferences().saveXboardBaseUrl(baseUrl);
    if (state.authed) {
      await Preferences().clearXboardAuth();
      _authData = null;
    }
    _dropClient();
    state = const XboardState().copyWith(baseUrl: baseUrl, initialized: true);
  }

  Future<void> _saveSession(String email, String token, String authData) async {
    final preferences = Preferences();
    await Future.wait([
      preferences.saveXboardBaseUrl(
        state.baseUrl.isEmpty ? defaultPanelBaseUrl : state.baseUrl,
      ),
      preferences.saveXboardEmail(email),
      preferences.saveXboardAuthData(authData),
      preferences.saveXboardSubscribeToken(token),
    ]);
    _authData = authData;
    // Keep the warm connection from the login request instead of
    // paying a fresh TLS handshake for every sync call after it.
    _client?.authData = authData;
    state = state.copyWith(email: email, authed: true);
  }

  /// 方案3二：首包先显节点、整包后台静默同步，登录不再等订阅整包。
  void _applyNodeSummary(Map<String, Object?>? summary) {
    if (summary == null) return;
    final rawNodes = summary['nodes'];
    final nodes = <XboardNode>[
      if (rawNodes is List)
        for (final item in rawNodes)
          if (xboardAsMap(item) case final map?) XboardNode.fromJson(map),
    ];
    final groups = XboardServerGroups.fromJson(summary);
    state = state.copyWith(
      servers: nodes.isEmpty ? state.servers : nodes,
      serverGroups: groups.groups.isEmpty ? state.serverGroups : groups,
      groupsFetchedAt: DateTime.now(),
    );
  }

  Future<void> login(String account, String password) async {
    state = state.copyWith(loginPhase: 'authenticating');
    try {
      final result = await _guarded(() => _api().login(account, password));
      await _saveSession(account, result.token, result.authData);
      state = state.copyWith(
        loginPhase: 'nodes',
        accountLabel: result.accountLabel.isEmpty
            ? parseAccount(account).masked
            : result.accountLabel,
      );
      _applyNodeSummary(result.nodeSummary);
      state = state.copyWith(loginPhase: 'syncing');
      unawaited(
        syncSelectedNodesAfterLogin().then<void>(
          (_) => state = state.copyWith(loginPhase: 'done'),
          onError: (Object _) => state = state.copyWith(loginPhase: 'done'),
        ),
      );
    } catch (_) {
      state = state.copyWith(loginPhase: '');
      rethrow;
    }
  }

  /// Sign-in syncs the picked nodes at once, not on the 10-minute cycle.
  Future<void> syncSelectedNodesAfterLogin({bool announce = true}) async {
    var refreshed = true;
    await Future.wait([
      fetchServerGroups().then<void>((_) {}, onError: (Object _) {}),
      syncAccount().then<void>(
        (_) {},
        onError: (Object _) => refreshed = false,
      ),
    ]);
    if (refreshed) return;
    final message = currentAppLocalizations.xboardLoginNodeSyncFailed;
    state = state.copyWith(syncError: message);
    if (announce) {
      dialogs.showBanner(message, level: BannerLevel.warning);
    }
  }

  /// Returns true when an invite code was supplied but rejected and
  /// registration went through without it (invite codes are optional
  /// and must never block registration).
  Future<bool> register(
    String account,
    String password, {
    String? inviteCode,
  }) async {
    var inviteDropped = false;
    XboardAuthResult result;
    state = state.copyWith(loginPhase: 'authenticating');
    try {
      try {
        result = await _guarded(
          () => _api().register(account, password, inviteCode: inviteCode),
        );
      } catch (error) {
        final code = inviteCode?.trim() ?? '';
        final mentionsInvite = error.toString().toLowerCase().contains(
          'invite',
        );
        if (code.isEmpty || !mentionsInvite) rethrow;
        inviteDropped = true;
        result = await _guarded(() => _api().register(account, password));
      }
    } catch (_) {
      state = state.copyWith(loginPhase: '');
      rethrow;
    }
    await _saveSession(account, result.token, result.authData);
    state = state.copyWith(
      loginPhase: 'nodes',
      accountLabel: result.accountLabel.isEmpty
          ? parseAccount(account).masked
          : result.accountLabel,
    );
    _applyNodeSummary(result.nodeSummary);
    state = state.copyWith(loginPhase: 'syncing');
    unawaited(
      syncSelectedNodesAfterLogin().then<void>(
        (_) => state = state.copyWith(loginPhase: 'done'),
        onError: (Object _) => state = state.copyWith(loginPhase: 'done'),
      ),
    );
    return inviteDropped;
  }

  Future<void> forgetPassword(
    String account,
    String code,
    String password,
  ) async {
    await _guarded(() => _api().forget(account, code, password));
  }

  Future<void> sendEmailCode(String email) async {
    await _guarded(() => _api().sendEmailVerify(email));
  }

  Future<void> sendSmsCode(String account) async {
    await _guarded(() => _api().sendSmsVerify(account));
  }

  Future<Map<String, Object?>?> recoveryInfo() => _api().recoveryInfo();

  Future<void> bindPhone(String phone) async {
    final data = await _guarded(() => _api().bindPhone(phone));
    final label = xboardAsString(data['account_label']);
    if (label.isNotEmpty) state = state.copyWith(accountLabel: label);
  }

  /// 登录页/启动页预热双域名（方案3二）。
  void prewarmPanel() => unawaited(_api().prewarm());

  Future<void> reportAlipayClientResult({
    required String tradeNo,
    required String resultStatus,
    String memo = '',
  }) async {
    try {
      await _api().reportClientResult(
        tradeNo: tradeNo,
        resultStatus: resultStatus,
        memo: memo,
      );
    } catch (_) {}
  }

  /// Server-issued scene targets; null keeps the built-in list.
  /// Only https URLs on the three known scenes are accepted, and
  /// min_pass is clamped to the URL count, so a drifted panel can
  /// never widen or break the availability口径.
  Future<Map<OverseasScenario, SceneTargets>?> fetchSceneTargets() async {
    if (!state.authed) return null;
    final data = await _api().sceneTargets();
    final scenes = data?['scenes'];
    if (scenes is! Map) return null;
    final result = <OverseasScenario, SceneTargets>{};
    for (final scenario in sceneChoices) {
      final entry = scenes[scenario.storageKey];
      if (entry is! Map) continue;
      final rawUrls = entry['urls'];
      if (rawUrls is! List) continue;
      final urls = [
        for (final url in rawUrls)
          if (url is String && url.startsWith('https://')) url,
      ];
      if (urls.isEmpty) continue;
      final rawMin = entry['min_pass'];
      final minPass = rawMin is num ? rawMin.toInt().clamp(1, urls.length) : 1;
      result[scenario] = SceneTargets(urls: urls, minPass: minPass);
    }
    return result.isEmpty ? null : result;
  }

  /// Logout is substantive (v0.2.30): the VPN really stops first
  /// (the v0.2.22 stop path, never a fake exit — a stop failure
  /// aborts the logout with the session intact), then the account
  /// subscription profile is deleted so its nodes/config do not
  /// outlive the session, and only then is the session cleared.
  /// The startup gate watches `authed` and returns to the login
  /// page on the true-to-false transition.
  /// Phase 1 of logout (v0.2.39): really stop the VPN — including
  /// from the connecting state — and read the tunnel status back.
  /// Only a confirmed disconnected state lets logout proceed; a
  /// stop that does not settle aborts with the session intact.
  Future<void> disconnectForLogout() async {
    if (ref.read(isStartProvider) ||
        ref.read(coreStatusProvider) != CoreStatus.disconnected) {
      await ref.read(setupActionProvider.notifier).setRunning(false);
    }
    final deadline = DateTime.now().add(const Duration(seconds: 15));
    while (ref.read(isStartProvider) ||
        ref.read(coreStatusProvider) != CoreStatus.disconnected) {
      if (DateTime.now().isAfter(deadline)) {
        throw XboardException(localizeZh('VPN 断开失败，已取消退出登录，请先手动断开后重试'));
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
  }

  Future<void> logout() async {
    await disconnectForLogout();
    final subscribeUrl = state.subscribe?.subscribeUrl ?? '';
    if (subscribeUrl.isNotEmpty) {
      final profiles = ref.read(profilesProvider);
      for (final profile in profiles) {
        if (profile.type == ProfileType.url &&
            sameSubscribeUrl(profile.url, subscribeUrl)) {
          await ref
              .read(profilesActionProvider.notifier)
              .deleteProfile(profile.id);
        }
      }
    }
    await Preferences().clearXboardAuth();
    _authData = null;
    _dropClient();
    state = XboardState(baseUrl: state.baseUrl, initialized: true);
  }

  Future<Map<String, Object?>> rewardOverview() =>
      _guarded(() => _api().rewardOverview());

  Future<Map<String, Object?>> rewardActivateDays(int? days) =>
      _guarded(() => _api().rewardActivateDays(days));

  Future<Map<String, Object?>> rewardFirstConnect() =>
      _guarded(() => _api().rewardFirstConnect());

  Future<Map<String, Object?>> subscriptionOverview() =>
      _guarded(() => _api().subscriptionOverview());

  Future<Map<String, Object?>> subscriptionOpen(
    String planCode, {
    required bool confirmed,
  }) => _guarded(() => _api().subscriptionOpen(planCode, confirmed: confirmed));

  Future<Map<String, Object?>> subscriptionCancel() =>
      _guarded(() => _api().subscriptionCancel());

  Future<Map<String, Object?>> subscriptionResume() =>
      _guarded(() => _api().subscriptionResume());

  Future<Map<String, Object?>> subscriptionChangePlan(
    String planCode, {
    bool confirmed = false,
  }) => _guarded(
    () => _api().subscriptionChangePlan(planCode, confirmed: confirmed),
  );

  Future<Map<String, Object?>> subscriptionCancelChangePlan() =>
      _guarded(() => _api().subscriptionCancelChangePlan());

  Future<Map<String, Object?>> subscriptionRenew({required bool confirmed}) =>
      _guarded(() => _api().subscriptionRenew(confirmed: confirmed));

  Future<Map<String, Object?>> subscriptionAutoRenew(bool enabled) =>
      _guarded(() => _api().subscriptionAutoRenew(enabled));

  Future<Map<String, Object?>> subscriptionOverage({
    int? capCents,
    bool stop = false,
  }) => _guarded(
    () => _api().subscriptionOverage(capCents: capCents, stop: stop),
  );

  Future<void> refreshUserInfo() async {
    final info = await _guarded(() => _api().userInfo());
    state = state.copyWith(userInfo: info);
  }

  Future<void> refreshSubscribe() async {
    final subscribe = await _guarded(() => _api().getSubscribe());
    await Preferences().saveXboardSubscribeToken(subscribe.token);
    state = state.copyWith(subscribe: subscribe);
  }

  Future<void> refreshServers() async {
    final result = await _guarded(
      () => _api().serverFetch(etag: state.serversEtag),
    );
    if (result.notModified) return;
    state = state.copyWith(servers: result.nodes, serversEtag: result.etag);
  }

  /// 方案3四：5 分钟内不重复全量拉（下拉/重试 force），缓存先行。
  Future<XboardServerGroups> fetchServerGroups({bool force = false}) async {
    final cached = state.serverGroups;
    final fetchedAt = state.groupsFetchedAt;
    if (!force &&
        cached != null &&
        fetchedAt != null &&
        DateTime.now().difference(fetchedAt) < const Duration(minutes: 5)) {
      return cached;
    }
    final result = await _guarded(() => _api().serverGroups());
    state = state.copyWith(
      serverGroups: result,
      groupsFetchedAt: DateTime.now(),
    );
    return result;
  }

  /// Saves the pick, then refreshes the subscription.
  Future<({List<int> selected, List<int> selectedNodeIds, bool refreshed})>
  saveServerGroups(List<int> groupIds, {List<int>? nodeIds}) async {
    final result = await _guarded(
      () => _api().saveServerGroups(groupIds, nodeIds: nodeIds),
    );
    state = state.copyWith(serverGroups: result);
    var refreshed = true;
    try {
      await syncAccount();
    } catch (_) {
      refreshed = false;
    }
    return (
      selected: result.selected,
      selectedNodeIds: result.selectedNodeIds,
      refreshed: refreshed,
    );
  }

  Future<void> refreshPaymentMethods({String platform = ''}) async {
    final result = await _guarded(
      () => _api().getPaymentMethodsResult(platform: platform),
    );
    state = state.copyWith(
      paymentMethods: result.methods,
      rechargePricing: result.pricing,
    );
  }

  Future<void> refreshTickets() async {
    final tickets = await _guarded(() => _api().ticketFetch());
    state = state.copyWith(tickets: tickets);
  }

  Future<XboardTicket> refreshTicketDetail(int id) async {
    final ticket = await _guarded(() => _api().ticketDetail(id));
    final tickets = [
      for (final item in state.tickets)
        if (item.id == id) ticket else item,
      if (!state.tickets.any((item) => item.id == id)) ticket,
    ];
    state = state.copyWith(tickets: tickets);
    return ticket;
  }

  Future<void> refreshInvite() async {
    final invite = await _guarded(() => _api().inviteFetch());
    state = state.copyWith(invite: invite);
  }

  /// Loads own VPN usage. A failure is kept as a plain reason string
  /// for the account page instead of failing the whole account sync.
  Future<void> refreshVpnUsage() async {
    await Future.wait([
      () async {
        try {
          final usage = await _guarded(() => _api().vpnUsage());
          state = state.copyWith(vpnUsage: usage, clearVpnUsageError: true);
        } catch (error) {
          state = state.copyWith(vpnUsageError: _vpnUsageErrorText(error));
        }
      }(),
      refreshVpnUsageByNode(),
    ]);
  }

  /// Loads the per-node split; fails independently of the totals above.
  Future<void> refreshVpnUsageByNode() async {
    try {
      final byNode = await _guarded(() => _api().vpnUsageByNode());
      state = state.copyWith(
        vpnUsageByNode: byNode,
        clearVpnUsageByNodeError: true,
      );
    } catch (error) {
      state = state.copyWith(vpnUsageByNodeError: _vpnUsageErrorText(error));
    }
  }

  String _vpnUsageErrorText(Object error) {
    if (error is XboardException) return error.message;
    return networkErrorMessage(error, currentAppLocalizations) ??
        error.toString();
  }

  /// Re-reads bootstrap so billing_state copy on every page
  /// follows an open/cancel/upgrade at once (v0.2.42).
  Future<void> refreshBillingState() async {
    _applyBootstrap(await _guarded(() => _api().bootstrap()));
  }

  Future<void> refreshAppConfig() async {
    final config = await _guarded(() => _api().appConfigV2());
    state = state.copyWith(appConfig: config);
  }

  Future<void>? _syncing;
  var _syncingImports = false;

  /// One account sync: bootstrap first, individual endpoints as fallback
  /// and for the subscription URL the bootstrap contract does not carry.
  /// Concurrent callers share the same run, except that an importing
  /// caller is never satisfied by a shared non-importing run: it chains
  /// a follow-up import once that run lands.
  Future<void> syncAccount({bool importProfile = true}) {
    final running = _syncing;
    if (running != null) {
      if (!importProfile || _syncingImports) return running;
      return running.then((_) => syncAccount(importProfile: true));
    }
    _syncingImports = importProfile;
    return _syncing = _syncAccount(importProfile: importProfile).whenComplete(
      () {
        _syncing = null;
        _syncingImports = false;
      },
    );
  }

  /// Syncs the panel account when the last successful sync is older than
  /// [maxAge] (or never happened). Returns whether a sync ran, so a page
  /// that opens often does not sync on every open.
  Future<bool> syncAccountIfStale({
    Duration maxAge = const Duration(minutes: 15),
  }) async {
    // 方案4六：未连接照常同步；仅未登录不跑。
    if (!shouldSyncNow(authed: state.authed, connected: false)) {
      return false;
    }
    final last = state.lastSyncAt;
    if (last != null && DateTime.now().difference(last) < maxAge) {
      return false;
    }
    await syncAccount();
    return true;
  }

  /// 方案九第2项： the 10-minute silent node sync. Refreshes the
  /// selected permission group's nodes (bootstrap node list plus the
  /// subscription profile, applied in place with the existing silent
  /// debounce so the tunnel is never restarted) and nothing else: no
  /// banner, no busy state, and a failure keeps the current nodes.
  /// Skipped while a full account sync is already running.
  Future<bool> syncNodesSilently() async {
    if (!state.authed || _syncing != null) return false;
    try {
      try {
        _applyBootstrap(await _guarded(() => _api().bootstrap()));
      } catch (_) {
        await refreshServers().catchError((Object _) {});
      }
      await refreshSubscribe();
      final subscribe = state.subscribe;
      final health = subscriptionHealth(
        authed: true,
        subscribe: subscribe,
        bootstrap: state.bootstrap,
        deviceCount: state.devices.isEmpty ? null : state.devices.length,
        banned: state.userInfo?.banned ?? false,
      );
      if (subscribe == null ||
          subscribe.subscribeUrl.isEmpty ||
          !health.canSyncNodes) {
        return false;
      }
      await importSubscription();
      state = state.copyWith(clearSyncError: true, lastSyncAt: DateTime.now());
      return true;
    } catch (error) {
      state = state.copyWith(syncError: syncFailureNotice(error));
      return false;
    }
  }

  Future<void> _syncAccount({required bool importProfile}) async {
    if (!state.authed) return;
    try {
      XboardBootstrap? bootstrap;
      Object? bootstrapError;
      var subscribeOk = false;
      Object? subscribeError;
      // Bootstrap and the subscription URL are independent; fetching
      // them one after another doubled the login wait.
      await Future.wait([
        () async {
          try {
            final fetched = await retrying(
              () => _guarded(() => _api().bootstrap()),
            );
            bootstrap = fetched;
            _applyBootstrap(fetched);
          } catch (error) {
            bootstrapError = error;
          }
        }(),
        () async {
          try {
            await refreshSubscribe();
            subscribeOk = true;
          } catch (error) {
            subscribeError = error;
          }
        }(),
      ]);
      if (bootstrap == null && !subscribeOk) {
        throw subscribeError ??
            bootstrapError ??
            const XboardException('sync failed');
      }
      if (bootstrap == null) {
        await Future.wait([
          refreshUserInfo().catchError((Object _) {}),
          refreshServers().catchError((Object _) {}),
          refreshAnnouncements().catchError((Object _) {}),
        ]);
      }
      // Device, AI, balance and usage refreshes are display data;
      // they run in the background so login and the subscription
      // import never wait on them. One failing (for example right
      // after an account switch) must not brand the whole sync
      // failed while the subscription is fine.
      unawaited(_refreshDisplayData());
      final subscribe = state.subscribe;
      final health = subscriptionHealth(
        authed: true,
        subscribe: subscribe,
        bootstrap: state.bootstrap,
        deviceCount: state.devices.isEmpty ? null : state.devices.length,
        banned: state.userInfo?.banned ?? false,
      );
      if (importProfile &&
          subscribeOk &&
          subscribe != null &&
          subscribe.subscribeUrl.isNotEmpty &&
          health.canSyncNodes) {
        await importSubscription();
      }
      // Stamped only once the import (when asked for) has landed, so a
      // failed import is retried instead of looking fresh for 15 minutes.
      state = state.copyWith(clearSyncError: true, lastSyncAt: DateTime.now());
    } catch (error) {
      // 方案5四: 页面明示已保留上次数据, 日志一行无堆栈,
      // 缓存与最近同步时间不清空。
      commonPrint.log(
        'sync failed stage=${downloadStageOf(error)} '
        'hosts=aaa,api2 ${compactError(error)}',
        logLevel: LogLevel.warning,
      );
      state = state.copyWith(syncError: syncFailureNotice(error));
      rethrow;
    }
  }

  Future<void> _refreshDisplayData() async {
    if (!state.authed) return;
    await Future.wait([
      () async {
        await _registerCurrentDevice().catchError((Object _) {});
        await refreshDevices().catchError((Object _) {});
      }(),
      if (!isPureVpnFlavor) refreshAiOverview().catchError((Object _) {}),
      refreshBalance().catchError((Object _) {}),
      refreshVpnUsage().catchError((Object _) {}),
    ]);
  }

  void _applyBootstrap(XboardBootstrap bootstrap) {
    final current = state.subscribe;
    final planName = bootstrap.planName;
    final cachedGroups = state.serverGroups;
    final bootstrapGroups = bootstrap.serverGroups;
    final keepCachedGroups =
        cachedGroups != null &&
        cachedGroups.groups.any((group) => group.nodes.isNotEmpty) &&
        (bootstrapGroups == null ||
            bootstrapGroups.groups.every((group) => group.nodes.isEmpty));
    state = state.copyWith(
      bootstrap: bootstrap,
      email: bootstrap.email.isNotEmpty ? bootstrap.email : state.email,
      // An empty node list is the panel saying there are none now;
      // keeping the old list would show ghost nodes.
      servers: bootstrap.nodes,
      announcements: bootstrap.announcements,
      devices: bootstrap.devices.isNotEmpty ? bootstrap.devices : state.devices,
      serverGroups: keepCachedGroups
          ? cachedGroups
          : (bootstrapGroups ?? cachedGroups),
      subscribe: XboardSubscribe(
        planId: current?.planId,
        token: current?.token ?? '',
        expiredAt: bootstrap.subscriptionExpiredAt > 0
            ? bootstrap.subscriptionExpiredAt
            : (bootstrap.expiredAt > 0
                  ? bootstrap.expiredAt
                  : (current?.expiredAt ?? 0)),
        upload: bootstrap.upload,
        download: bootstrap.download,
        transferEnable: bootstrap.transferEnable > 0
            ? bootstrap.transferEnable
            : (current?.transferEnable ?? 0),
        email: bootstrap.email.isNotEmpty
            ? bootstrap.email
            : (current?.email ?? ''),
        uuid: current?.uuid ?? '',
        deviceLimit: bootstrap.deviceLimit ?? current?.deviceLimit,
        speedLimit: current?.speedLimit,
        nextResetAt: current?.nextResetAt,
        resetDay: current?.resetDay ?? 0,
        subscribeUrl: current?.subscribeUrl ?? '',
        plan: planName.isNotEmpty
            ? XboardPlan(id: current?.plan?.id ?? 0, name: planName)
            : current?.plan,
        groupName: bootstrap.groupName.isNotEmpty
            ? bootstrap.groupName
            : (current?.groupName ?? ''),
      ),
    );
  }

  Future<void> refreshAnnouncements() async {
    final items = await _guarded(() => _api().announcements());
    state = state.copyWith(announcements: items);
  }

  Future<void> _registerCurrentDevice() async {
    try {
      final preferences = Preferences();
      var deviceId = await sharedDeviceId();
      deviceId ??= await preferences.getXboardDeviceId();
      if (deviceId == null || deviceId.isEmpty) {
        deviceId = uuidV4;
      }
      await preferences.saveXboardDeviceId(deviceId);
      final platform = system.isIOS
          ? 'ios'
          : system.isAndroid
          ? 'android'
          : system.isMacOS
          ? 'macos'
          : system.isWindows
          ? 'windows'
          : system.isLinux
          ? 'linux'
          : 'unknown';
      await _guarded(
        () => _api().registerDevice(deviceId: deviceId!, platform: platform),
      );
    } catch (_) {
      state = state.copyWith(devicesUnavailable: true);
    }
  }

  /// Device listing is not in the bootstrap contract; an endpoint the
  /// panel does not serve marks the entry unavailable instead of failing.
  Future<void> refreshDevices() async {
    try {
      final devices = await _guarded(() => _api().devices());
      state = state.copyWith(devices: devices, devicesUnavailable: false);
    } catch (_) {
      state = state.copyWith(devicesUnavailable: true);
    }
  }

  Future<void> removeDevice(String id) async {
    await _guarded(() => _api().removeDevice(id));
    state = state.copyWith(
      devices: [
        for (final device in state.devices)
          if (device.id != id) device,
      ],
    );
  }

  /// Startup board/price sync: refreshes the model board and prices in
  /// the background and caches the payload; a failure keeps the cache.
  Future<void> refreshAiOverview() async {
    final raw = await _guarded(() => _api().aiOverviewRaw());
    state = state.copyWith(aiOverview: XboardAiOverview.fromJson(raw));
    try {
      await Preferences().saveAiOverviewCache(jsonEncode(raw));
    } catch (_) {}
  }

  Future<void> refreshAiKeys() async {
    final keys = await _guarded(() => _api().aiKeys());
    state = state.copyWith(aiKeys: keys);
  }

  Future<XboardAiCreatedKey> createAiKey({
    required String name,
    int? monthlySubquotaCents,
    List<String> allowedModels = const [],
    int? expiresAt,
  }) async {
    final created = await _guarded(
      () => _api().aiCreateKey(
        name: name,
        monthlySubquotaCents: monthlySubquotaCents,
        allowedModels: allowedModels,
        expiresAt: expiresAt,
      ),
    );
    await refreshAiOverview().catchError((Object _) {});
    await refreshAiKeys().catchError((Object _) {});
    return created;
  }

  Future<bool> testAiKey({required String baseUrl, required String secret}) {
    return _api().testAiKey(baseUrl: baseUrl, secret: secret);
  }

  Future<void> updateAiKey(
    int id, {
    required String name,
    List<String> allowedModels = const [],
  }) async {
    await _guarded(
      () => _api().aiUpdateKey(id, name: name, allowedModels: allowedModels),
    );
    await refreshAiOverview().catchError((Object _) {});
  }

  Future<void> setAiKeyEnabled(int id, bool enabled) async {
    await _guarded(
      () => enabled ? _api().aiEnableKey(id) : _api().aiDisableKey(id),
    );
    await refreshAiOverview().catchError((Object _) {});
  }

  Future<void> deleteAiKey(int id) async {
    await _guarded(() => _api().aiDeleteKey(id));
    await refreshAiOverview().catchError((Object _) {});
  }

  /// Built-in chat rides the panel session (base URL + authData), not a
  /// virtual key: both are filled in at login, so a missing piece here
  /// is reloaded from storage instead of asking the user to type a URL
  /// or key. Only a genuinely signed-out state fails, plainly.
  Future<void> _ensureAiSession() async {
    if ((_authData ?? '').isEmpty || !isValidPanelBaseUrl(state.baseUrl)) {
      final preferences = Preferences();
      final savedAuth = (await preferences.getXboardAuthData())?.trim() ?? '';
      final savedBaseUrl = await preferences.getXboardBaseUrl() ?? '';
      if (savedAuth.isNotEmpty) _authData = savedAuth;
      final baseUrl = isValidPanelBaseUrl(savedBaseUrl)
          ? normalizePanelBaseUrl(savedBaseUrl)
          : defaultPanelBaseUrl;
      _dropClient();
      state = state.copyWith(
        baseUrl: baseUrl,
        // Adopt a saved session, but never demote an authed state
        // here: a background reload finding no stored auth is not a
        // logout, and kicking the chat to the login page over it
        // loses the conversation view.
        authed: state.authed || (_authData ?? '').isNotEmpty,
      );
    }
    if ((_authData ?? '').isEmpty) {
      throw XboardException(localizeZh('请先登录后再使用 AI 对话'));
    }
  }

  Future<AiChatReply> aiChat({
    String? model,
    required List<XboardAiChatMessage> messages,
    double? temperature,
    double? topP,
    int? maxTokens,
    AiWebSearchMode webMode = AiWebSearchMode.auto,
    bool temporary = false,
    String? assistantId,
  }) async {
    await _ensureAiSession();
    return _guarded(
      () => _api().aiChat(
        model: model,
        messages: messages,
        temperature: temperature,
        topP: topP,
        maxTokens: maxTokens,
        webMode: webMode,
        temporary: temporary,
        assistantId: assistantId,
      ),
    );
  }

  Stream<AiChatStreamEvent> aiChatStream({
    String? model,
    required List<XboardAiChatMessage> messages,
    double? temperature,
    double? topP,
    int? maxTokens,
    AiWebSearchMode webMode = AiWebSearchMode.auto,
    bool temporary = false,
    String? assistantId,
  }) async* {
    await _ensureAiSession();
    await for (final event in _api().aiChatStream(
      model: model,
      messages: messages,
      temperature: temperature,
      topP: topP,
      maxTokens: maxTokens,
      webMode: webMode,
      temporary: temporary,
      assistantId: assistantId,
    )) {
      yield event;
    }
  }

  /// Server recommended questions; failures return empty so the chat
  /// falls back to its built-in rotation instead of erroring.
  Future<List<String>> aiSuggestedQuestions(int seed) async {
    try {
      await _ensureAiSession();
      return await _api().aiSuggestedQuestions(seed: seed);
    } catch (_) {
      return const [];
    }
  }

  Future<AiGeneratedImages> aiGenerateImage(String prompt) {
    return _guarded(() => _api().aiGenerateImage(prompt: prompt));
  }

  Future<void> aiCreateAssistant({
    required String name,
    String? description,
    required String systemPrompt,
    String? modelId,
  }) async {
    await _guarded(
      () => _api().aiCreateAssistant(
        name: name,
        description: description,
        systemPrompt: systemPrompt,
        modelId: modelId,
      ),
    );
    await refreshAiOverview().catchError((Object _) {});
  }

  Future<void> aiUpdateAssistant(
    int id, {
    required String name,
    String? description,
    required String systemPrompt,
    String? modelId,
  }) async {
    await _guarded(
      () => _api().aiUpdateAssistant(
        id,
        name: name,
        description: description,
        systemPrompt: systemPrompt,
        modelId: modelId,
      ),
    );
    await refreshAiOverview().catchError((Object _) {});
  }

  Future<void> aiDeleteAssistant(int id) async {
    await _guarded(() => _api().aiDeleteAssistant(id));
    await refreshAiOverview().catchError((Object _) {});
  }

  Future<void> aiCreateMemory(String content) async {
    await _guarded(() => _api().aiCreateMemory(content));
    await refreshAiOverview().catchError((Object _) {});
  }

  Future<void> aiDeleteMemory(int id) async {
    await _guarded(() => _api().aiDeleteMemory(id));
    await refreshAiOverview().catchError((Object _) {});
  }

  Future<void> aiClearMemories() async {
    await _guarded(() => _api().aiClearMemories());
    await refreshAiOverview().catchError((Object _) {});
  }

  Future<void> aiUpdateChatSettings({
    bool? memoryEnabled,
    String? customInstruction,
    bool? webSearchEnabled,
    bool? autoConnectEnabled,
  }) async {
    await _guarded(
      () => _api().aiUpdateChatSettings(
        memoryEnabled: memoryEnabled,
        customInstruction: customInstruction,
        webSearchEnabled: webSearchEnabled,
        autoConnectEnabled: autoConnectEnabled,
      ),
    );
    await refreshAiOverview().catchError((Object _) {});
  }

  DateTime? _lastAiPrewarmAt;

  /// 方案九第7项： entering the AI page prewarms the panel connection
  /// in the background; throttled so tab switches do not hammer it.
  /// Never blocks input and never throws.
  void prewarmAiConnection() {
    final now = DateTime.now();
    final last = _lastAiPrewarmAt;
    if (last != null && now.difference(last) < const Duration(seconds: 60)) {
      return;
    }
    _lastAiPrewarmAt = now;
    unawaited(() async {
      try {
        await _ensureAiSession();
        await _api().prewarm();
      } catch (_) {}
    }());
  }

  /// Internal apps list; null when the panel cannot serve it yet,
  /// so the page renders the built-in seven instead of blanking.
  Future<XboardAiAppsResult?> aiInternalApps() async {
    try {
      await _ensureAiSession();
      return await _api().aiInternalApps();
    } catch (_) {
      return null;
    }
  }

  Future<XboardAiAppRunResult> aiRunInternalApp(
    String key, {
    required String model,
    required String input,
    Map<String, Object?> options = const {},
    String? sessionId,
  }) async {
    await _ensureAiSession();
    return _api().aiRunInternalApp(
      key,
      model: model,
      input: input,
      options: options,
      sessionId: sessionId,
    );
  }

  Future<List<XboardAiAppHistoryItem>> aiInternalAppHistory(String key) async {
    await _ensureAiSession();
    return _api().aiInternalAppHistory(key);
  }

  Future<void> aiDeleteInternalAppHistory(int id) async {
    await _ensureAiSession();
    await _api().aiDeleteInternalAppHistory(id);
  }

  /// 方案十二第3项 usage count on the account (session_id 同一次
  /// 进入只计 1)；返回是否成功，失败时本机增量留待 merge。
  Future<bool> aiRecordAppUsage(String key, {String? sessionId}) async {
    try {
      await _ensureAiSession();
      return await _api().aiRecordAppUsage(key, sessionId: sessionId);
    } catch (_) {
      return false;
    }
  }

  /// 本机未合并计数增量合并到账号（服务端累加，只传增量）。
  Future<bool> aiMergeAppUsage(
    List<({String key, int count, int lastUsedAtMs})> items,
  ) async {
    try {
      await _ensureAiSession();
      return await _api().aiMergeAppUsage(items);
    } catch (_) {
      return false;
    }
  }

  /// AI 历史会话（含服务端迁移的原联网搜索）；失败返回空。
  Future<List<Map<String, Object?>>> aiChatHistory() async {
    try {
      await _ensureAiSession();
      return await _api().aiChatHistory();
    } catch (_) {
      return const [];
    }
  }

  Future<void> aiDeleteChatHistory(int id) async {
    try {
      await _ensureAiSession();
      await _api().aiDeleteChatHistory(id);
    } catch (_) {}
  }

  Future<List<AiWordBook>?> aiWordBooks() async {
    try {
      await _ensureAiSession();
      return await _api().aiWordBooks();
    } catch (_) {
      return null;
    }
  }

  Future<
    ({
      String version,
      List<AiWord> words,
      List<String> deleted,
      bool hasUpdate,
    })?
  >
  aiWordBookWords(String bookId, {String sinceVersion = ''}) async {
    try {
      await _ensureAiSession();
      return await _api().aiWordBookWords(bookId, sinceVersion: sinceVersion);
    } catch (_) {
      return null;
    }
  }

  Future<({String version, List<AiWord> words})?> aiTrialWordPack() async {
    try {
      await _ensureAiSession();
      return await _api().aiTrialWordPack();
    } catch (_) {
      return null;
    }
  }

  Future<
    ({
      Map<String, AiWordProgress> progress,
      int? dailyGoal,
      Map<String, Map<String, int>> history,
    })?
  >
  aiWordProgress(String bookKey) async {
    try {
      await _ensureAiSession();
      return await _api().aiWordProgress(bookKey);
    } catch (_) {
      return null;
    }
  }

  Future<bool> aiSaveWordProgress(
    Map<String, AiWordProgress> progress, {
    required String bookKey,
    int? dailyGoal,
    Map<String, Map<String, int>> history = const {},
  }) async {
    try {
      await _ensureAiSession();
      await _api().aiSaveWordProgress(
        progress,
        bookKey: bookKey,
        dailyGoal: dailyGoal,
        history: history,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<List<XboardAiAppRecommendation>> aiAppRecommendations() {
    return _guarded(() => _api().aiAppRecommendations());
  }

  Future<XboardAiUsageDetail> aiUsageSummary({int days = 30}) {
    return _guarded(() => _api().aiUsageSummary(days: days));
  }

  Future<void> refreshBalance() async {
    final info = await _guarded(() => _api().balanceInfo());
    state = state.copyWith(balanceInfo: info);
  }

  Future<XboardCheckoutResult> recharge(
    int amount,
    int method, {
    String platform = '',
  }) {
    return _guarded(() => _api().recharge(amount, method, platform: platform));
  }

  Future<int> checkRecharge(String tradeNo) {
    return _guarded(() => _api().rechargeCheck(tradeNo));
  }

  Future<void> saveTicket(
    String subject,
    String category,
    String message,
  ) async {
    await _guarded(() => _api().ticketSave(subject, category, message));
    await refreshTickets();
  }

  Future<void> replyTicket(int id, String message) async {
    await _guarded(() => _api().ticketReply(id, message));
    await refreshTicketDetail(id);
  }

  Future<void> generateInviteCode() async {
    await _guarded(() => _api().inviteSave());
    await refreshInvite();
  }

  Future<void> resetSubscription() async {
    final previousUrl = state.subscribe?.subscribeUrl;
    await _guarded(() => _api().resetSecurity());
    await refreshSubscribe();
    final subscribe = state.subscribe;
    if (subscribe != null && subscribe.subscribeUrl.isNotEmpty) {
      await ref
          .read(profilesActionProvider.notifier)
          .upsertProfileFromLink(
            subscribe.subscribeUrl,
            label: _configLabel(subscribe),
            previousLink: previousUrl,
          );
    }
  }

  /// The config is labelled with the permission group name, never the
  /// plan name (plans are gone; a stale label like a plan name must not
  /// survive a sync). Panels that send no group name yet get the
  /// generic label instead of the plan name.
  String _configLabel(XboardSubscribe subscribe) {
    final groupName = subscribe.groupName.isNotEmpty
        ? subscribe.groupName
        : (state.bootstrap?.groupName ?? '');
    return groupName.isNotEmpty ? groupName : 'BestHubs';
  }

  /// Imports or updates the URL profile for the panel subscription in
  /// place, so repeat syncs never duplicate the profile or navigate away.
  Future<Profile?> importSubscription() async {
    final subscribe = state.subscribe;
    if (subscribe == null || subscribe.subscribeUrl.isEmpty) {
      throw const XboardException('No subscription to import');
    }
    return retrying(
      () => ref
          .read(profilesActionProvider.notifier)
          .upsertProfileFromLink(
            subscribe.subscribeUrl,
            label: _configLabel(subscribe),
            makeCurrent: true,
          ),
    );
  }

  /// Forces a full config sync and reports what actually landed.
  Future<({int nodes, int groups, DateTime syncedAt, bool applied})>
  syncConfigNow() async {
    await syncAccount();
    final l10n = currentAppLocalizations;
    final health = subscriptionHealth(
      authed: state.authed,
      subscribe: state.subscribe,
      bootstrap: state.bootstrap,
      deviceCount: state.devices.isEmpty ? null : state.devices.length,
      syncFailed: state.syncError != null,
      banned: state.userInfo?.banned ?? false,
    );
    if (!health.canSyncNodes) {
      throw XboardException(switch (health) {
        SubscriptionHealth.deviceLimitReached => l10n.subscriptionDeviceLimit,
        SubscriptionHealth.banned => l10n.accountStatusBanned,
        _ => l10n.syncFailedRetry,
      });
    }
    final subscribeUrl = state.subscribe?.subscribeUrl ?? '';
    final profile = ref
        .read(profilesProvider)
        .firstWhereOrNull(
          (item) =>
              item.type == ProfileType.url &&
              sameSubscribeUrl(item.url, subscribeUrl),
        );
    if (profile == null) {
      throw const XboardException('No subscription profile');
    }
    await ref.read(profilesActionProvider.notifier).updateProfile(profile);
    var nodes = state.servers.length;
    var groups = 0;
    try {
      final file = await profile.file;
      final counts = configCountsOf(
        loadPlainYaml(await file.readAsString()) as Map? ?? const {},
      );
      nodes = counts.proxies;
      groups = counts.groups;
    } catch (_) {}
    return (
      nodes: nodes,
      groups: groups,
      syncedAt: DateTime.now(),
      applied: ref.read(currentProfileIdProvider) == profile.id,
    );
  }
}
