import 'package:torrents_digger/models/models.dart';
import 'package:torrents_digger/sources/available_sources.dart';

Future<List<Source>> initialSourceDetailsData() async {
  return await fetchSourceDetails();
}
