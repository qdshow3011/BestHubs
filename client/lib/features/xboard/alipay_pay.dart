import 'package:tobias/tobias.dart';

/// Universal link registered for the app; the server hosts the
/// apple-app-site-association for this domain (same link WeChat
/// returns through). Alipay needs it to resume the app on iOS.
const alipayUniversalLink = 'https://getbesthubs.com/app/';

/// URL scheme registered in Info.plist for the Alipay return.
const alipayUrlScheme = 'besthubsalipay';

final _tobias = Tobias();

/// app_id carried by a signed orderStr, for SDK registration;
/// null when absent (registration is optional for payment).
String? alipayAppIdOf(String orderStr) {
  for (final pair in orderStr.split('&')) {
    final eq = pair.indexOf('=');
    if (eq <= 0) continue;
    if (pair.substring(0, eq) == 'app_id') {
      final value = Uri.decodeComponent(pair.substring(eq + 1));
      return value.isEmpty ? null : value;
    }
  }
  return null;
}

/// Whether an SDK result must only be resolved by order query,
/// never by placing a second order (8000 processing, 6004
/// unknown result).
bool alipayResultNeedsOrderQuery(Object? resultStatus) =>
    '$resultStatus' == '8000' || '$resultStatus' == '6004';

/// User-facing outcome of an Alipay SDK result, always naming
/// the resultStatus (and memo when the SDK sends one) instead
/// of a generic cannot-connect line (v0.2.42). Null only for
/// 9000 success; paid truth still comes from order polling.
String? alipayResultMessage(Object? resultStatus, {Object? memo}) {
  final status = '$resultStatus';
  final memoText = memo == null ? '' : '$memo'.trim();
  final detail = memoText.isEmpty
      ? '（支付宝返回 $status）'
      : '（支付宝返回 $status：$memoText）';
  return switch (status) {
    '9000' => null,
    '8000' => '支付宝正在处理$detail，正在查单确认到账，请勿重复支付',
    '6004' => '支付宝支付结果未知$detail，正在查单确认，请勿重复下单或重复支付',
    '6001' => '已取消支付宝支付$detail，可重新发起，或改用微信支付',
    '6002' => '支付宝网络连接出错$detail，请检查网络后重试，或改用微信支付',
    '4000' => '支付宝支付失败$detail，请改用微信支付，或稍后重试',
    _ => '支付宝支付未完成$detail，请改用微信支付，或稍后重试',
  };
}

/// Launches Alipay APP payment with the server-issued orderStr.
/// Returns a message to show, or null on SDK success; the
/// recharge page keeps polling the order either way, and an
/// unknown result is resolved by that query, never a new order.
Future<String?> launchAlipayAppPay(String orderStr) async {
  if (orderStr.isEmpty) {
    return '支付宝支付参数不完整（服务端未返回订单串），请改用微信支付，或稍后重试';
  }
  try {
    if (!await _tobias.isAliPayInstalled) {
      return '未检测到支付宝，请安装支付宝后重试，或改用微信支付';
    }
    final appId = alipayAppIdOf(orderStr);
    if (appId != null) {
      await _tobias.registerApp(appId, universalLink: alipayUniversalLink);
    }
    final result = await _tobias.pay(
      orderStr,
      universalLink: alipayUniversalLink,
    );
    return alipayResultMessage(
      result['resultStatus'],
      memo: result['memo'] ?? result['result'],
    );
  } catch (e) {
    return '调起支付宝失败（$e），请改用微信支付，或稍后重试';
  }
}
