import 'package:torrents_digger/js_extensions/js_extension_manager.dart';
import 'package:torrents_digger/models/models.dart';

Future<List<Source>> fetchSourceDetails() async {
  final jsExtensions = await JsExtensionManager.instance.reloadAll();
  return jsExtensions.map((ext) => ext.source).toList();
}

Future<(List<Torrent>, Pagination)> digTorrent({
  required String torrentName,
  required BigInt sourceIndex,
  required BigInt categoryIndex,
  required BigInt filterIndex,
  required BigInt sortingIndex,
  required BigInt sortingOrderIndex,
  int? page,
}) async {
  var loaded = JsExtensionManager.instance.loadedExtensions;
  if (loaded.isEmpty) {
    loaded = await JsExtensionManager.instance.reloadAll();
  }
  final sIdx = sourceIndex.toInt();
  if (sIdx < 0 || sIdx >= loaded.length) {
    throw Exception(
      'Invalid or missing JS extension source index: $sIdx. Install an extension first.',
    );
  }
  return await JsExtensionManager.instance.searchAtExtensionIndex(
    extensionIndex: sIdx,
    query: torrentName,
    categoryIndex: categoryIndex.toInt(),
    filterIndex: filterIndex.toInt(),
    sortingIndex: sortingIndex.toInt(),
    sortingOrderIndex: sortingOrderIndex.toInt(),
    page: page,
  );
}
