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

/// User-facing outcome of an Alipay SDK resultStatus: null means
/// the payment went through or is still confirming, and the paid
/// truth comes from server order polling either way.
String? alipayResultMessage(Object? resultStatus) {
  return switch ('$resultStatus') {
    '9000' || '8000' || '6004' => null,
    '6001' => '已取消支付宝支付，可重新发起，或换微信支付',
    '6002' => '网络连接出错，请检查网络后重试，或在个人中心网页充值',
    _ => '支付宝支付未完成，请重试，或在个人中心网页充值',
  };
}

/// Launches Alipay APP payment with the server-issued orderStr.
/// Returns an error message to show, or null once Alipay has
/// taken over (paid or still confirming); the recharge page keeps
/// polling the order for the four states.
Future<String?> launchAlipayAppPay(String orderStr) async {
  if (orderStr.isEmpty) return '支付参数不完整，请重新发起支付';
  try {
    if (!await _tobias.isAliPayInstalled) {
      return '未检测到支付宝，请安装支付宝后重试，或在个人中心网页充值';
    }
    final appId = alipayAppIdOf(orderStr);
    if (appId != null) {
      await _tobias.registerApp(appId, universalLink: alipayUniversalLink);
    }
    final result = await _tobias.pay(
      orderStr,
      universalLink: alipayUniversalLink,
    );
    return alipayResultMessage(result['resultStatus']);
  } catch (_) {
    return '调起支付宝失败，请重试，或在个人中心网页充值';
  }
}
