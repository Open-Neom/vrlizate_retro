import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

import 'retro_console_system.dart';

/// Persistent local Bring-Your-Own-ROM (BYOR) library for user-supplied
/// `.nes`, `.gb`, `.gbc`, and `.gba` cartridges.
///
/// Stores validated ROM files in application support storage keyed by SHA-256
/// so user games survive app restarts and cache clears without shipping any
/// commercial ROMs or proprietary BIOS binaries inside VRlizate.
class RetroRomLibrary {
  RetroRomLibrary({required this.root});

  final Directory root;

  static Future<RetroRomLibrary> openDefault() async {
    final support = await getApplicationSupportDirectory();
    final dir = Directory('${support.path}/retro_roms');
    await dir.create(recursive: true);
    return RetroRomLibrary(root: dir);
  }

  File get _catalogFile => File('${root.path}/catalog.json');

  Future<List<Map<String, dynamic>>> _readIndex() async {
    if (!await _catalogFile.exists()) return <Map<String, dynamic>>[];
    try {
      final decoded = jsonDecode(await _catalogFile.readAsString());
      if (decoded is! List) return <Map<String, dynamic>>[];
      return decoded
          .whereType<Map>()
          .map((m) => Map<String, dynamic>.from(m))
          .toList();
    } catch (_) {
      return <Map<String, dynamic>>[];
    }
  }

  Future<void> _writeIndex(List<Map<String, dynamic>> entries) async {
    await root.create(recursive: true);
    final pending = File('${root.path}/catalog.json.tmp');
    await pending.writeAsString(jsonEncode(entries), flush: true);
    await pending.rename(_catalogFile.path);
  }

  static String deriveTitle(String fileName) {
    final base = fileName.split(RegExp(r'[/\\]')).last;
    final dot = base.lastIndexOf('.');
    final raw = dot > 0 ? base.substring(0, dot) : base;
    final cleaned = raw.replaceAll(RegExp(r'[_-]+'), ' ').trim();
    return cleaned.isEmpty ? 'Cartucho Retro' : cleaned;
  }

  /// Validates, hashes, and persists a user-supplied ROM file.
  /// Deduplicates cleanly if the exact SHA-256 is already in the library.
  Future<RetroCartridgeEntry> importRomBytes({
    required String fileName,
    required Uint8List bytes,
  }) async {
    final system = RetroConsoleSystem.detectFromRom(
      bytes: bytes,
      fileName: fileName,
    );
    if (system == null) {
      throw const FormatException(
        'Archivo no reconocido. Usa ROMs descomprimidas .nes, .gb, .gbc o .gba.',
      );
    }

    final hash = sha256.convert(bytes).toString();
    final romFile = File('${root.path}/$hash.${system.fileExtension}');
    await root.create(recursive: true);
    if (!await romFile.exists()) {
      final tmp = File('${root.path}/$hash.tmp');
      await tmp.writeAsBytes(bytes, flush: true);
      await tmp.rename(romFile.path);
    }

    final title = deriveTitle(fileName);
    final kb = (bytes.length / 1024).round();
    final summary = '${system.shortLabel} BYOR · $kb KB';
    final entries = await _readIndex();
    final existingIdx = entries.indexWhere((e) => e['sha256'] == hash);
    final record = <String, dynamic>{
      'sha256': hash,
      'title': title,
      'system': system.fileExtension,
      'fileName': romFile.uri.pathSegments.last,
      'sizeBytes': bytes.length,
      'importedAt': DateTime.now().toUtc().toIso8601String(),
    };
    if (existingIdx >= 0) {
      entries[existingIdx] = record;
    } else {
      entries.add(record);
    }
    await _writeIndex(entries);

    return RetroCartridgeEntry(
      id: 'byor_${system.fileExtension}_$hash',
      title: title,
      system: system,
      romSha256: hash,
      hardwareSummary: summary,
      filePath: romFile.path,
      isUserImported: true,
    );
  }

  Future<List<RetroCartridgeEntry>> listImported() async {
    final entries = await _readIndex();
    final result = <RetroCartridgeEntry>[];
    for (final raw in entries) {
      final hash = raw['sha256'] as String?;
      final sysExt = raw['system'] as String?;
      final title = raw['title'] as String?;
      final sizeBytes = (raw['sizeBytes'] as num?)?.toInt() ?? 0;
      if (hash == null ||
          !RegExp(r'^[a-f0-9]{64}$').hasMatch(hash) ||
          sysExt == null) {
        continue;
      }
      final system = RetroConsoleSystem.fromExtension(sysExt);
      if (system == null) continue;
      final romFile = File('${root.path}/$hash.${system.fileExtension}');
      if (!await romFile.exists()) continue;
      final kb = (sizeBytes / 1024).round();
      result.add(
        RetroCartridgeEntry(
          id: 'byor_${system.fileExtension}_$hash',
          title: (title == null || title.trim().isEmpty)
              ? 'Cartucho ${system.shortLabel}'
              : title,
          system: system,
          romSha256: hash,
          hardwareSummary: '${system.shortLabel} BYOR · $kb KB',
          filePath: romFile.path,
          isUserImported: true,
        ),
      );
    }
    return result;
  }

  Future<bool> deleteImported(String romSha256) async {
    final entries = await _readIndex();
    final idx = entries.indexWhere((e) => e['sha256'] == romSha256);
    if (idx < 0) return false;
    final removed = entries.removeAt(idx);
    await _writeIndex(entries);
    final sysExt = removed['system'] as String?;
    if (sysExt != null) {
      final file = File('${root.path}/$romSha256.$sysExt');
      if (await file.exists()) {
        await file.delete();
      }
    }
    return true;
  }
}
