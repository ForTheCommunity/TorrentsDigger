import 'package:torrents_digger/js_extensions/js_extension_manager.dart';
import 'package:torrents_digger/models/models.dart';

List<LoadedJsExtension> _getCustomCapableExtensions() {
  return JsExtensionManager.instance.loadedExtensions
      .where((ext) => ext.metadata.customListings.isNotEmpty)
      .toList();
}

Future<List<CustomSourceDetails>> getCustomsDetails() async {
  await JsExtensionManager.instance.reloadAll();
  return _getCustomCapableExtensions()
      .map(
        (ext) => CustomSourceDetails(
          customSourceName: ext.metadata.name,
          customSourceListings: ext.metadata.customListings,
        ),
      )
      .toList();
}

Future<(List<Torrent>, Pagination)> digCustomTorrents({
  required BigInt selectedSourceIndex,
  required BigInt selectedListingIndex,
}) async {
  if (JsExtensionManager.instance.loadedExtensions.isEmpty) {
    await JsExtensionManager.instance.reloadAll();
  }
  final customExtensions = _getCustomCapableExtensions();
  final sIdx = selectedSourceIndex.toInt();
  final lIdx = selectedListingIndex.toInt();
  if (sIdx < 0 || sIdx >= customExtensions.length) {
    throw Exception('Invalid Custom Listing Source Index: $sIdx');
  }
  final ext = customExtensions[sIdx];
  if (lIdx < 0 || lIdx >= ext.metadata.customListings.length) {
    throw Exception('Invalid Custom Listing Index: $lIdx');
  }
  return await JsExtensionManager.instance.searchCustomWithExtension(
    ext,
    listingIndex: lIdx,
  );
}
