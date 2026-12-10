import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'package:dermalens_app/models/analysis_result.dart';

const _historyFileName = 'history.json';

class HistoryNotifier extends StateNotifier<List<AnalysisResult>> {
  HistoryNotifier({Future<Directory> Function()? storageDirectory})
      : _storageDirectoryOverride = storageDirectory,
        super(const []) {
    ready = _load();
  }

  final Future<Directory> Function()? _storageDirectoryOverride;
  late final Future<void> ready;
  File? _indexFile;

  Future<void> _load() async {
    try {
      final directory = await _getStorageDirectory();
      final index = File('${directory.path}/$_historyFileName');
      _indexFile = index;
      if (!await index.exists()) return;
      final encoded = await index.readAsString();
      if (encoded.isEmpty) return;
      final loaded = AnalysisResult.decodeList(encoded);
      state = loaded.where((result) {
        return result.imagePath.isEmpty || File(result.imagePath).existsSync();
      }).toList();
      if (state.length != loaded.length) await _persist();
    } catch (_) {
      // A corrupt history should never prevent the rest of the app opening.
      state = const [];
      await _indexFile?.delete();
    }
  }

  Future<AnalysisResult> addScan(AnalysisResult result) async {
    final copiedResult = await _copyImageIntoAppStorage(result);
    state = [copiedResult, ...state];
    await _persist();
    return copiedResult;
  }

  Future<void> removeScan(AnalysisResult result) async {
    state = state.where((item) => !identical(item, result)).toList();
    await _deleteFile(result.imagePath);
    if (result.sensitivityImagePath != null) {
      await _deleteFile(result.sensitivityImagePath!);
    }
    await _persist();
  }

  Future<void> clearHistory() async {
    for (final result in state) {
      await _deleteFile(result.imagePath);
      if (result.sensitivityImagePath != null) {
        await _deleteFile(result.sensitivityImagePath!);
      }
    }
    state = const [];
    await _persist();
  }

  Future<AnalysisResult> _copyImageIntoAppStorage(AnalysisResult result) async {
    if (result.imagePath.isEmpty) return result;
    final source = File(result.imagePath);
    if (!await source.exists()) {
      throw FileSystemException(
          'The captured image is no longer available.', result.imagePath);
    }
    final directory = await _getStorageDirectory();
    final extension =
        result.imagePath.toLowerCase().endsWith('.png') ? 'png' : 'jpg';
    final destination = File(
        '${directory.path}/${result.date.microsecondsSinceEpoch}.$extension');
    await source.copy(destination.path);
    String? sensitivityPath = result.sensitivityImagePath;
    if (sensitivityPath != null) {
      final sensitivityFile = File(sensitivityPath);
      if (await sensitivityFile.exists()) {
        final sensitivityDestination = File(
            '${directory.path}/${result.date.microsecondsSinceEpoch}_sensitivity.png');
        await sensitivityFile.copy(sensitivityDestination.path);
        sensitivityPath = sensitivityDestination.path;
      } else {
        sensitivityPath = null;
      }
    }
    return result.copyWith(
      imagePath: destination.path,
      sensitivityImagePath: sensitivityPath,
      clearSensitivityImagePath: sensitivityPath == null,
    );
  }

  Future<void> _deleteFile(String path) async {
    if (path.isEmpty) return;
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }

  Future<void> _persist() async {
    final file = _indexFile ??
        File('${(await _getStorageDirectory()).path}/$_historyFileName');
    _indexFile = file;
    await file.writeAsString(AnalysisResult.encodeList(state), flush: true);
  }

  Future<Directory> _getStorageDirectory() async {
    final override = _storageDirectoryOverride;
    if (override != null) {
      final directory = await override();
      await directory.create(recursive: true);
      return directory;
    }
    final documents = await getApplicationDocumentsDirectory();
    final directory = Directory('${documents.path}/saved_scans');
    await directory.create(recursive: true);
    return directory;
  }
}

final historyProvider =
    StateNotifierProvider<HistoryNotifier, List<AnalysisResult>>(
        (ref) => HistoryNotifier());
