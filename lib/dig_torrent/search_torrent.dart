import 'package:torrents_digger/models/models.dart';
import 'package:torrents_digger/sources/available_sources.dart';

Future<(List<Torrent>, Pagination)> searchTorrent({
  required String torrentName,
  required int sourceIndex,
  required int filterIndex,
  required int categoryIndex,
  required int sortingIndex,
  required int sortingOrderIndex,
  int? page,
}) async {
  (List<Torrent>, Pagination) torrents = await digTorrent(
    torrentName: torrentName,
    sourceIndex: BigInt.from(sourceIndex),
    categoryIndex: BigInt.from(categoryIndex),
    filterIndex: BigInt.from(filterIndex),
    sortingIndex: BigInt.from(sortingIndex),
    sortingOrderIndex: BigInt.from(sortingOrderIndex),
    page: page,
  );
  return torrents;
}
