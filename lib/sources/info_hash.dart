String normalizeInfoHash(String infoHash) => infoHash.trim().toLowerCase();

String prepareInfoHash(String input) {
  final trimmed = input.trim();
  if (trimmed.toLowerCase().startsWith('magnet:?')) {
    final match = RegExp(
      r'(?:^|[?&])xt=urn:btih:([^&#]+)',
      caseSensitive: false,
    ).firstMatch(trimmed);
    if (match != null) {
      final extracted = normalizeInfoHash(match.group(1)!);
      if (extracted.length == 40 || extracted.length == 32) {
        return extracted;
      }
    }
    throw Exception(
      'prepare_info_hash: unable to extract info_hash from magnet link...',
    );
  } else if (trimmed.length == 40 || trimmed.length == 32) {
    return normalizeInfoHash(trimmed);
  } else {
    throw Exception(
      'prepare_info_hash: Input is neither magnet_link nor info_hash !!!',
    );
  }
}
