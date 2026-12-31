import 'package:flutter_test/flutter_test.dart';
import 'package:shtong/features/quick_connect/logic.dart';
import 'package:shtong/features/xboard/alipay_webview.dart';
import 'package:shtong/features/xboard/balance_view.dart';
import 'package:shtong/features/xboard/beta_view.dart';
import 'package:shtong/features/xboard/models.dart';

void main() {
  const methods = [
    XboardPaymentMethod(id: 1, name: '支付宝', payType: 'alipay', mode: 'web'),
    XboardPaymentMethod(id: 2, name: '微信扫码支付', payType: 'wxpay', mode: 'qr'),
    XboardPaymentMethod(id: 3, name: '微信APP支付', payType: 'wxapp', mode: 'app'),
    XboardPaymentMethod(
      id: 4,
      name: '支付宝APP支付',
      payType: 'aliapp',
      mode: 'app',
    ),
  ];

  test('phone recharge shows WeChat APP plus Alipay APP only (v0.2.41)', () {
    final visible = visiblePaymentMethods(methods, isPhone: true);
    expect(visible.map((m) => m.id), [3, 4]);
    expect(visible.map((m) => paymentMethodLabel(m, isPhone: true)), [
      '微信APP支付',
      '支付宝APP支付',
    ]);
    expect(visiblePaymentMethods(methods, isPhone: false).map((m) => m.id), [
      1,
      2,
    ]);
  });

  test('type 3 checkout parses Alipay form and return marker', () {
    final result = XboardCheckoutResult.fromJson({
      'type': 3,
      'trade_no': 'T9',
      'pay_type': 'alipay',
      'mode': 'webview_form',
      'return_marker': '/recharge?out_trade_no=T9',
      'return_url': 'https://getbesthubs.com/recharge?out_trade_no=T9',
      'data': {
        'action': 'https://openapi.alipay.com/gateway.do',
        'fields': {'app_id': '2021000', 'sign': 'SIGN', 'total_amount': '1.00'},
      },
    });
    expect(result.isAlipayWebView, isTrue);
    expect(result.alipayForm?.action, 'https://openapi.alipay.com/gateway.do');
    expect(result.alipayForm?.fields['sign'], 'SIGN');
    expect(result.returnMarker, '/recharge?out_trade_no=T9');
    expect(result.paymentUrl, isNull);
    expect(result.paymentCode, isNull);
  });

  test('half Alipay form never loads', () {
    final half = XboardCheckoutResult.fromJson({
      'type': 3,
      'data': {
        'action': 'http://example.com/pay',
        'fields': <String, Object?>{},
      },
    });
    expect(half.alipayForm, isNull);
  });

  test('form html auto-submits and escapes field values', () {
    final html = alipayFormHtml('https://openapi.alipay.com/gateway.do', {
      'biz_content': '{"a":"b&c"}',
    });
    expect(html, contains('method="post"'));
    expect(html, contains('submit()'));
    expect(html, contains('&amp;c'));
    expect(html, isNot(contains('b&c')));
  });

  test('fallback url carries the signed fields', () {
    final url = alipayFallbackUrl('https://openapi.alipay.com/gateway.do', {
      'app_id': '2021000',
      'sign': 'a+b=',
    });
    expect(url, startsWith('https://openapi.alipay.com/gateway.do?'));
    expect(Uri.parse(url).queryParameters['sign'], 'a+b=');
  });

  test('return marker and external schemes are recognised', () {
    expect(
      isAlipayReturnUrl(
        'https://getbesthubs.com/recharge?out_trade_no=T9',
        '/recharge?out_trade_no=T9',
      ),
      isTrue,
    );
    expect(
      isAlipayReturnUrl('https://mclient.alipay.com/home', '/recharge?x=1'),
      isFalse,
    );
    expect(isExternalAppScheme('alipays://platformapi/startapp'), isTrue);
    expect(isExternalAppScheme('intent://x#Intent;scheme=alipays;end'), isTrue);
    expect(isExternalAppScheme('https://mclient.alipay.com/'), isFalse);
    expect(
      intentToSchemeUrl(
        'intent://platformapi/startapp?appId=1'
        '#Intent;scheme=alipays;package=com.eg.android.AlipayGphone;end',
      ),
      'alipays://platformapi/startapp?appId=1',
    );
  });

  test('alipay prompt four states without scan wording', () {
    expect(alipayPayStatusPromptText(0, timedOut: false), contains('支付宝收银台'));
    expect(
      alipayPayStatusPromptText(0, timedOut: false),
      isNot(contains('扫码')),
    );
    expect(alipayPayStatusPromptText(1, timedOut: false), contains('支付成功'));
    expect(alipayPayStatusPromptText(2, timedOut: false), contains('已取消'));
    expect(alipayPayStatusPromptText(0, timedOut: true), contains('继续确认'));
  });

  test('reward ledger and subscription plan lines', () {
    expect(
      rewardLedgerLine({'kind': 'gb', 'delta': 5.0, 'remark': '邀请好友注册首连奖励'}),
      contains('流量账 +5.0GB'),
    );
    expect(
      rewardLedgerLine({'kind': 'days', 'delta': -7, 'remark': '赠送天数激活兑现'}),
      contains('天数账 -7天'),
    );
    final line = subscriptionPlanLine({
      'name': '标准',
      'monthly_cents': 3800,
      'quota_gb': 100,
      'per_gb_yuan': 0.38,
      'threshold_cents': 11400,
    });
    expect(line, '标准 ¥38/月 · 100GB，超额 ¥0.80/GB');
  });

  test('renamed nodes stay distinct, duplicate names merge once', () {
    final catalog = buildNodeCatalog(
      groups: const [],
      selectedMap: const {},
      panelNodes: const [
        XboardNode(id: 1, name: '日本-东京 · 入口甲', rate: 1),
        XboardNode(id: 2, name: '日本-东京 · 入口乙', rate: 1),
        XboardNode(id: 3, name: '日本-东京 · 入口甲', rate: 1),
      ],
    );
    expect(catalog.map((node) => node.name), ['日本-东京 · 入口甲', '日本-东京 · 入口乙']);
  });
}
