import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:torrents_digger/database/get_settings_data.dart';
import 'package:torrents_digger/database/proxy.dart';
import 'package:torrents_digger/models/models.dart';
import 'package:torrents_digger/network/custom_dns.dart';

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

Future<HttpResponseData> sendHttpRequest(
  String url, {
  String method = 'GET',
  Map<String, String>? headers,
  String? body,
  String? userAgentOverride,
  String? cookieOverride,
  bool throwOnCloudflare = true,
}) async {
  final proxy = await getSavedProxy();
  final dnsStr = await getActiveCustomDnsResolver();
  final customDnsIndex = int.tryParse(dnsStr ?? '0') ?? 0;
  final userAgent = userAgentOverride ?? await getAppUserAgent();
  final domain = extractDomain(url);
  final cookie =
      cookieOverride ?? (domain != null ? await getDomainCookie(domain) : null);

  final client = await _buildHttpClient(
    proxy: proxy,
    customDnsIndex: customDnsIndex,
  );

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

    final HttpClientResponse response;
    try {
      response = await request.close().timeout(const Duration(seconds: 25));
    } catch (err) {
      final errStr = err.toString();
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
    final cfMitigated = response.headers.value('cf-mitigated') ?? 'none';

    final isChallenged =
        cfMitigated.contains('challenge') ||
        statusCode == 403 ||
        statusCode == 503;

    if (throwOnCloudflare && isChallenged) {
      if (domain != null) {
        await clearDomainCookie(domain);
      }
      throw Exception('CLOUDFLARE_CHALLENGE:$url');
    }

    final bytes = await consolidateHttpClientResponseBytes(response);
    final respBody = utf8.decode(bytes, allowMalformed: true);

    final headersMap = <String, String>{};
    response.headers.forEach((name, values) {
      headersMap[name.toLowerCase()] = values.join(', ');
    });

    final finalUri = response.redirects.isNotEmpty
        ? response.redirects.last.location
        : uri;

    return HttpResponseData(
      statusCode: statusCode,
      body: respBody,
      finalUri: finalUri,
      headers: headersMap,
    );
  } finally {
    client.close(force: false);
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

Future<HttpClient> _buildHttpClient({
  required Proxy? proxy,
  required int customDnsIndex,
}) async {
  final client = HttpClient();
  client.connectionTimeout = const Duration(seconds: 20);

  final proxyType = proxy?.proxyType.toUpperCase() ?? 'NONE';
  final hasProxy = proxy != null && proxyType != 'NONE';

  if (hasProxy && (proxyType == 'HTTP' || proxyType == 'HTTPS')) {
    final host = proxy.proxyServerIp.trim();
    final port = int.tryParse(proxy.proxyServerPort.trim()) ?? 8080;
    client.findProxy = (uri) => 'PROXY $host:$port';
    if (proxy.proxyUsername != null &&
        proxy.proxyUsername!.isNotEmpty &&
        proxy.proxyPassword != null) {
      client.addProxyCredentials(
        host,
        port,
        '',
        HttpClientBasicCredentials(proxy.proxyUsername!, proxy.proxyPassword!),
      );
    }
    return client;
  }

  if (hasProxy && (proxyType == 'SOCKS5' || proxyType == 'SOCKS4')) {
    client.connectionFactory =
        (Uri uri, String? proxyHost, int? proxyPort) async {
          final futureSocket = _connectThroughSocksProxy(
            uri: uri,
            proxy: proxy,
            isSocks5: proxyType == 'SOCKS5',
          );
          return ConnectionTask.fromSocket(futureSocket, () {});
        };
    return client;
  }

  if (customDnsIndex > 0) {
    client.connectionFactory =
        (Uri uri, String? proxyHost, int? proxyPort) async {
          final futureSocket = _connectWithCustomDns(
            uri: uri,
            customDnsIndex: customDnsIndex,
          );
          return ConnectionTask.fromSocket(futureSocket, () {});
        };
  }

  return client;
}

Future<Socket> _connectWithCustomDns({
  required Uri uri,
  required int customDnsIndex,
}) async {
  final isHttps = uri.scheme == 'https';
  final port = uri.hasPort ? uri.port : (isHttps ? 443 : 80);
  final resolvedIp = await resolveHostIp(
    uri.host,
    customDnsIndex: customDnsIndex,
  );
  final rawSocket = await Socket.connect(
    resolvedIp,
    port,
    timeout: const Duration(seconds: 15),
  );
  if (isHttps) {
    return await SecureSocket.secure(rawSocket, host: uri.host);
  }
  return rawSocket;
}

Future<Socket> _connectThroughSocksProxy({
  required Uri uri,
  required Proxy proxy,
  required bool isSocks5,
}) async {
  final isHttps = uri.scheme == 'https';
  final targetPort = uri.hasPort ? uri.port : (isHttps ? 443 : 80);
  final proxyHost = proxy.proxyServerIp.trim();
  final proxyPort = int.tryParse(proxy.proxyServerPort.trim()) ?? 1080;

  final proxySocket = await Socket.connect(
    proxyHost,
    proxyPort,
    timeout: const Duration(seconds: 15),
  );

  final incoming = <int>[];
  Completer<void>? dataWaiter;
  Object? socketError;
  bool socketClosed = false;

  Future<Uint8List> readExact(int count) async {
    while (incoming.length < count) {
      if (socketError != null) throw socketError!;
      if (socketClosed) {
        throw const SocketException('Proxy connection closed unexpectedly.');
      }
      dataWaiter = Completer<void>();
      await dataWaiter!.future.timeout(const Duration(seconds: 15));
    }
    final result = Uint8List.fromList(incoming.sublist(0, count));
    incoming.removeRange(0, count);
    return result;
  }

  // Create local loopback pair so HttpClient/SecureSocket gets an unlistened Socket
  final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  Socket? serverSide;
  final serverAcceptFuture = server.first.then((s) => serverSide = s);
  final clientSide = await Socket.connect(
    InternetAddress.loopbackIPv4,
    server.port,
  );
  await serverAcceptFuture;
  await server.close();

  bool handshakeComplete = false;

  proxySocket.listen(
    (Uint8List chunk) {
      if (!handshakeComplete) {
        incoming.addAll(chunk);
        if (dataWaiter != null && !dataWaiter!.isCompleted) {
          dataWaiter!.complete();
        }
      } else {
        serverSide?.add(chunk);
      }
    },
    onError: (Object err) {
      socketError = err;
      if (dataWaiter != null && !dataWaiter!.isCompleted) {
        dataWaiter!.completeError(err);
      }
      serverSide?.destroy();
    },
    onDone: () {
      socketClosed = true;
      if (dataWaiter != null && !dataWaiter!.isCompleted) {
        dataWaiter!.complete();
      }
      serverSide?.close();
    },
  );

  try {
    if (isSocks5) {
      final hasAuth =
          proxy.proxyUsername != null && proxy.proxyUsername!.isNotEmpty;
      if (hasAuth) {
        proxySocket.add([0x05, 0x02, 0x00, 0x02]);
      } else {
        proxySocket.add([0x05, 0x01, 0x00]);
      }
      final greetingResp = await readExact(2);
      if (greetingResp[0] != 0x05 || greetingResp[1] == 0xFF) {
        throw const SocketException('SOCKS5 authentication method rejected.');
      }
      if (greetingResp[1] == 0x02) {
        final userBytes = utf8.encode(proxy.proxyUsername ?? '');
        final passBytes = utf8.encode(proxy.proxyPassword ?? '');
        proxySocket.add([
          0x01,
          userBytes.length,
          ...userBytes,
          passBytes.length,
          ...passBytes,
        ]);
        final authResp = await readExact(2);
        if (authResp[1] != 0x00) {
          throw const SocketException('SOCKS5 username/password auth failed.');
        }
      }

      // Connect command (0x01) using domain name (0x03)
      final hostBytes = ascii.encode(uri.host);
      final req = <int>[
        0x05,
        0x01,
        0x00,
        0x03,
        hostBytes.length,
        ...hostBytes,
        (targetPort >> 8) & 0xFF,
        targetPort & 0xFF,
      ];
      proxySocket.add(req);

      final connHeader = await readExact(4);
      if (connHeader[1] != 0x00) {
        throw SocketException(
          'SOCKS5 connect failed with code ${connHeader[1]}',
        );
      }
      final addrType = connHeader[3];
      if (addrType == 0x01) {
        await readExact(4 + 2);
      } else if (addrType == 0x03) {
        final lenByte = await readExact(1);
        await readExact(lenByte[0] + 2);
      } else if (addrType == 0x04) {
        await readExact(16 + 2);
      }
    } else {
      // SOCKS4a
      final hostBytes = ascii.encode(uri.host);
      final userBytes = utf8.encode(proxy.proxyUsername ?? '');
      final req = <int>[
        0x04,
        0x01,
        (targetPort >> 8) & 0xFF,
        targetPort & 0xFF,
        0x00,
        0x00,
        0x00,
        0x01,
        ...userBytes,
        0x00,
        ...hostBytes,
        0x00,
      ];
      proxySocket.add(req);
      final resp = await readExact(8);
      if (resp[1] != 0x5A) {
        throw SocketException('SOCKS4 connect failed with code ${resp[1]}');
      }
    }

    handshakeComplete = true;
    if (incoming.isNotEmpty) {
      serverSide?.add(Uint8List.fromList(incoming));
      incoming.clear();
    }

    serverSide!.listen(
      (data) => proxySocket.add(data),
      onError: (_) => proxySocket.destroy(),
      onDone: () => proxySocket.close(),
    );

    if (isHttps) {
      return await SecureSocket.secure(clientSide, host: uri.host);
    }
    return clientSide;
  } catch (e) {
    proxySocket.destroy();
    serverSide?.destroy();
    clientSide.destroy();
    rethrow;
  }
}

Future<String> getIpDetails() async {
  const endpoints = [
    'https://api64.ipify.org',
    'https://api.my-ip.io/v1/ip',
    'https://whatismyip.akamai.com',
    'https://ipinfo.io/ip',
    'https://ifconfig.so',
    'https://checkip.amazonaws.com',
    'https://checkip.dyndns.org',
  ];

  final completer = Completer<String>();
  final errors = <String>[];
  int remaining = endpoints.length;

  for (final endpoint in endpoints) {
    unawaited(() async {
      try {
        final response = await sendRequest(endpoint);
        for (final token in response.body.split(RegExp(r'\s+'))) {
          final cleaned = token.trim();
          final addr = InternetAddress.tryParse(cleaned);
          if (addr != null) {
            if (!completer.isCompleted) {
              completer.complete(addr.address);
            }
            return;
          }
        }
        throw Exception('No valid IP from $endpoint');
      } catch (e) {
        errors.add(e.toString());
        remaining--;
        if (remaining == 0 && !completer.isCompleted) {
          completer.completeError(
            Exception('All endpoints failed: ${errors.join(", ")}'),
          );
        }
      }
    }());
  }

  return await completer.future;
}
