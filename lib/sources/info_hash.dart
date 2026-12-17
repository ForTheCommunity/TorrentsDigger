String prepareInfoHash(String input) {
  const magnetPrefix = 'magnet:?xt=urn:btih:';
  final trimmed = input.trim();
  if (trimmed.toLowerCase().startsWith(magnetPrefix)) {
    final infoHashStart = trimmed.substring(magnetPrefix.length);
    final ampIndex = infoHashStart.indexOf('&');
    if (ampIndex != -1) {
      return infoHashStart.substring(0, ampIndex).toLowerCase();
    } else {
      if (infoHashStart.length == 40 || infoHashStart.length == 32) {
        return infoHashStart.toLowerCase();
      } else {
        throw Exception(
          'prepare_info_hash: unable to extract info_hash from magnet link which has no display name & trackers...',
        );
      }
    }
  } else if (trimmed.length == 40 || trimmed.length == 32) {
    return trimmed.toLowerCase();
  } else {
    throw Exception(
      'prepare_info_hash: Input is neither magnet_link nor info_hash !!!',
    );
  }
}
