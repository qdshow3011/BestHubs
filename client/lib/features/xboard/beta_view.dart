import 'dart:async';

import 'package:shtong/common/common.dart';
import 'package:shtong/ui/icons/icons.dart';
import 'package:shtong/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'balance_view.dart';
import 'models.dart';
import 'state.dart';

/// One ledger row as the reward centre shows it: asset, signed
/// delta and the server remark (source label included there).
String rewardLedgerLine(Map<String, Object?> entry) {
  final kind = xboardAsString(entry['kind']) == 'gb' ? '流量账' : '天数账';
  final unit = xboardAsString(entry['kind']) == 'gb' ? 'GB' : '天';
  final delta = entry['delta'];
  final signed = delta is num && delta > 0 ? '+$delta' : '$delta';
  return '$kind $signed$unit · ${xboardAsString(entry['remark'])}';
}

/// Subscription plan row: monthly fee, quota, per-GB price and
/// the balance threshold, all from the server plan payload.
String subscriptionPlanLine(Map<String, Object?> plan) {
  final monthly = xboardAsInt(plan['monthly_cents']);
  final quota = xboardAsInt(plan['quota_gb']);
  final perGb = plan['per_gb_yuan'];
  final threshold = xboardAsInt(plan['threshold_cents']);
  return '${xboardAsString(plan['name'])} ${formatCents(monthly)}/月'
      ' · 含 ${quota}GB · 折合 ¥$perGb/GB'
      ' · 开通需余额 ${formatCents(threshold)}';
}

List<Map<String, Object?>> _mapList(Object? value) => [
  for (final item in (value as List? ?? const [])) ?xboardAsMap(item),
];

String _dateOfEpoch(Object? value) {
  final seconds = xboardAsNullableInt(value);
  if (seconds == null || seconds <= 0) return '';
  final date = DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
  return '${date.year}-${date.month.toString().padLeft(2, '0')}'
      '-${date.day.toString().padLeft(2, '0')}';
}

/// 我的—奖励中心 (v0.2.40): one ledger, two assets （赠送天数 +
/// 赠送流量）, streak and invite progress, manual day activation,
/// notices and ledger. BestHubs is a long-term beta product, so
/// there is no beta start/end to show (server sends null).
class RewardCenterView extends ConsumerStatefulWidget {
  const RewardCenterView({super.key});

  @override
  ConsumerState<RewardCenterView> createState() => _RewardCenterViewState();
}

class _RewardCenterViewState extends ConsumerState<RewardCenterView> {
  Map<String, Object?>? _overview;
  String? _error;
  var _activating = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final overview = await ref.read(xboardProvider.notifier).rewardOverview();
      if (!mounted) return;
      setState(() {
        _overview = overview;
        _error = null;
      });
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = userFacingErrorMessage(e, context.appLocalizations),
        );
      }
    }
  }

  Future<void> _activateDays() async {
    setState(() => _activating = true);
    try {
      final result = await ref
          .read(xboardProvider.notifier)
          .rewardActivateDays(null);
      if (!mounted) return;
      final message = xboardAsString(result['message']);
      dialogs.showBanner(localizeZh(message.isEmpty ? '赠送天数已激活' : message));
      await _load();
    } catch (e) {
      if (mounted) {
        dialogs.showBanner(
          userFacingErrorMessage(e, context.appLocalizations),
          level: BannerLevel.error,
        );
      }
    } finally {
      if (mounted) setState(() => _activating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _overview;
    return Scaffold(
      title: localizeZh('奖励中心'),
      body: ListView(
        padding: context.listInsets.page().copyWith(
          top: context.sectionsTopPadding,
          bottom: 20 + context.bottomInset,
        ),
        children: [
          if (_error != null)
            generateSection(
              items: [
                DecorationListItem(
                  leading: const GlyphIcon(AppGlyphs.warning),
                  title: Text(_error!),
                  subtitle: Text(localizeZh('点按重试')),
                  onPressed: () => unawaited(_load()),
                ),
              ],
            )
          else if (d == null)
            generateSection(
              items: [DecorationListItem(title: Text(localizeZh('加载中…')))],
            )
          else ...[
            generateSection(
              title: localizeZh('内测产品 · 奖励长期有效'),
              items: [
                DecorationListItem(
                  leading: const GlyphIcon(AppGlyphs.info),
                  title: Text(
                    localizeZh(
                      'BestHubs 为内测产品，注册、邀请与连续使用奖励'
                      '为一套长期规则；赠送天数与流量不可提现、不可转让',
                    ),
                  ),
                  subtitle: Text(
                    localizeZh(
                      xboardAsString(d['feedback_notice']).isEmpty
                          ? '有问题请走帮助—工单'
                          : xboardAsString(d['feedback_notice']),
                    ),
                  ),
                ),
                for (final notice in _mapList(d['notices']))
                  DecorationListItem(
                    leading: const GlyphIcon(AppGlyphs.info),
                    title: Text(localizeZh(xboardAsString(notice['title']))),
                    subtitle: Text(localizeZh(xboardAsString(notice['body']))),
                  ),
              ],
            ),
            generateSection(
              title: localizeZh('赠送天数与流量'),
              items: [
                DecorationListItem(
                  leading: const GlyphIcon(AppGlyphs.addCircle),
                  title: Text(
                    localizeZh(
                      '剩余 ${xboardAsInt(d['remaining_days'])}天'
                      ' / ${d['remaining_gb']}GB',
                    ),
                  ),
                  subtitle: Text(
                    localizeZh(
                      '今年已获 +${xboardAsInt(d['granted_days'])}天'
                      ' +${xboardAsInt(d['granted_gb'])}GB'
                      '${xboardAsString(d['gb_nearest_expiry']).isEmpty ? '' : '；流量最近到期 ${xboardAsString(d['gb_nearest_expiry'])}'}'
                      '${xboardAsString(d['days_nearest_expiry']).isEmpty ? '' : '；天数最近到期 ${xboardAsString(d['days_nearest_expiry'])}'}',
                    ),
                  ),
                ),
                if (xboardAsInt(d['stock_gift_balance_cents']) > 0)
                  DecorationListItem(
                    leading: const GlyphIcon(AppGlyphs.exchanges),
                    title: Text(
                      localizeZh(
                        xboardAsString(d['stock_gift_balance_label']).isEmpty
                            ? '存量赠送余额（兑现中）'
                            : xboardAsString(d['stock_gift_balance_label']),
                      ),
                    ),
                    trailing: Text(
                      formatCents(xboardAsInt(d['stock_gift_balance_cents'])),
                    ),
                  ),
                DecorationListItem(
                  leading: const GlyphIcon(AppGlyphs.clock),
                  title: Text(localizeZh(_activating ? '激活中…' : '手动激活赠送天数')),
                  subtitle: Text(
                    localizeZh(
                      '有订阅时顺延订阅到期日（扣费日不变）；'
                      '无订阅时转为试用天数，激活日起算',
                    ),
                  ),
                  onPressed:
                      _activating || xboardAsInt(d['remaining_days']) <= 0
                      ? null
                      : () => unawaited(_activateDays()),
                ),
              ],
            ),
            generateSection(
              title: localizeZh('进度'),
              items: [
                DecorationListItem(
                  leading: const GlyphIcon(AppGlyphs.clock),
                  title: Text(
                    localizeZh('连续有效使用 ${xboardAsInt(d['streak'])} 天'),
                  ),
                  subtitle: Text(
                    localizeZh(
                      '7天进度 ${xboardAsInt(d['streak']).clamp(0, 7)}/7'
                      '（+7天+10GB，每年 4 次）；'
                      '30天进度 ${xboardAsInt(d['streak']).clamp(0, 30)}/30'
                      '（+30天+30GB，每年 1 次）；'
                      '有效日为连接成功且真实流量≥20MB，断日清零',
                    ),
                  ),
                ),
                DecorationListItem(
                  leading: const GlyphIcon(AppGlyphs.link),
                  title: Text(
                    localizeZh(
                      '邀请激活 ${xboardAsInt(d['invited_count'])}'
                      '/${xboardAsInt(d['invite_max'])} 人（每年）',
                    ),
                  ),
                  subtitle: Text(
                    localizeZh(
                      '好友经邀请注册并首次连接，双方各 +5GB'
                      '（被邀请人首周共 15GB，含试用 10GB/7天）；'
                      '好友首个有效使用日，双方各 +7天+10GB；'
                      '好友充值不产生分成',
                    ),
                  ),
                ),
                DecorationListItem(
                  leading: const GlyphIcon(AppGlyphs.copy),
                  title: Text(
                    localizeZh('邀请链接 ${xboardAsString(d['invite_link'])}'),
                  ),
                  subtitle: Text(
                    localizeZh(
                      '邀请码 ${xboardAsString(d['invite_code'])}，点按复制链接',
                    ),
                  ),
                  onPressed: () {
                    unawaited(dialogs.copy(xboardAsString(d['invite_link'])));
                  },
                ),
                DecorationListItem(
                  leading: const GlyphIcon(AppGlyphs.info),
                  title: Text(localizeZh('封顶使用')),
                  subtitle: Text(
                    localizeZh(
                      '本周 +${xboardAsInt(xboardAsMap(d['cap_week'])?['days'])}天'
                      ' +${xboardAsInt(xboardAsMap(d['cap_week'])?['gb'])}GB'
                      '（上限 +21天+30GB）；'
                      '本年 +${xboardAsInt(xboardAsMap(d['cap_annual'])?['days'])}天'
                      ' +${xboardAsInt(xboardAsMap(d['cap_annual'])?['gb'])}GB'
                      '（年度上限 +90天+150GB，1月1日重置）',
                    ),
                  ),
                ),
                DecorationListItem(
                  leading: const GlyphIcon(AppGlyphs.info),
                  title: Text(localizeZh('消耗顺序')),
                  subtitle: Text(
                    localizeZh(
                      '试用额度 → 赠送流量（最早到期）→ 订阅额度'
                      ' → 超额/按量扣资金余额；月费只扣资金余额',
                    ),
                  ),
                ),
              ],
            ),
            generateSection(
              title: localizeZh('奖励账本流水'),
              items: [
                if (_mapList(d['ledger']).isEmpty)
                  DecorationListItem(title: Text(localizeZh('暂无流水'))),
                for (final entry in _mapList(d['ledger']))
                  DecorationListItem(
                    title: Text(localizeZh(rewardLedgerLine(entry))),
                    subtitle: _dateOfEpoch(entry['created_at']).isEmpty
                        ? null
                        : Text(_dateOfEpoch(entry['created_at'])),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// 我的—订阅 (v0.2.40): annual subscription billed monthly from
/// the balance. While the server switch is off the page says so
/// plainly and prices are labelled as taking effect only with
/// the entry (pay-as-you-go stays at the current price).
class SubscriptionView extends ConsumerStatefulWidget {
  const SubscriptionView({super.key});

  @override
  ConsumerState<SubscriptionView> createState() => _SubscriptionViewState();
}

class _SubscriptionViewState extends ConsumerState<SubscriptionView> {
  Map<String, Object?>? _overview;
  String? _error;
  var _busy = false;
  var _confirmed = false;
  String? _selectedPlan;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final overview = await ref
          .read(xboardProvider.notifier)
          .subscriptionOverview();
      if (!mounted) return;
      setState(() {
        _overview = overview;
        _error = null;
      });
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = userFacingErrorMessage(e, context.appLocalizations),
        );
      }
    }
  }

  Future<void> _run(Future<Map<String, Object?>> Function() action) async {
    setState(() => _busy = true);
    try {
      final result = await action();
      if (!mounted) return;
      final message = xboardAsString(result['message']);
      dialogs.showBanner(localizeZh(message.isEmpty ? '已完成' : message));
      await _load();
    } catch (e) {
      if (mounted) {
        dialogs.showBanner(
          userFacingErrorMessage(e, context.appLocalizations),
          level: BannerLevel.error,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _overview;
    final entryOpen = d?['entry_open'] == true;
    final subscription = d == null ? null : xboardAsMap(d['subscription']);
    final plans = d == null
        ? const <Map<String, Object?>>[]
        : _mapList(d['plans']);
    return Scaffold(
      title: localizeZh('订阅'),
      body: ListView(
        padding: context.listInsets.page().copyWith(
          top: context.sectionsTopPadding,
          bottom: 20 + context.bottomInset,
        ),
        children: [
          if (_error != null)
            generateSection(
              items: [
                DecorationListItem(
                  leading: const GlyphIcon(AppGlyphs.warning),
                  title: Text(_error!),
                  subtitle: Text(localizeZh('点按重试')),
                  onPressed: () => unawaited(_load()),
                ),
              ],
            )
          else if (d == null)
            generateSection(
              items: [DecorationListItem(title: Text(localizeZh('加载中…')))],
            )
          else ...[
            generateSection(
              title: localizeZh('年订阅按月扣费'),
              items: [
                DecorationListItem(
                  leading: const GlyphIcon(AppGlyphs.info),
                  title: Text(
                    localizeZh(
                      entryOpen
                          ? '先充值入资金余额，开通 12 个月年订阅锁价，'
                                '按月从余额扣费；软承诺随时取消（月末生效）'
                          : '订阅待生效，尚未开放开通',
                    ),
                  ),
                  subtitle: Text(
                    localizeZh(
                      xboardAsString(d['entry_notice']).isNotEmpty
                          ? xboardAsString(d['entry_notice'])
                          : '月费只扣资金余额，不向支付宝/微信代扣；'
                                '自动续订默认关，涨价续订须重新确认',
                    ),
                  ),
                ),
                DecorationListItem(
                  leading: const GlyphIcon(AppGlyphs.exchanges),
                  title: Text(localizeZh('资金余额')),
                  trailing: Text(formatCents(xboardAsInt(d['balance_cents']))),
                ),
                ListItem.open(
                  leading: const GlyphIcon(AppGlyphs.addCircle),
                  title: Text(localizeZh('充值')),
                  subtitle: Text(localizeZh('订阅的余额来源；充 ¥500 标准档约够一年')),
                  widget: const XboardBalanceView(),
                ),
              ],
            ),
            if (subscription != null)
              generateSection(
                title: localizeZh('当前订阅'),
                items: [
                  DecorationListItem(
                    leading: const GlyphIcon(AppGlyphs.checkCircle),
                    title: Text(
                      localizeZh(
                        '${xboardAsString(subscription['plan_code'])}'
                        ' · ${xboardAsString(subscription['status'])}'
                        ' · ${formatCents(xboardAsInt(subscription['locked_monthly_cents']))}/月'
                        ' · 含 ${xboardAsInt(subscription['locked_quota_gb'])}GB',
                      ),
                    ),
                    subtitle: Text(
                      localizeZh(
                        '本期剩余额度 ${subscription['quota_remaining_gb']}GB；'
                        '下次扣费 ${_dateOfEpoch(subscription['next_charge_at'])}；'
                        '订阅到期 ${_dateOfEpoch(subscription['expires_at'])}；'
                        '余额可支撑 ${subscription['balance_support_months']} 个月；'
                        '超额 ${formatCents(xboardAsInt(subscription['locked_overage_cents_per_gb']))}/GB',
                      ),
                    ),
                  ),
                  DecorationListItem(
                    leading: const GlyphIcon(AppGlyphs.refresh),
                    title: Text(localizeZh('自动续订')),
                    subtitle: Text(localizeZh('默认关；开启且余额足才续下一个 12 个月')),
                    trailing: Switch(
                      value: subscription['auto_renew'] == true,
                      onChanged: _busy
                          ? null
                          : (value) => unawaited(
                              _run(
                                () => ref
                                    .read(xboardProvider.notifier)
                                    .subscriptionAutoRenew(value),
                              ),
                            ),
                    ),
                  ),
                  DecorationListItem(
                    leading: const GlyphIcon(AppGlyphs.close),
                    title: Text(localizeZh('取消订阅')),
                    subtitle: Text(localizeZh('当前已付月末生效，已扣不退；取消后回落按量，余额保留')),
                    onPressed: _busy
                        ? null
                        : () => unawaited(
                            _run(
                              () => ref
                                  .read(xboardProvider.notifier)
                                  .subscriptionCancel(),
                            ),
                          ),
                  ),
                  DecorationListItem(
                    leading: const GlyphIcon(AppGlyphs.refresh),
                    title: Text(localizeZh('恢复订阅')),
                    subtitle: Text(localizeZh('暂停 30 天内补足余额可恢复，剩余订阅期顺延')),
                    onPressed: _busy
                        ? null
                        : () => unawaited(
                            _run(
                              () => ref
                                  .read(xboardProvider.notifier)
                                  .subscriptionResume(),
                            ),
                          ),
                  ),
                ],
              ),
            generateSection(
              title: localizeZh(entryOpen ? '套餐（内测价）' : '套餐（内测价，生效条件见上）'),
              items: [
                for (final plan in plans)
                  DecorationListItem(
                    leading: GlyphIcon(
                      _selectedPlan == xboardAsString(plan['code'])
                          ? AppGlyphs.checkCircle
                          : AppGlyphs.info,
                    ),
                    title: Text(localizeZh(subscriptionPlanLine(plan))),
                    subtitle: Text(
                      localizeZh(
                        '设备 ${xboardAsInt(plan['device_limit'])} 台；'
                        '超额 ${formatCents(xboardAsInt(plan['overage_cents_per_gb']))}/GB；'
                        '额度不结转，节点倍率计入额度；'
                        '${xboardAsString(plan['price_note'])}',
                      ),
                    ),
                    onPressed: entryOpen
                        ? () => setState(
                            () => _selectedPlan = xboardAsString(plan['code']),
                          )
                        : null,
                  ),
                if (entryOpen && subscription == null) ...[
                  DecorationListItem(
                    leading: const GlyphIcon(AppGlyphs.info),
                    title: Text(localizeZh('我已确认月费、扣费日、含额度、超额单价与取消规则')),
                    trailing: Switch(
                      value: _confirmed,
                      onChanged: (value) => setState(() => _confirmed = value),
                    ),
                  ),
                  DecorationListItem(
                    leading: const GlyphIcon(AppGlyphs.addCircle),
                    title: Text(localizeZh(_busy ? '开通中…' : '开通订阅')),
                    subtitle: Text(
                      localizeZh(
                        '开通当天扣首月，此后每月同一天扣余额并刷新额度；'
                        '余额不足进 7 天宽限，不产生欠费',
                      ),
                    ),
                    onPressed: _busy || !_confirmed || _selectedPlan == null
                        ? null
                        : () => unawaited(
                            _run(
                              () => ref
                                  .read(xboardProvider.notifier)
                                  .subscriptionOpen(
                                    _selectedPlan!,
                                    confirmed: _confirmed,
                                  ),
                            ),
                          ),
                  ),
                ],
              ],
            ),
            if (_mapList(d['charges']).isNotEmpty)
              generateSection(
                title: localizeZh('扣费记录'),
                items: [
                  for (final charge in _mapList(d['charges']))
                    DecorationListItem(
                      title: Text(
                        localizeZh(
                          '第 ${xboardAsInt(charge['period_no'])} 期'
                          ' · ${xboardAsString(charge['status'])}'
                          ' · ${formatCents(xboardAsInt(charge['amount_cents']))}',
                        ),
                      ),
                      subtitle: Text(
                        [
                          _dateOfEpoch(charge['created_at']),
                          xboardAsString(charge['failure_reason']),
                        ].where((part) => part.isNotEmpty).join(' · '),
                      ),
                    ),
                ],
              ),
          ],
        ],
      ),
    );
  }
}
