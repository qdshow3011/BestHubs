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

import 'alipay_webview.dart';
import 'models.dart';
import 'wechat_pay.dart';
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

/// Payment status prompt shown at the QR code, same wording and
/// states as the personal centre. Server order status is 0 pending,
/// 1 paid, 2 cancelled; there is no expired status, so a polling
/// timeout only says unconfirmed / possibly expired.
String payStatusPromptText(int? status, {required bool timedOut}) {
  if (status == 1) return '支付成功，已到账，正在刷新页面…';
  if (status == 2) return '该充值单已取消，未扣款，可重新发起支付。';
  if (timedOut) {
    return '长时间未确认到账，订单可能已过期。如已付款请点「继续确认」，未付款请重新发起支付。';
  }
  return '等待支付…请扫码完成支付，本页自动确认到账。';
}

/// Same four states for WeChat APP payment, without scan wording.
String wxAppPayStatusPromptText(int? status, {required bool timedOut}) {
  if (status == 1 || status == 2 || timedOut) {
    return payStatusPromptText(status, timedOut: timedOut);
  }
  return '等待支付…请在微信完成支付，返回后本页自动确认到账。';
}

/// Same four states for Alipay web payment in the app WebView.
String alipayPayStatusPromptText(int? status, {required bool timedOut}) {
  if (status == 1 || status == 2 || timedOut) {
    return payStatusPromptText(status, timedOut: timedOut);
  }
  return '等待支付…请在支付宝收银台完成支付，返回后本页自动确认到账。';
}

/// Platform tag the server filters payment methods by.
String get paymentPlatformTag => system.isIOS
    ? 'ios'
    : system.isAndroid
    ? 'android'
    : 'desktop';

bool get isPhonePlatform => system.isIOS || system.isAndroid;

/// The QR code, payment link and status check a checkout or recharge
/// result leads to, shared by the order and balance screens.
/// Type 0 shows the QR code only; type 1 offers the external jump
/// plus copying the link. The live payment status sits directly
/// under the QR code and updates as polling confirms the order.
class XboardPaymentResultSection extends StatelessWidget {
  const XboardPaymentResultSection({
    super.key,
    required this.checkout,
    this.status,
    this.timedOut = false,
    this.onCheck,
    this.onRecheck,
    this.onReopenAlipay,
  });

  final XboardCheckoutResult checkout;
  final int? status;
  final bool timedOut;
  final VoidCallback? onCheck;
  final VoidCallback? onRecheck;
  final VoidCallback? onReopenAlipay;

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final paymentUrl = checkout.paymentUrl;
    final paymentCode = checkout.paymentCode;
    final effectiveStatus = checkout.isPaid ? 1 : status;
    return generateSection(
      title: appLocalizations.xboardOrderPay,
      items: [
        if (paymentCode != null && QrCodeView.fits(paymentCode))
          Center(child: QrCodeView(data: paymentCode)),
        if (paymentCode != null)
          DecorationListItem(
            leading: const GlyphIcon(AppGlyphs.info),
            title: Text(localizeZh('请使用支付应用扫码完成支付')),
          ),
        DecorationListItem(
          leading: GlyphIcon(
            effectiveStatus == 1
                ? AppGlyphs.checkCircle
                : effectiveStatus == 2 || timedOut
                ? AppGlyphs.warning
                : AppGlyphs.refresh,
          ),
          title: Text(
            localizeZh(
              checkout.isWeChatApp
                  ? wxAppPayStatusPromptText(
                      effectiveStatus,
                      timedOut: timedOut,
                    )
                  : checkout.isAlipayWebView
                  ? alipayPayStatusPromptText(
                      effectiveStatus,
                      timedOut: timedOut,
                    )
                  : payStatusPromptText(effectiveStatus, timedOut: timedOut),
            ),
          ),
        ),
        if (timedOut && effectiveStatus != 1 && effectiveStatus != 2)
          DecorationListItem(
            leading: const GlyphIcon(AppGlyphs.refresh),
            title: Text(localizeZh('继续确认')),
            onPressed: onRecheck,
          ),
        if (checkout.isAlipayWebView && onReopenAlipay != null)
          DecorationListItem(
            leading: const GlyphIcon(AppGlyphs.openExternal),
            title: Text(localizeZh('打开支付宝收银台')),
            subtitle: Text(localizeZh('在 App 内直接打开，支付后自动返回本页刷新')),
            onPressed: onReopenAlipay,
          ),
        if (paymentUrl != null && !checkout.isAlipayWebView)
          DecorationListItem(
            leading: const GlyphIcon(AppGlyphs.openExternal),
            title: Text(appLocalizations.xboardOpenPayment),
            subtitle: Text(paymentUrl),
            onPressed: () {
              unawaited(openPaymentLink(paymentUrl));
            },
          ),
        if (paymentUrl != null && !checkout.isAlipayWebView)
          DecorationListItem(
            leading: const GlyphIcon(AppGlyphs.copy),
            title: Text(appLocalizations.xboardCopyPaymentLink),
            onPressed: () {
              unawaited(dialogs.copy(paymentUrl));
            },
          ),
        if (!checkout.isPaid &&
            effectiveStatus != 1 &&
            effectiveStatus != 2 &&
            !timedOut &&
            onCheck != null)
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
  var _timedOut = false;
  var _busy = false;
  var _checking = false;
  Timer? _pollTimer;
  Timer? _successTimer;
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
    unawaited(
      notifier
          .refreshPaymentMethods(platform: paymentPlatformTag)
          .catchError((Object _) {}),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pollTimer?.cancel();
    _successTimer?.cancel();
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
          .recharge(amount, method.id, platform: paymentPlatformTag);
      if (!mounted) return;
      setState(() {
        _checkout = result;
        _status = result.isPaid ? 1 : 0;
        _timedOut = false;
      });
      if (result.isPaid) {
        await ref.read(xboardProvider.notifier).refreshBalance();
        _scheduleSuccessReturn();
        return;
      }
      _startPolling();
      // Type 3 (and type 1 webview) opens the Alipay cashier in
      // the app WebView on phones; type 2 launches WeChat; other
      // type 1 jumps out; type 0 stays here showing the QR code.
      if (result.isAlipayWebView && isPhonePlatform) {
        await _openAlipayCashier(result);
        return;
      }
      final wxParams = result.wxAppParams;
      if (wxParams != null) {
        final error = await launchWeChatAppPay(wxParams);
        if (error != null && mounted) {
          await dialogs.showAlert(
            title: context.appLocalizations.tip,
            message: TextSpan(text: localizeZh(error)),
          );
        }
        return;
      }
      final url = result.paymentUrl;
      if (url != null) {
        await openPaymentLink(url);
      }
    });
  }

  /// Alipay cashier inside the app: form payload submitted by
  /// the WebView, return marker closes it, then the order is
  /// checked at once and polling refreshes the four states.
  Future<void> _openAlipayCashier(XboardCheckoutResult result) async {
    final form = result.alipayForm;
    if (form == null && result.paymentUrl == null) {
      await dialogs.showAlert(
        title: context.appLocalizations.tip,
        message: TextSpan(text: localizeZh('支付发起失败，请稍后重试')),
      );
      return;
    }
    await BaseNavigator.push(
      context,
      AlipayWebViewPage(
        formAction: form?.action,
        formFields: form?.fields ?? const {},
        payUrl: form == null ? result.paymentUrl : null,
        returnMarker: result.returnMarker,
      ),
    );
    if (!mounted) return;
    await _check(silent: true);
    if (_status != 1 && _status != 2) _startPolling();
  }

  /// Same rhythm as the personal centre: check every 3 seconds for
  /// up to 5 minutes, then stop and prompt unconfirmed / possibly
  /// expired with continue-confirm and re-initiate entries.
  void _startPolling() {
    _pollTimer?.cancel();
    _pollCount = 0;
    if (_timedOut) setState(() => _timedOut = false);
    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      _pollCount++;
      if (_status == 1 || _status == 2) {
        _pollTimer?.cancel();
        return;
      }
      if (_pollCount > 100) {
        _pollTimer?.cancel();
        if (mounted) setState(() => _timedOut = true);
        return;
      }
      unawaited(_check(silent: true));
    });
  }

  /// Success is prompted at the QR code first; only after a short
  /// dwell does the page refresh back to the recharge form with the
  /// updated balance, never jumping away without the prompt.
  void _scheduleSuccessReturn() {
    _successTimer?.cancel();
    _successTimer = Timer(const Duration(seconds: 2), () {
      if (!mounted || _status != 1) return;
      setState(() {
        _checkout = null;
        _status = null;
        _timedOut = false;
      });
      unawaited(
        ref
            .read(xboardProvider.notifier)
            .refreshBalance()
            .catchError((Object _) {}),
      );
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
      setState(() {
        _status = status;
        if (status == 1 || status == 2) _timedOut = false;
      });
      if (status == 1 || status == 2) {
        _pollTimer?.cancel();
      }
      await notifier.refreshBalance();
      if (status == 1) _scheduleSuccessReturn();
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
                  for (final method in visiblePaymentMethods(
                    state.paymentMethods,
                    isPhone: isPhonePlatform,
                  ))
                    DecorationListItem(
                      leading: const GlyphIcon(AppGlyphs.exchanges),
                      title: Text(
                        localizeZh(
                          paymentMethodLabel(method, isPhone: isPhonePlatform),
                        ),
                      ),
                      subtitle: Text(
                        localizeZh(
                          method.isWeChatApp
                              ? '跳转微信完成支付，返回后自动确认到账'
                              : method.isAlipay && isPhonePlatform
                              ? '在 App 内直接打开支付宝收银台，支付后自动返回刷新'
                              : method.isWeChatScan
                              ? '扫码完成支付，本页自动确认到账'
                              : '打开支付页面完成支付',
                        ),
                      ),
                      trailing: amount > 0 ? Text(formatCents(amount)) : null,
                      onPressed: _busy ? null : () => _rechargeWith(method),
                    ),
                  if (visiblePaymentMethods(
                    state.paymentMethods,
                    isPhone: isPhonePlatform,
                  ).isEmpty)
                    DecorationListItem(
                      title: Text(appLocalizations.xboardPaymentMethod),
                      subtitle: Text(localizeZh('暂无可用支付方式，点击重试')),
                      onPressed: () {
                        unawaited(
                          globalState.safeRun(
                            () => ref
                                .read(xboardProvider.notifier)
                                .refreshPaymentMethods(
                                  platform: paymentPlatformTag,
                                ),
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
                status: _status,
                timedOut: _timedOut,
                onCheck: _busy ? null : () => unawaited(_check()),
                onRecheck: _busy ? null : _startPolling,
                onReopenAlipay: _busy
                    ? null
                    : () => unawaited(_openAlipayCashier(checkout)),
              ),
              generateSection(
                items: [
                  DecorationListItem(
                    leading: const GlyphIcon(AppGlyphs.addCircle),
                    title: Text(appLocalizations.xboardRecharge),
                    onPressed: () => setState(() {
                      _pollTimer?.cancel();
                      _successTimer?.cancel();
                      _checkout = null;
                      _status = null;
                      _timedOut = false;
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
