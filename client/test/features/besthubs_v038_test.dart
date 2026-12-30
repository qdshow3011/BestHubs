import 'package:flutter_test/flutter_test.dart';
import 'package:shtong/features/xboard/balance_view.dart';
import 'package:shtong/features/xboard/models.dart';

void main() {
  const methods = [
    XboardPaymentMethod(
      id: 1,
      name: '支付宝',
      payType: 'alipay',
      mode: 'web',
    ),
    XboardPaymentMethod(
      id: 2,
      name: '微信扫码支付',
      payType: 'wxpay',
      mode: 'qr',
    ),
    XboardPaymentMethod(
      id: 3,
      name: '微信APP支付',
      payType: 'wxapp',
      mode: 'app',
    ),
  ];

  test('phone shows only WeChat APP, desktop only website and scan', () {
    expect(
      visiblePaymentMethods(methods, isPhone: true).map((m) => m.id),
      [3],
    );
    expect(
      visiblePaymentMethods(methods, isPhone: false).map((m) => m.id),
      [1, 2],
    );
  });

  test('older panel without pay_type keeps list as sent', () {
    const legacy = [XboardPaymentMethod(id: 1, name: '支付宝')];
    expect(visiblePaymentMethods(legacy, isPhone: true), legacy);
  });

  test('type 2 checkout parses seven WeChat APP params', () {
    final result = XboardCheckoutResult.fromJson({
      'type': 2,
      'trade_no': 'T1',
      'data': {
        'appid': 'wx123',
        'partnerid': '1900000109',
        'prepayid': 'wxprepay',
        'package': 'Sign=WXPay',
        'noncestr': 'nonce',
        'timestamp': '1798620000',
        'sign': 'SIGN',
      },
    });
    expect(result.isWeChatApp, isTrue);
    expect(result.isInsufficientBalance, isFalse);
    expect(result.wxAppParams?['appid'], 'wx123');
    expect(result.paymentUrl, isNull);
    expect(result.paymentCode, isNull);
  });

  test('half wx params never launch, shortfall still parses', () {
    final half = XboardCheckoutResult.fromJson({
      'type': 2,
      'data': {'appid': 'wx123'},
    });
    expect(half.wxAppParams, isNull);
    expect(half.isWeChatApp, isFalse);
    final short = XboardCheckoutResult.fromJson({
      'type': 2,
      'data': {'shortfall': 500, 'balance': 100},
    });
    expect(short.isInsufficientBalance, isTrue);
    expect(short.shortfall, 500);
  });

  test('wx app prompt four states without scan wording', () {
    expect(
      wxAppPayStatusPromptText(0, timedOut: false),
      contains('微信完成支付'),
    );
    expect(
      wxAppPayStatusPromptText(0, timedOut: false),
      isNot(contains('扫码')),
    );
    expect(
      wxAppPayStatusPromptText(1, timedOut: false),
      contains('支付成功'),
    );
    expect(wxAppPayStatusPromptText(2, timedOut: false), contains('已取消'));
    expect(
      wxAppPayStatusPromptText(0, timedOut: true),
      contains('继续确认'),
    );
  });
}
