import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shtong/common/request.dart';
import 'package:shtong/features/xboard/scheme3.dart';
import 'package:shtong/features/xboard/scheme4.dart';
import 'package:shtong/features/xboard/scheme5.dart';

DioException _http(int status) => DioException(
  requestOptions: RequestOptions(path: '/x'),
  type: DioExceptionType.badResponse,
  response: Response(
    requestOptions: RequestOptions(path: '/x'),
    statusCode: status,
  ),
);

void main() {
  test('方案5三 fallback api2 first, non-official unchanged', () {
    final urls = officialFallbackUrls(
      'https://aaa.getbesthubs.com/api/v1/client/subscribe?token=t',
    );
    expect(urls.map((u) => Uri.parse(u).host).toList(), scheme5OfficialHosts);
    expect(officialFallbackUrls('https://example.com/s?token=t'), [
      'https://example.com/s?token=t',
    ]);
  });

  test('方案5三 502/503/504 retryable, 404/403 not', () {
    expect(isRetryableDownloadFailure(_http(503)), isTrue);
    expect(isRetryableDownloadFailure(_http(502)), isTrue);
    expect(isRetryableDownloadFailure(_http(504)), isTrue);
    expect(isRetryableDownloadFailure(_http(404)), isFalse);
    expect(isRetryableDownloadFailure(_http(403)), isFalse);
  });

  test('方案5一 latest.json api2 first', () {
    expect(
      latestJsonUrls().first,
      'https://api2.getbesthubs.com/downloads/latest.json',
    );
  });

  test('方案5四 failover bidirectional', () {
    final f = ApiHostFailover();
    final aaa = Uri.parse('https://aaa.getbesthubs.com/api/x');
    expect(f.activeHost, 'aaa.getbesthubs.com');
    expect(f.markActiveFailed(aaa), isTrue);
    expect(f.activeHost, 'api2.getbesthubs.com');
    expect(f.markActiveFailed(aaa), isTrue);
    expect(f.activeHost, 'aaa.getbesthubs.com');
    expect(f.markActiveFailed(Uri.parse('https://example.com/x')), isFalse);
  });

  test('方案5四 sync failure notice keeps cache wording, no stack', () {
    final notice = syncFailureNotice('DioException(connectionError)');
    expect(notice, contains('已保留上次数据'));
    expect(notice, contains('点按重试'));
    expect(notice, isNot(contains('DioException')));
    final text = syncStatusText(
      busy: false,
      lastSyncAt: DateTime(2027, 1, 1, 21, 0),
      syncError: notice,
    );
    expect(text, contains('最近同步 21:00 成功'));
    expect(text, contains('已保留上次数据'));
  });

  test('方案5五 traffic reset only when connected', () {
    expect(shouldResetCoreTraffic(coreConnected: false), isFalse);
    expect(shouldResetCoreTraffic(coreConnected: true), isTrue);
  });

  test('方案5七 manual scene cancels auto chain', () {
    expect(autoChainMayContinue(manualSceneChosen: true), isFalse);
    expect(autoChainMayContinue(manualSceneChosen: false), isTrue);
  });
}
