import 'dart:typed_data';

/// Retro console hardware targets supported by VRlizate's unified Retro Room.
///
/// NES uses the pinned FCEUmm libretro core (`libvrlizate_nes.so`), while
/// GB, GBC, and GBA share the pinned MPL-2.0 mGBA 0.10.5 libretro core
/// (`libvrlizate_mgba.so`) via the shared `vrlizate_retro_*` C ABI.
enum RetroConsoleSystem {
  nes(
    shortLabel: 'NES',
    displayName: 'NES 8-Bit',
    fileExtension: 'nes',
    libraryName: 'libvrlizate_nes.so',
    symbolPrefix: 'vrlizate_nes_',
    defaultWidth: 256,
    defaultHeight: 240,
    defaultAspectRatio: 4 / 3,
    accentColorValue: 0xFFFF5964,
    hasShoulders: false,
    controlsHint: 'A: Saltar · B/X: Acción · L+◀/▶: Cambiar ROM',
    maxRomBytes: 4 * 1024 * 1024 + 528,
  ),
  gb(
    shortLabel: 'GB',
    displayName: 'Game Boy',
    fileExtension: 'gb',
    libraryName: 'libvrlizate_mgba.so',
    symbolPrefix: 'vrlizate_retro_',
    defaultWidth: 160,
    defaultHeight: 144,
    defaultAspectRatio: 10 / 9,
    accentColorValue: 0xFF8BAC0F,
    hasShoulders: false,
    controlsHint: 'Cruceta: Mover · A/B: Acción · L+◀/▶: Cambiar ROM',
    maxRomBytes: 8 * 1024 * 1024,
  ),
  gbc(
    shortLabel: 'GBC',
    displayName: 'Game Boy Color',
    fileExtension: 'gbc',
    libraryName: 'libvrlizate_mgba.so',
    symbolPrefix: 'vrlizate_retro_',
    defaultWidth: 160,
    defaultHeight: 144,
    defaultAspectRatio: 10 / 9,
    accentColorValue: 0xFFA855F7,
    hasShoulders: false,
    controlsHint: 'Cruceta: Volar · A/B: Color/Sonido · L+◀/▶: Cambiar ROM',
    maxRomBytes: 8 * 1024 * 1024,
  ),
  gba(
    shortLabel: 'GBA',
    displayName: 'Game Boy Advance',
    fileExtension: 'gba',
    libraryName: 'libvrlizate_mgba.so',
    symbolPrefix: 'vrlizate_retro_',
    defaultWidth: 240,
    defaultHeight: 160,
    defaultAspectRatio: 3 / 2,
    accentColorValue: 0xFF38BDF8,
    hasShoulders: true,
    controlsHint: 'Cruceta: Mover · A/B: Acción · L/R: Hombros · START: Reiniciar',
    maxRomBytes: 32 * 1024 * 1024,
  );

  const RetroConsoleSystem({
    required this.shortLabel,
    required this.displayName,
    required this.fileExtension,
    required this.libraryName,
    required this.symbolPrefix,
    required this.defaultWidth,
    required this.defaultHeight,
    required this.defaultAspectRatio,
    required this.accentColorValue,
    required this.hasShoulders,
    required this.controlsHint,
    required this.maxRomBytes,
  });

  final String shortLabel;
  final String displayName;
  final String fileExtension;
  final String libraryName;
  final String symbolPrefix;
  final int defaultWidth;
  final int defaultHeight;
  final double defaultAspectRatio;
  final int accentColorValue;
  final bool hasShoulders;
  final String controlsHint;
  final int maxRomBytes;

  static const supportedExtensions = <String>['nes', 'gb', 'gbc', 'gba'];

  static RetroConsoleSystem? fromExtension(String ext) {
    final lower = ext.toLowerCase().replaceFirst('.', '');
    for (final system in values) {
      if (system.fileExtension == lower) return system;
    }
    return null;
  }

  /// Detects console hardware from ROM header signatures first, falling back to
  /// [fileName] extension when needed. Returns null for unsupported/corrupt data.
  static RetroConsoleSystem? detectFromRom({
    required Uint8List bytes,
    String? fileName,
  }) {
    if (bytes.length < 16) return null;

    // 1. iNES / NES 2.0 header ("NES\x1A")
    if (bytes[0] == 0x4E &&
        bytes[1] == 0x45 &&
        bytes[2] == 0x53 &&
        bytes[3] == 0x1A) {
      if (bytes.length > nes.maxRomBytes) return null;
      return nes;
    }

    // Reject compressed archives before probing cartridge headers.
    if (bytes[0] == 0x50 &&
        bytes[1] == 0x4B &&
        bytes[2] == 0x03 &&
        bytes[3] == 0x04) {
      return null;
    }

    // 2. GBA header: ARM unconditional branch byte 0xEA at [3] + fixed 0x96 at [0xB2]
    if (bytes.length >= 512 &&
        bytes.length <= gba.maxRomBytes &&
        bytes[3] == 0xEA &&
        bytes[0xB2] == 0x96) {
      return gba;
    }

    // 3. Game Boy / Game Boy Color header signature at 0x104..0x107
    if (bytes.length >= 512 &&
        bytes.length <= gbc.maxRomBytes &&
        bytes[0x104] == 0xCE &&
        bytes[0x105] == 0xED &&
        bytes[0x106] == 0x66 &&
        bytes[0x107] == 0x66) {
      final cgbFlag = bytes[0x143];
      if (cgbFlag == 0x80 || cgbFlag == 0xC0) return gbc;
      if (fileName != null && fileName.toLowerCase().endsWith('.gbc')) {
        return gbc;
      }
      return gb;
    }

    // 4. Extension fallback for valid-sized homebrew ROMs with non-standard logos
    if (fileName != null) {
      final dot = fileName.lastIndexOf('.');
      if (dot >= 0 && dot + 1 < fileName.length) {
        final byExt = fromExtension(fileName.substring(dot + 1));
        if (byExt != null &&
            byExt != nes &&
            bytes.length >= 512 &&
            bytes.length <= byExt.maxRomBytes) {
          return byExt;
        }
      }
    }
    return null;
  }
}

/// Unified playable cartridge entry shown in the Multi-Console Retro Room deck.
class RetroCartridgeEntry {
  const RetroCartridgeEntry({
    required this.id,
    required this.title,
    required this.system,
    required this.romSha256,
    required this.hardwareSummary,
    this.romBytes,
    this.assetPath,
    this.filePath,
    this.isUserImported = false,
  }) : assert(
         romBytes != null || assetPath != null || filePath != null,
         'Cartridge requires romBytes, assetPath, or filePath.',
       );

  final String id;
  final String title;
  final RetroConsoleSystem system;
  final String romSha256;
  final String hardwareSummary;
  final Uint8List? romBytes;
  final String? assetPath;
  final String? filePath;
  final bool isUserImported;
}
