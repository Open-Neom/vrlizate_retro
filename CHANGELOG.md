## 1.0.0

- Extracted multi-console retro gaming and 2.5D/3D arcade platformer engine into the public VRlizate SDK:
  - `RetroConsoleSystem` (NES, GB, GBC, GBA hardware profiles, aspect ratios, header validators, and strict BYOR bounds).
  - `RetroRomLibrary` & `NesSessionStore` (Bring-Your-Own-ROM local library and battery SRAM/save-state persistence).
  - `NesButtons`, `NesInput`, `NesFrameButtons`, and `NesDeviceReadiness` (12-bit unified libretro joypad mapping from `RemoteControllerState` with neutral-entry safety and opposing-dpad guard).
  - `RetroGame` & `RetroWorld` (deterministic 120 Hz tile platformer physics + stereoscopic `flutter_scene` 3D renderer for `vrlizate.retro2d.v1` levels).
