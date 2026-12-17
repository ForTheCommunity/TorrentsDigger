import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:torrents_digger/models/models.dart';

enum CustomDNSResolver {
  cloudflare(1, 'Cloudflare', '1.1.1.1', 'cloudflare-dns.com'),
  google(2, 'Google', '8.8.8.8', 'dns.google'),
  quad9(3, 'Quad9', '9.9.9.9', 'dns.quad9.net'),
  yandex(4, 'Yandex', '77.88.8.8', 'common.dot.dns.yandex.net');

  final int value;
  final String displayName;
  final String nameserverIp;
  final String tlsHost;

  const CustomDNSResolver(
    this.value,
    this.displayName,
    this.nameserverIp,
    this.tlsHost,
  );

  static CustomDNSResolver? fromValue(int value) {
    for (final v in values) {
      if (v.value == value) return v;
    }
    return null;
  }
}

Future<List<CustomDNS>> getCustomDnsLists() async {
  return [
    CustomDNS(index: BigInt.from(0), name: 'System Resolver'),
    for (final r in CustomDNSResolver.values)
      CustomDNS(index: BigInt.from(r.value), name: r.displayName),
  ];
}

class _DnsARecord {
  final InternetAddress address;
  final int ttlSeconds;

  const _DnsARecord(this.address, this.ttlSeconds);
}

class _DnsCacheEntry {
  final InternetAddress address;
  final DateTime expiresAt;

  const _DnsCacheEntry(this.address, this.expiresAt);
}

const int _kMinCacheTtlSeconds = 30;
const int _kMaxCacheTtlSeconds = 3600;
final Map<String, _DnsCacheEntry> _dnsCache = {};

void clearDnsCache() => _dnsCache.clear();

Future<InternetAddress> resolveHostIp(
  String host, {
  required int customDnsIndex,
}) async {
  final parsedIp = InternetAddress.tryParse(host);
  if (parsedIp != null) {
    return parsedIp;
  }

  final resolver = CustomDNSResolver.fromValue(customDnsIndex);
  if (resolver != null) {
    final normalizedHost = host.trim().toLowerCase();
    final cacheKey = '${resolver.value}:$normalizedHost';
    final cached = _dnsCache[cacheKey];
    if (cached != null && DateTime.now().isBefore(cached.expiresAt)) {
      return cached.address;
    }

    var records = await _queryDnsOverHttps(normalizedHost, resolver);
    if (records.isEmpty) {
      records = await _queryDnsARecordUdp(
        normalizedHost,
        resolver.nameserverIp,
      );
    }

    if (records.isNotEmpty) {
      final first = records.first;
      final clampedTtl = first.ttlSeconds.clamp(
        _kMinCacheTtlSeconds,
        _kMaxCacheTtlSeconds,
      );
      _dnsCache[cacheKey] = _DnsCacheEntry(
        first.address,
        DateTime.now().add(Duration(seconds: clampedTtl)),
      );
      return first.address;
    }

    throw SocketException(
      "Failed host lookup via ${resolver.displayName} DNS: '$host'",
    );
  }

  final addresses = await InternetAddress.lookup(
    host,
    type: InternetAddressType.IPv4,
  );
  if (addresses.isNotEmpty) {
    return addresses.first;
  }

  final allAddresses = await InternetAddress.lookup(host);
  if (allAddresses.isNotEmpty) {
    return allAddresses.first;
  }

  throw SocketException("Failed host lookup: '$host'");
}

Future<List<_DnsARecord>> _queryDnsOverHttps(
  String host,
  CustomDNSResolver resolver,
) async {
  final client = HttpClient();
  client.connectionTimeout = const Duration(seconds: 4);
  client.connectionFactory =
      (Uri uri, String? proxyHost, int? proxyPort) async {
        final futureSocket = () async {
          final raw = await Socket.connect(
            resolver.nameserverIp,
            443,
            timeout: const Duration(seconds: 4),
          );
          try {
            return await SecureSocket.secure(raw, host: resolver.tlsHost);
          } catch (_) {
            raw.destroy();
            rethrow;
          }
        }();
        return ConnectionTask.fromSocket(futureSocket, () {});
      };

  try {
    const txId = 0; // RFC 8484 recommends ID 0 for DoH caching
    final queryPacket = _buildDnsAQuery(host, txId);
    final uri = Uri.https(resolver.tlsHost, '/dns-query');
    final request = await client.postUrl(uri);
    request.headers.set(HttpHeaders.contentTypeHeader, 'application/dns-message');
    request.headers.set(HttpHeaders.acceptHeader, 'application/dns-message');
    request.contentLength = queryPacket.length;
    request.add(queryPacket);

    final response = await request.close().timeout(const Duration(seconds: 4));
    if (response.statusCode != HttpStatus.ok) {
      await response.drain<void>();
      return const <_DnsARecord>[];
    }

    final builder = BytesBuilder(copy: false);
    await for (final chunk in response) {
      builder.add(chunk);
    }
    return _parseDnsAResponse(builder.takeBytes(), txId);
  } catch (_) {
    return const <_DnsARecord>[];
  } finally {
    client.close(force: true);
  }
}

Future<List<_DnsARecord>> _queryDnsARecordUdp(
  String host,
  String nameserverIp,
) async {
  RawDatagramSocket? socket;
  try {
    final txId = Random().nextInt(0xFFFF);
    final queryPacket = _buildDnsAQuery(host, txId);
    final serverAddress = InternetAddress(nameserverIp);

    socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    final completer = Completer<List<_DnsARecord>>();

    socket.listen((RawSocketEvent event) {
      if (event == RawSocketEvent.read) {
        final dg = socket?.receive();
        if (dg != null && !completer.isCompleted) {
          final parsed = _parseDnsAResponse(dg.data, txId);
          completer.complete(parsed);
        }
      }
    });

    socket.send(queryPacket, serverAddress, 53);

    return await completer.future.timeout(
      const Duration(seconds: 4),
      onTimeout: () => const <_DnsARecord>[],
    );
  } catch (_) {
    return const <_DnsARecord>[];
  } finally {
    socket?.close();
  }
}

Uint8List _buildDnsAQuery(String host, int txId) {
  final builder = BytesBuilder();
  final header = ByteData(12);
  header.setUint16(0, txId, Endian.big);
  header.setUint16(2, 0x0100, Endian.big); // Standard query, recursion desired
  header.setUint16(4, 1, Endian.big); // QDCOUNT = 1
  header.setUint16(6, 0, Endian.big); // ANCOUNT = 0
  header.setUint16(8, 0, Endian.big); // NSCOUNT = 0
  header.setUint16(10, 0, Endian.big); // ARCOUNT = 0
  builder.add(header.buffer.asUint8List());

  for (final label in host.split('.')) {
    if (label.isEmpty) continue;
    final bytes = ascii.encode(label);
    builder.addByte(bytes.length);
    builder.add(bytes);
  }
  builder.addByte(0); // End of QNAME

  final qFooter = ByteData(4);
  qFooter.setUint16(0, 1, Endian.big); // QTYPE = A (1)
  qFooter.setUint16(2, 1, Endian.big); // QCLASS = IN (1)
  builder.add(qFooter.buffer.asUint8List());

  return builder.toBytes();
}

List<_DnsARecord> _parseDnsAResponse(Uint8List data, int expectedTxId) {
  if (data.length < 12) return const [];
  final bd = ByteData.sublistView(data);
  final txId = bd.getUint16(0, Endian.big);
  if (txId != expectedTxId) return const [];

  final qdCount = bd.getUint16(4, Endian.big);
  final anCount = bd.getUint16(6, Endian.big);
  if (anCount == 0) return const [];

  int offset = 12;

  int skipName(int start) {
    int pos = start;
    while (pos < data.length) {
      final len = data[pos];
      if (len == 0) {
        return pos + 1;
      }
      if ((len & 0xC0) == 0xC0) {
        return pos + 2;
      }
      pos += 1 + len;
    }
    return data.length;
  }

  for (int i = 0; i < qdCount; i++) {
    offset = skipName(offset);
    offset += 4; // QTYPE + QCLASS
    if (offset > data.length) return const [];
  }

  final results = <_DnsARecord>[];
  for (int i = 0; i < anCount; i++) {
    offset = skipName(offset);
    if (offset + 10 > data.length) break;

    final rType = bd.getUint16(offset, Endian.big);
    final rClass = bd.getUint16(offset + 2, Endian.big);
    final ttl = bd.getUint32(offset + 4, Endian.big);
    final rdLength = bd.getUint16(offset + 8, Endian.big);
    offset += 10;

    if (offset + rdLength > data.length) break;

    if (rType == 1 && rClass == 1 && rdLength == 4) {
      final ipBytes = data.sublist(offset, offset + 4);
      final ipStr = '${ipBytes[0]}.${ipBytes[1]}.${ipBytes[2]}.${ipBytes[3]}';
      final addr = InternetAddress.tryParse(ipStr);
      if (addr != null) {
        results.add(_DnsARecord(addr, ttl));
      }
    }
    offset += rdLength;
  }

  return results;
}
