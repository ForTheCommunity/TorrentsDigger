import 'package:freezed_annotation/freezed_annotation.dart';

part 'models.freezed.dart';
part 'models.g.dart';

@freezed
abstract class BookmarkCategory with _$BookmarkCategory {
  const factory BookmarkCategory({
    required int id,
    required String name,
  }) = _BookmarkCategory;

  factory BookmarkCategory.fromJson(Map<String, dynamic> json) =>
      _$BookmarkCategoryFromJson(json);
}

@freezed
abstract class BookmarkTag with _$BookmarkTag {
  const factory BookmarkTag({
    required int id,
    required String name,
  }) = _BookmarkTag;

  factory BookmarkTag.fromJson(Map<String, dynamic> json) =>
      _$BookmarkTagFromJson(json);
}

@freezed
abstract class BookmarksStats with _$BookmarksStats {
  const factory BookmarksStats({
    required List<CategoryStats> categoriesStats,
    required List<TagStats> tagsStats,
    required GlobalStats globalStats,
  }) = _BookmarksStats;

  factory BookmarksStats.fromJson(Map<String, dynamic> json) =>
      _$BookmarksStatsFromJson(json);
}

@freezed
abstract class CategoryStats with _$CategoryStats {
  const factory CategoryStats({
    required BookmarkCategory category,
    required int categoryTotalCount,
    required String categoryTotalSize,
  }) = _CategoryStats;

  factory CategoryStats.fromJson(Map<String, dynamic> json) =>
      _$CategoryStatsFromJson(json);
}

@freezed
abstract class CustomDNS with _$CustomDNS {
  const factory CustomDNS({
    required BigInt index,
    required String name,
  }) = _CustomDNS;

  factory CustomDNS.fromJson(Map<String, dynamic> json) =>
      _$CustomDNSFromJson(json);
}

@freezed
abstract class CustomSourceDetails with _$CustomSourceDetails {
  const factory CustomSourceDetails({
    required String customSourceName,
    required List<String> customSourceListings,
  }) = _CustomSourceDetails;

  factory CustomSourceDetails.fromJson(Map<String, dynamic> json) =>
      _$CustomSourceDetailsFromJson(json);
}

@freezed
abstract class GlobalStats with _$GlobalStats {
  const factory GlobalStats({
    required int totalTorrentsCount,
    required String totalTorrentsSize,
  }) = _GlobalStats;

  factory GlobalStats.fromJson(Map<String, dynamic> json) =>
      _$GlobalStatsFromJson(json);
}

@freezed
abstract class Pagination with _$Pagination {
  const factory Pagination({
    int? previousPage,
    int? currentPage,
    int? nextPage,
  }) = _Pagination;

  factory Pagination.fromJson(Map<String, dynamic> json) =>
      _$PaginationFromJson(json);
}

@freezed
abstract class Proxy with _$Proxy {
  const factory Proxy({
    required int id,
    required String proxyName,
    required String proxyType,
    required String proxyServerIp,
    required String proxyServerPort,
    String? proxyUsername,
    String? proxyPassword,
  }) = _Proxy;

  factory Proxy.fromJson(Map<String, dynamic> json) =>
      _$ProxyFromJson(json);
}

@freezed
abstract class QueryOptions with _$QueryOptions {
  const factory QueryOptions({
    required bool categories,
    required bool filters,
    required bool sortings,
    required bool sortingOrders,
    required bool pagination,
  }) = _QueryOptions;

  factory QueryOptions.fromJson(Map<String, dynamic> json) =>
      _$QueryOptionsFromJson(json);
}

@freezed
abstract class Source with _$Source {
  const factory Source({
    required String sourceName,
    required SourceDetails sourceDetails,
  }) = _Source;

  factory Source.fromJson(Map<String, dynamic> json) =>
      _$SourceFromJson(json);
}

@freezed
abstract class SourceDetails with _$SourceDetails {
  const factory SourceDetails({
    required QueryOptions queryOptions,
    required List<String> categories,
    required List<String> sourceFilters,
    required List<String> sourceSortings,
    required List<String> sourceSortingOrders,
  }) = _SourceDetails;

  factory SourceDetails.fromJson(Map<String, dynamic> json) =>
      _$SourceDetailsFromJson(json);
}

@freezed
abstract class TagStats with _$TagStats {
  const factory TagStats({
    required BookmarkTag tag,
    required int tagTotalCount,
    required String tagTotalSize,
  }) = _TagStats;

  factory TagStats.fromJson(Map<String, dynamic> json) =>
      _$TagStatsFromJson(json);
}

@freezed
abstract class Torrent with _$Torrent {
  const factory Torrent({
    required String infoHash,
    required String name,
    required String magnet,
    required String size,
    required String date,
    required String seeders,
    required String leechers,
    required String totalDownloads,
    String? sourceUrl,
  }) = _Torrent;

  factory Torrent.fromJson(Map<String, dynamic> json) =>
      _$TorrentFromJson(json);
}

@freezed
abstract class JsExtension with _$JsExtension {
  const factory JsExtension({
    required String key,
    required String name,
    required String version,
    String? description,
    String? author,
    String? sourceUrl,
    @Default(false) bool isNsfw,
    required String script,
    required int createdAt,
  }) = _JsExtension;

  factory JsExtension.fromJson(Map<String, dynamic> json) =>
      _$JsExtensionFromJson(json);
}

@freezed
abstract class JsRepoExtensionItem with _$JsRepoExtensionItem {
  const factory JsRepoExtensionItem({
    required String key,
    required String name,
    required String version,
    String? description,
    String? author,
    required String url,
    @Default(false) bool isNsfw,
  }) = _JsRepoExtensionItem;

  factory JsRepoExtensionItem.fromJson(Map<String, dynamic> json) =>
      _$JsRepoExtensionItemFromJson(json);
}
