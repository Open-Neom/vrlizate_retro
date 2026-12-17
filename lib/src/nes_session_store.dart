import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// A save belongs to exactly one ROM and one pinned native core build.
class NesSessionSnapshot {
  final Uint8List state;
  final Uint8List batteryRam;
  final int sequence;
  final DateTime savedAt;

  NesSessionSnapshot({
    required Uint8List state,
    required Uint8List batteryRam,
    this.sequence = 0,
    DateTime? savedAt,
  }) : state = Uint8List.fromList(state),
       batteryRam = Uint8List.fromList(batteryRam),
       savedAt = savedAt ?? DateTime.now().toUtc();
}

/// Two bounded journal slots, atomically replaced on the same filesystem.
/// A torn/corrupt newest save falls back to the preceding valid slot. All
/// operations are serialized; a failed write never poisons the next operation.
/// The caller supplies an application-support directory, never a cache path.
class NesSessionStore {
  static const maxStateBytes = 4 * 1024 * 1024;
  static const maxBatteryBytes = 1024 * 1024;
  static const maxMetadataBytes = 4096;
  static const _headerBytes = 20;
  static const _magic = 'VRNES001';

  final Directory directory;
  final String coreId;
  final String romSha256;
  Future<void> _queue = Future<void>.value();
  int _sequence = 0;
  bool _scanned = false;

  NesSessionStore({
    required Directory root,
    required this.coreId,
    required this.romSha256,
  }) : directory = Directory(
         '${root.path}/${sha256.convert(utf8.encode('$coreId:$romSha256'))}',
       ) {
    if (coreId.isEmpty || coreId.length > 256) {
      throw ArgumentError.value(coreId, 'coreId');
    }
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(romSha256)) {
      throw ArgumentError.value(romSha256, 'romSha256');
    }
  }

  Future<T> _serial<T>(Future<T> Function() operation) {
    final future = _queue.then((_) => operation());
    _queue = future.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return future;
  }

  Future<NesSessionSnapshot?> load() => _serial(_readLatest);

  Future<NesSessionSnapshot?> _readLatest() async {
    NesSessionSnapshot? latest;
    for (var slot = 0; slot < 2; slot++) {
      try {
        final file = File('${directory.path}/session.$slot');
        final length = await file.length();
        if (length < _headerBytes ||
            length >
                _headerBytes +
                    maxMetadataBytes +
                    maxStateBytes +
                    maxBatteryBytes) {
          continue;
        }
        final candidate = _decode(await file.readAsBytes());
        if (latest == null || candidate.sequence > latest.sequence) {
          latest = candidate;
        }
      } on FileSystemException {
        // Missing or incomplete slots are expected after interrupted saves.
      } on FormatException {
        // Retain the older journal entry if this entry fails validation.
      }
    }
    if (latest != null && latest.sequence > _sequence) {
      _sequence = latest.sequence;
    }
    _scanned = true;
    return latest;
  }

  Future<void> save(NesSessionSnapshot snapshot) {
    // Copy before entering the queue: the emulator immediately reuses its RAM.
    final copy = NesSessionSnapshot(
      state: snapshot.state,
      batteryRam: snapshot.batteryRam,
    );
    if (copy.state.isEmpty ||
        copy.state.length > maxStateBytes ||
        copy.batteryRam.length > maxBatteryBytes) {
      return Future<void>.error(
        ArgumentError('NES save exceeds supported bounds.'),
      );
    }
    return _serial(() async {
      if (!_scanned) await _readLatest();
      final next = _sequence + 1;
      final metadata = utf8.encode(
        jsonEncode({
          'schema': 1,
          'core': coreId,
          'rom': romSha256,
          'sequence': next,
          'savedAt': copy.savedAt.toIso8601String(),
          'stateHash': sha256.convert(copy.state).toString(),
          'batteryHash': sha256.convert(copy.batteryRam).toString(),
        }),
      );
      if (metadata.length > maxMetadataBytes) {
        throw StateError('NES metadata too large.');
      }
      final bytes = Uint8List(
        _headerBytes +
            metadata.length +
            copy.state.length +
            copy.batteryRam.length,
      );
      bytes.setRange(0, 8, _magic.codeUnits);
      final header = ByteData.sublistView(bytes);
      header.setUint32(8, metadata.length, Endian.little);
      header.setUint32(12, copy.state.length, Endian.little);
      header.setUint32(16, copy.batteryRam.length, Endian.little);
      var offset = _headerBytes;
      bytes.setRange(offset, offset + metadata.length, metadata);
      offset += metadata.length;
      bytes.setRange(offset, offset + copy.state.length, copy.state);
      offset += copy.state.length;
      bytes.setRange(offset, bytes.length, copy.batteryRam);
      await directory.create(recursive: true);
      final temporary = File('${directory.path}/session.pending');
      try {
        await temporary.writeAsBytes(bytes, flush: true);
        await temporary.rename('${directory.path}/session.${next % 2}');
        _sequence = next;
      } finally {
        if (await temporary.exists()) await temporary.delete();
      }
    });
  }

  NesSessionSnapshot _decode(Uint8List bytes) {
    void require(bool condition) {
      if (!condition) throw const FormatException('Invalid NES save.');
    }

    require(bytes.length >= _headerBytes);
    require(ascii.decode(bytes.sublist(0, 8), allowInvalid: true) == _magic);
    final header = ByteData.sublistView(bytes);
    final metaLength = header.getUint32(8, Endian.little);
    final stateLength = header.getUint32(12, Endian.little);
    final batteryLength = header.getUint32(16, Endian.little);
    require(
      metaLength <= maxMetadataBytes &&
          stateLength > 0 &&
          stateLength <= maxStateBytes &&
          batteryLength <= maxBatteryBytes,
    );
    require(
      bytes.length == _headerBytes + metaLength + stateLength + batteryLength,
    );
    final decoded = jsonDecode(
      utf8.decode(bytes.sublist(_headerBytes, _headerBytes + metaLength)),
    );
    require(decoded is Map<String, dynamic>);
    final meta = decoded as Map<String, dynamic>;
    require(
      meta['schema'] == 1 && meta['core'] == coreId && meta['rom'] == romSha256,
    );
    require(
      meta['sequence'] is int &&
          (meta['sequence'] as int) > 0 &&
          (meta['sequence'] as int) < 0x1fffffffffffff,
    );
    require(meta['savedAt'] is String);
    final time = DateTime.tryParse(meta['savedAt'] as String);
    require(time != null);
    final stateStart = _headerBytes + metaLength;
    final state = Uint8List.sublistView(
      bytes,
      stateStart,
      stateStart + stateLength,
    );
    final battery = Uint8List.sublistView(bytes, stateStart + stateLength);
    require(
      meta['stateHash'] == sha256.convert(state).toString() &&
          meta['batteryHash'] == sha256.convert(battery).toString(),
    );
    return NesSessionSnapshot(
      state: state,
      batteryRam: battery,
      sequence: meta['sequence'] as int,
      savedAt: time!,
    );
  }
}
