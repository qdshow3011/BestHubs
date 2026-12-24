import 'dart:async';

import 'package:shtong/common/common.dart';
import 'package:shtong/features/form/form.dart';
import 'package:shtong/state.dart';
import 'package:shtong/ui/icons/icons.dart';
import 'package:shtong/ui/ui.dart';
import 'package:shtong/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import 'models.dart';
import 'state.dart';
import 'view.dart';

/// Opens a type 1 payment link externally; a failed launch is told
/// to the user with the copy-link fallback instead of failing
/// silently. Type 0 QR payloads never come through here.
Future<void> openPaymentLink(String url) async {
  var launched = false;
  try {
    launched = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
  } catch (_) {
    launched = false;
  }
  if (!launched) {
    await dialogs.showAlert(
      title: currentAppLocalizations.tip,
      message: TextSpan(text: localizeZh('无法打开支付链接，请复制链接后在浏览器中打开')),
    );
  }
}

/// The QR code, payment link and status check a checkout or recharge
/// result leads to, shared by the order and balance screens.
/// Type 0 shows the QR code only; type 1 offers the external jump
/// plus copying the link.
class XboardPaymentResultSection extends StatelessWidget {
  const XboardPaymentResultSection({
    super.key,
    required this.checkout,
    this.onCheck,
  });

  final XboardCheckoutResult checkout;
  final VoidCallback? onCheck;

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final paymentUrl = checkout.paymentUrl;
    final paymentCode = checkout.paymentCode;
    return generateSection(
      title: appLocalizations.xboardOrderPay,
      items: [
        if (checkout.isPaid)
          DecorationListItem(
            leading: const GlyphIcon(AppGlyphs.checkCircle),
            title: Text(appLocalizations.xboardOrderPaid),
          ),
        if (paymentCode != null && QrCodeView.fits(paymentCode))
          Center(child: QrCodeView(data: paymentCode)),
        if (paymentCode != null)
          DecorationListItem(
            leading: const GlyphIcon(AppGlyphs.info),
            title: Text(localizeZh('请使用支付应用扫码完成支付')),
          ),
        if (paymentUrl != null)
          DecorationListItem(
            leading: const GlyphIcon(AppGlyphs.openExternal),
            title: Text(appLocalizations.xboardOpenPayment),
            subtitle: Text(paymentUrl),
            onPressed: () {
              unawaited(openPaymentLink(paymentUrl));
            },
          ),
        if (paymentUrl != null)
          DecorationListItem(
            leading: const GlyphIcon(AppGlyphs.copy),
            title: Text(appLocalizations.xboardCopyPaymentLink),
            onPressed: () {
              unawaited(dialogs.copy(paymentUrl));
            },
          ),
        if (!checkout.isPaid && onCheck != null)
          DecorationListItem(
            leading: const GlyphIcon(AppGlyphs.refresh),
            title: Text(appLocalizations.xboardOrderCheck),
            onPressed: onCheck,
          ),
      ],
    );
  }
}

class XboardBalanceView extends ConsumerStatefulWidget {
  const XboardBalanceView({super.key, this.initialAmountCents});

  /// Prefills the custom amount, as the shortfall of an order does.
  final int? initialAmountCents;

  @override
  ConsumerState<XboardBalanceView> createState() => _XboardBalanceViewState();
}

class _XboardBalanceViewState extends ConsumerState<XboardBalanceView>
    with WidgetsBindingObserver {
  late final TextEditingController _amountController;
  int? _selectedCents;
  XboardCheckoutResult? _checkout;
  int? _status;
  var _busy = false;
  var _checking = false;
  Timer? _pollTimer;
  var _pollCount = 0;

  /// Quick tiers come from the server pricing block only; before it
  /// syncs there are no invented tiers, just the custom amount.
  List<int> get _quickAmounts =>
      ref.read(xboardProvider).pricing?.rechargeTiersCents ?? const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final initial = widget.initialAmountCents;
    _amountController = TextEditingController(
      text: initial == null ? '' : (initial / 100).toStringAsFixed(2),
    );
    final tiers = _quickAmounts;
    _selectedCents = initial == null && tiers.isNotEmpty ? tiers.first : null;
    unawaited(_bootstrap());
  }

  Future<void> _bootstrap() async {
    final notifier = ref.read(xboardProvider.notifier);
    await notifier.init().catchError((Object _) {});
    if (!mounted || !ref.read(xboardProvider).authed) return;
    unawaited(notifier.refreshBalance().catchError((Object _) {}));
    unawaited(notifier.refreshPaymentMethods().catchError((Object _) {}));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pollTimer?.cancel();
    _amountController.dispose();
    super.dispose();
  }

  /// Returning from the payment app checks the order at once.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_check(silent: true));
    }
  }

  int? get _amountCents =>
      _selectedCents ?? xboardYuanToCents(_amountController.text);

  Future<void> _run(Future<void> Function() run) async {
    setState(() => _busy = true);
    try {
      await run();
    } catch (e) {
      if (mounted) {
        await dialogs.showAlert(
          title: context.appLocalizations.tip,
          message: TextSpan(
            text: userFacingErrorMessage(e, context.appLocalizations),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _guideToLogin() async {
    await BaseNavigator.push(context, const XboardView());
    if (!mounted) return;
    if (ref.read(xboardProvider).authed) {
      await _bootstrap();
    }
  }

  Future<void> _rechargeWith(XboardPaymentMethod method) async {
    if (!ref.read(xboardProvider).authed) {
      await _guideToLogin();
      return;
    }
    final amount = _amountCents;
    // Any positive custom amount is accepted; the pricing block's
    // amount is a suggestion shown on screen, not a client floor.
    if (amount == null || amount <= 0) {
      await dialogs.showAlert(
        title: context.appLocalizations.tip,
        message: TextSpan(text: localizeZh('请输入大于 0 的充值金额')),
      );
      return;
    }
    await _run(() async {
      final result = await ref
          .read(xboardProvider.notifier)
          .recharge(amount, method.id);
      if (!mounted) return;
      setState(() {
        _checkout = result;
        _status = result.isPaid ? 1 : 0;
      });
      if (result.isPaid) {
        await ref.read(xboardProvider.notifier).refreshBalance();
        return;
      }
      _startPolling();
      // Type 1 jumps out to the payment page; type 0 stays here
      // showing the QR code.
      final url = result.paymentUrl;
      if (url != null) {
        await openPaymentLink(url);
      }
    });
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollCount = 0;
    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      _pollCount++;
      if (_pollCount > 40 || _status == 1 || _status == 2) {
        _pollTimer?.cancel();
        return;
      }
      unawaited(_check(silent: true));
    });
  }

  Future<void> _check({bool silent = false}) async {
    final tradeNo = _checkout?.tradeNo ?? '';
    if (tradeNo.isEmpty || _checking || _status == 1 || _status == 2) {
      return;
    }
    _checking = true;
    try {
      final notifier = ref.read(xboardProvider.notifier);
      final status = await notifier.checkRecharge(tradeNo);
      if (!mounted) return;
      setState(() => _status = status);
      if (status == 1 || status == 2) {
        _pollTimer?.cancel();
      }
      await notifier.refreshBalance();
    } catch (e) {
      if (!silent && mounted) {
        await dialogs.showAlert(
          title: context.appLocalizations.tip,
          message: TextSpan(
            text: userFacingErrorMessage(e, context.appLocalizations),
          ),
        );
      }
    } finally {
      _checking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final state = ref.watch(xboardProvider);
    // Select the first server tier once pricing lands, if the user
    // has not picked or typed an amount yet.
    ref.listen(xboardProvider.select((s) => s.pricing), (_, pricing) {
      final tiers = pricing?.rechargeTiersCents ?? const <int>[];
      if (tiers.isNotEmpty &&
          _selectedCents == null &&
          _amountController.text.isEmpty &&
          widget.initialAmountCents == null &&
          mounted) {
        setState(() => _selectedCents = tiers.first);
      }
    });
    final balance = state.balanceInfo?.balance ?? state.userInfo?.balance;
    final logs = state.balanceInfo?.logs ?? const <XboardBalanceLog>[];
    final checkout = _checkout;
    final amount = _amountCents ?? 0;
    final suggestedCents = state.pricing?.minRechargeCents;
    return Scaffold(
      title: appLocalizations.xboardRecharge,
      isLoading: _busy || state.busy,
      iconActions: [
        IconButtonData(
          glyph: AppGlyphs.refresh,
          tooltip: appLocalizations.xboardRefresh,
          isLoading: state.busy,
          onPressed: () {
            unawaited(
              globalState.safeRun(
                () => ref.read(xboardProvider.notifier).refreshBalance(),
                silence: false,
                title: appLocalizations.xboardBalance,
              ),
            );
          },
        ),
      ],
      body: ListView(
        padding: context.listInsets.page().copyWith(
          top: context.sectionsTopPadding,
          bottom: 20 + context.bottomInset,
        ),
        children: [
          generateSection(
            title: appLocalizations.xboardBalance,
            items: [
              DecorationListItem(
                title: Text(appLocalizations.xboardBalance),
                trailing: Text(balance == null ? '-' : formatCents(balance)),
              ),
              if (_status == 1)
                DecorationListItem(
                  leading: const GlyphIcon(AppGlyphs.checkCircle),
                  title: Text(appLocalizations.xboardOrderPaid),
                ),
              if (_status == 2)
                DecorationListItem(
                  leading: const GlyphIcon(AppGlyphs.close),
                  title: Text(localizeZh('该充值单已取消')),
                ),
              if (_status == 0 && checkout != null)
                DecorationListItem(
                  leading: const GlyphIcon(AppGlyphs.info),
                  title: Text(localizeZh('待支付，支付完成后将自动确认到账')),
                ),
            ],
          ),
          if (!state.authed)
            generateSection(
              items: [
                DecorationListItem(
                  leading: const GlyphIcon(AppGlyphs.account),
                  title: Text(appLocalizations.registerOrLogin),
                  subtitle: Text(localizeZh('充值前请先登录账号')),
                  trailing: const GlyphIcon(AppGlyphs.chevronForward),
                  onPressed: () => unawaited(_guideToLogin()),
                ),
              ],
            )
          else ...[
            if (isPureVpnFlavor)
              generateSection(
                items: [
                  DecorationListItem(
                    leading: const GlyphIcon(AppGlyphs.lock),
                    title: Text(localizeZh(pureVpnPrivacyTitle)),
                    subtitle: Text(
                      localizeZh(
                        '购买前明示：我们收集账号、余额流水、所选节点、连接时间、'
                        '客户端统计的流量字节数、延迟测试与设备标识，用于登录、'
                        '连接、计费与设备上限；不收集浏览内容，不向第三方出售、'
                        '使用或披露你的数据。全文见「我的—$pureVpnPrivacyTitle」。',
                      ),
                    ),
                  ),
                ],
              ),
            generateSection(
              items: [
                DecorationListItem(
                  title: Text(
                    localizeZh(xboardTrafficPriceLine(state.pricing)),
                  ),
                  subtitle: Text(
                    localizeZh(
                      suggestedCents != null && suggestedCents > 0
                          ? '建议充值 ${formatCents(suggestedCents)} 以上，自定义金额任意正数'
                          : '自定义金额任意正数',
                    ),
                  ),
                ),
              ],
            ),
            if (checkout == null) ...[
              generateSection(
                title: appLocalizations.xboardRechargeAmount,
                items: [
                  for (final cents in _quickAmounts)
                    DecorationListItem(
                      title: Text(formatCents(cents)),
                      subtitle: state.pricing?.hkdOfCents(cents) == null
                          ? null
                          : Text(
                              localizeZh(
                                '约 HK\$${state.pricing!.hkdOfCents(cents)!.toStringAsFixed(2)}（港币汇算）',
                              ),
                            ),
                      trailing: _selectedCents == cents
                          ? const GlyphIcon(AppGlyphs.check)
                          : null,
                      onPressed: () => setState(() => _selectedCents = cents),
                    ),
                  FormRow(
                    title: appLocalizations.xboardCustomAmount,
                    trailing: FormRowTextField(
                      controller: _amountController,
                      hintText: '0.00',
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      textInputAction: TextInputAction.done,
                      autocorrect: false,
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                      ],
                      onChanged: (_) => setState(() => _selectedCents = null),
                    ),
                  ),
                ],
              ),
              generateSection(
                title: appLocalizations.xboardPaymentMethod,
                items: [
                  for (final method in state.paymentMethods)
                    DecorationListItem(
                      leading: const GlyphIcon(AppGlyphs.exchanges),
                      title: Text(method.name),
                      trailing: amount > 0 ? Text(formatCents(amount)) : null,
                      onPressed: _busy ? null : () => _rechargeWith(method),
                    ),
                  if (state.paymentMethods.isEmpty)
                    DecorationListItem(
                      title: Text(appLocalizations.xboardPaymentMethod),
                      subtitle: Text(localizeZh('暂无可用支付方式，点击重试')),
                      onPressed: () {
                        unawaited(
                          globalState.safeRun(
                            () => ref
                                .read(xboardProvider.notifier)
                                .refreshPaymentMethods(),
                            silence: false,
                            title: appLocalizations.xboardPaymentMethod,
                          ),
                        );
                      },
                    ),
                ],
              ),
            ] else ...[
              XboardPaymentResultSection(
                checkout: checkout,
                onCheck: _busy ? null : () => unawaited(_check()),
              ),
              generateSection(
                items: [
                  DecorationListItem(
                    leading: const GlyphIcon(AppGlyphs.addCircle),
                    title: Text(appLocalizations.xboardRecharge),
                    onPressed: () => setState(() {
                      _pollTimer?.cancel();
                      _checkout = null;
                      _status = null;
                    }),
                  ),
                ],
              ),
            ],
          ],
          generateSection(
            title: appLocalizations.xboardBalanceLogs,
            items: [
              if (logs.isEmpty)
                DecorationListItem(
                  title: Text(appLocalizations.xboardBalanceLogsEmpty),
                ),
              for (final log in logs)
                DecorationListItem(
                  title: Text(
                    log.remark.isNotEmpty
                        ? log.remark
                        : log.type.isNotEmpty
                        ? log.type
                        : log.tradeNo,
                  ),
                  subtitle: Text(
                    [
                      if (log.createdAt > 0)
                        DateTime.fromMillisecondsSinceEpoch(
                          log.createdAt * 1000,
                        ).show,
                      '${appLocalizations.xboardBalance} '
                          '${formatCents(log.balanceAfter)}',
                    ].join(' · '),
                  ),
                  trailing: Text(formatSignedCents(log.amount)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
