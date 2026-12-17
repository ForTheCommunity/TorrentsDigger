import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:torrents_digger/database/get_settings_data.dart';
import 'package:torrents_digger/services/developer_debug_logger.dart';

class HttpResponseData {
  final int statusCode;
  final String body;
  final Uri finalUri;
  final Map<String, String> headers;

  const HttpResponseData({
    required this.statusCode,
    required this.body,
    required this.finalUri,
    required this.headers,
  });
}

String? extractDomain(String url) {
  final afterProto = url.contains('://') ? url.split('://')[1] : url;
  final slashParts = afterProto.split('/');
  if (slashParts.isEmpty) return null;
  final hostPort = slashParts.first;
  final host = hostPort.split(':').first;
  if (host.isEmpty) return null;
  final cleanHost = host.toLowerCase();
  return cleanHost.startsWith('www.') ? cleanHost.substring(4) : cleanHost;
}

Future<HttpResponseData> sendRequest(
  String url, {
  String? userAgentOverride,
  String? cookieOverride,
}) {
  return sendHttpRequest(
    url,
    userAgentOverride: userAgentOverride,
    cookieOverride: cookieOverride,
  );
}

final HttpClient _sharedHttpClient = HttpClient()
  ..connectionTimeout = const Duration(seconds: 20)
  ..maxConnectionsPerHost = 12;

Future<HttpResponseData> sendHttpRequest(
  String url, {
  String method = 'GET',
  Map<String, String>? headers,
  String? body,
  String? userAgentOverride,
  String? cookieOverride,
  bool throwOnCloudflare = true,
}) async {
  final debugEnabled = await getDeveloperMode();
  final stopwatch = Stopwatch()..start();
  final userAgent = userAgentOverride ?? await getAppUserAgent();
  final domain = extractDomain(url);
  final cookie =
      cookieOverride ?? (domain != null ? await getDomainCookie(domain) : null);

  final client = _sharedHttpClient;

  try {
    final uri = Uri.parse(url);
    final upperMethod = method.trim().toUpperCase();
    final HttpClientRequest request;
    switch (upperMethod) {
      case 'POST':
        request = await client.postUrl(uri);
        break;
      case 'PUT':
        request = await client.putUrl(uri);
        break;
      case 'DELETE':
        request = await client.deleteUrl(uri);
        break;
      case 'HEAD':
        request = await client.headUrl(uri);
        break;
      case 'PATCH':
        request = await client.patchUrl(uri);
        break;
      default:
        request = await client.getUrl(uri);
        break;
    }

    request.headers.set('User-Agent', userAgent);
    request.headers.set(
      'Accept',
      'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,image/apng,*/*;q=0.8,application/signed-exchange;v=b3;q=0.7',
    );
    request.headers.set('Accept-Language', 'en-US,en;q=0.9');
    request.headers.set('Sec-Fetch-Dest', 'document');
    request.headers.set('Sec-Fetch-Mode', 'navigate');
    request.headers.set('Sec-Fetch-Site', 'none');
    request.headers.set('Sec-Fetch-User', '?1');
    request.headers.set('Upgrade-Insecure-Requests', '1');

    if (userAgent.contains('Chrome') || userAgent.contains('Chromium')) {
      final String platform;
      if (userAgent.contains('Linux') || userAgent.contains('X11')) {
        platform = '"Linux"';
      } else if (userAgent.contains('Android')) {
        platform = '"Android"';
      } else if (userAgent.contains('Macintosh') ||
          userAgent.contains('Mac OS')) {
        platform = '"macOS"';
      } else {
        platform = '"Windows"';
      }
      final isMobile = userAgent.contains('Mobile') ? '?1' : '?0';

      request.headers.set(
        'Sec-Ch-Ua',
        '"Chromium";v="130", "Google Chrome";v="130", "Not?A_Brand";v="99"',
      );
      request.headers.set('Sec-Ch-Ua-Mobile', isMobile);
      request.headers.set('Sec-Ch-Ua-Platform', platform);
    }

    if (cookie != null && cookie.trim().isNotEmpty) {
      request.headers.set(HttpHeaders.cookieHeader, cookie);
    }

    if (headers != null) {
      headers.forEach((key, value) {
        request.headers.set(key, value);
      });
    }

    if (body != null && body.isNotEmpty) {
      final bodyBytes = utf8.encode(body);
      request.contentLength = bodyBytes.length;
      request.add(bodyBytes);
    }

    final reqHeadersMap = <String, String>{};
    if (debugEnabled) {
      request.headers.forEach((name, values) {
        reqHeadersMap[name.toLowerCase()] = values.join(', ');
      });
    }

    final HttpClientResponse response;
    try {
      response = await request.close().timeout(const Duration(seconds: 25));
    } catch (err) {
      final errStr = err.toString();
      if (debugEnabled) {
        await DeveloperDebugLogger.instance.logHttp(
          method: upperMethod,
          url: url,
          durationMs: stopwatch.elapsedMilliseconds,
          requestHeaders: reqHeadersMap,
          requestBody: body,
          error: errStr,
        );
      }
      if (throwOnCloudflare &&
          (errStr.contains('403') || errStr.contains('503'))) {
        if (domain != null) {
          await clearDomainCookie(domain);
        }
        throw Exception('CLOUDFLARE_CHALLENGE:$url');
      }
      rethrow;
    }

    final statusCode = response.statusCode;
    final cfMitigated = (response.headers.value('cf-mitigated') ?? 'none')
        .toLowerCase();

    final headersMap = <String, String>{};
    response.headers.forEach((name, values) {
      headersMap[name.toLowerCase()] = values.join(', ');
    });

    final finalUri = response.redirects.isNotEmpty
        ? response.redirects.last.location
        : uri;

    final isCfChallenge = cfMitigated.contains('challenge');
    final isChallenged =
        isCfChallenge || statusCode == 403 || statusCode == 503;

    if (throwOnCloudflare && isChallenged) {
      if (debugEnabled) {
        String? challengeBody;
        try {
          final bytes = await consolidateHttpClientResponseBytes(response);
          challengeBody = utf8.decode(bytes, allowMalformed: true);
        } catch (_) {}
        await DeveloperDebugLogger.instance.logHttp(
          method: upperMethod,
          url: url,
          finalUrl: finalUri.toString(),
          statusCode: statusCode,
          durationMs: stopwatch.elapsedMilliseconds,
          requestHeaders: reqHeadersMap,
          responseHeaders: headersMap,
          requestBody: body,
          responseBody: challengeBody,
          error: 'CLOUDFLARE_CHALLENGE:$url',
        );
      } else {
        await response.drain<void>().catchError((_) {});
      }
      // Only clear saved cookies on an explicit Cloudflare challenge so a
      // transient 403/503 rate-limit on a parallel detail request doesn't
      // wipe a valid cookie for the whole domain.
      if (domain != null && isCfChallenge) {
        await clearDomainCookie(domain);
      }
      throw Exception('CLOUDFLARE_CHALLENGE:$url');
    }

    final bytes = await consolidateHttpClientResponseBytes(response);
    final respBody = utf8.decode(bytes, allowMalformed: true);

    if (debugEnabled) {
      await DeveloperDebugLogger.instance.logHttp(
        method: upperMethod,
        url: url,
        finalUrl: finalUri.toString(),
        statusCode: statusCode,
        durationMs: stopwatch.elapsedMilliseconds,
        requestHeaders: reqHeadersMap,
        responseHeaders: headersMap,
        requestBody: body,
        responseBody: respBody,
      );
    }

    return HttpResponseData(
      statusCode: statusCode,
      body: respBody,
      finalUri: finalUri,
      headers: headersMap,
    );
  } catch (e) {
    rethrow;
  }
}

Future<Uint8List> consolidateHttpClientResponseBytes(
  HttpClientResponse response,
) async {
  final builder = BytesBuilder(copy: false);
  await for (final chunk in response) {
    builder.add(chunk);
  }
  return builder.takeBytes();
}
