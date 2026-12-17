import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;
import 'package:vrlizate_apps/vrlizate_apps.dart';

import 'package:vrlizate_scene/vrlizate_scene.dart';
import 'retro_game.dart';

/// A side-scrolling playfield made of real geometry, shared by both eyes.
/// Static boxes are baked by color: scenery never creates a draw per tile.
class RetroWorld {
  RetroWorld(this.level) {
    _build();
  }
  final VrlzRetroLevel level;
  final scene = Scene();
  final world = Node(name: 'retro_playfield');
  final _far = Node(name: 'retro_parallax_far');
  final _middle = Node(name: 'retro_parallax_middle');
  final _hero = Node(name: 'retro_hero');
  final _leftLeg = Node(), _rightLeg = Node();
  final Map<int, Node> _enemies = {}, _gems = {};
  final List<Node> _shots = [];
  double _scroll = 7.5;
  bool get neon => level.theme == 'neon';
  static const tileScale = .65;

  Node _box(
    double x,
    double y,
    double z,
    double w,
    double h,
    double d,
    int color,
  ) {
    return Node(
        mesh: Mesh(CuboidGeometry(vm.Vector3(w, h, d)), _material(color)),
      )
      ..raycastable = false
      ..localTransform = vm.Matrix4.translationValues(-x, y, z);
  }

  static UnlitMaterial _material(int color) => UnlitMaterial()
    ..baseColorFactor = vm.Vector4(
      ((color >> 16) & 255) / 255,
      ((color >> 8) & 255) / 255,
      (color & 255) / 255,
      1,
    )
    ..vertexColorWeight = 1;

  void _build() {
    VrSky.applyGradient(
      scene,
      neon
          ? VrSky.interior(
              ceiling: vm.Vector3(.025, .035, .12),
              walls: vm.Vector3(.075, .10, .22),
              floor: vm.Vector3(.015, .025, .055),
            )
          : VrSky.day(sunDirection: vm.Vector3(-.6, 1, .4)),
      intensity: .65,
    );
    scene.add(_far);
    scene.add(_middle);
    scene.add(world);
    world.localTransform = vm.Matrix4.diagonal3Values(
      tileScale,
      tileScale,
      tileScale,
    );
    final terrain = _Boxes();
    for (var row = 0; row < level.height; row++) {
      for (var col = 0; col < level.width; col++) {
        final tile = level.rows[row][col];
        final y = (level.height - 1 - row).toDouble();
        if (tile == '#') {
          final top = row == 0 || level.rows[row - 1][col] != '#';
          terrain.add(
            col + .5,
            y + .5,
            -.12,
            .985,
            .985,
            1.15,
            neon ? 0x263450 : 0xAB6947,
          );
          if (top) {
            terrain.add(
              col + .5,
              y + .94,
              -.1,
              1,
              .14,
              1.24,
              neon ? 0x39D9E8 : 0x8DC95A,
            );
            terrain.add(
              col + .5,
              y + .78,
              .477,
              .94,
              .16,
              .035,
              neon ? 0x173455 : 0x587A39,
            );
          }
          if (row % 2 == 0) {
            terrain.add(
              col + .5,
              y + .42,
              .468,
              .075,
              .55,
              .028,
              neon ? 0x344564 : 0xC17F53,
            );
          }
        } else if (tile == '^') {
          // The entire tile is hazardous; its tallest tip reaches that same
          // one-tile boundary so a clear-looking jump cannot hit unseen space.
          terrain.add(col + .5, y + .04, .05, 1, .08, .65, 0xCA3F64);
          for (var i = 0; i < 3; i++) {
            terrain.add(
              col + .17 + i * .32,
              y + .43,
              .05,
              .26,
              .86,
              .5,
              neon ? 0xFF5989 : 0xCA3F64,
            );
            terrain.add(
              col + .17 + i * .32,
              y + .91,
              .05,
              .09,
              .18,
              .3,
              0xFFF1C9,
            );
          }
        } else if (tile == 'K') {
          terrain.add(col + .25, y + .7, -.1, .08, 1.4, .08, 0xF4E6CE);
          terrain.add(col + .57, y + 1.19, -.1, .6, .4, .09, 0x57E5BD);
          terrain.add(col + .5, y + .04, 0, 1, .08, 1, 0x37A798);
        } else if (tile == 'G') {
          for (final side in [-.75, .75]) {
            terrain.add(
              col + .5 + side,
              y + 1,
              -.1,
              .22,
              2.1,
              .55,
              neon ? 0x58F9E7 : 0xFFF0B1,
            );
          }
          terrain.add(
            col + .5,
            y + 2,
            -.1,
            1.7,
            .24,
            .55,
            neon ? 0xAE77FA : 0xE3AA5D,
          );
          terrain.add(col + .5, y + .04, -.1, 1.65, .1, .85, 0x5AD6B6);
        }
      }
    }
    terrain.emit(world);
    _buildBackground();
    // Original small voxel adventurer: cream visor and coral jacket, or a
    // violet machine pilot. No commercial sprites or textures are included.
    final suit = neon ? 0xC78AF1 : 0xEF7C62;
    _hero.add(_box(0, .46, 0, .5, .39, .4, suit));
    _hero.add(_box(0, .77, 0, .52, .3, .43, neon ? 0x8362CD : 0xF4CDA2));
    _hero.add(_box(.06, .78, .231, .3, .12, .025, 0x16324A));
    _hero.add(_box(-.13, .96, 0, .3, .09, .36, neon ? 0x5AF1F3 : 0x80C79B));
    _hero.add(_box(-.31, .43, 0, .13, .31, .24, neon ? 0x3A4E83 : 0xDE5E53));
    _hero.add(_box(.33, .49, .015, .2, .18, .25, neon ? 0x5AF1F3 : 0xF4CDA2));
    _leftLeg.add(_box(-.14, .12, 0, .18, .25, .29, 0x283F65));
    _rightLeg.add(_box(.14, .12, 0, .18, .25, .29, 0x283F65));
    _hero.add(_leftLeg);
    _hero.add(_rightLeg);
    world.add(_hero);
    for (var i = 0; i < RetroGame.maxBullets; i++) {
      final node = _box(0, 0, .1, .28, .10, .16, 0xFCDF80)..visible = false;
      _shots.add(node);
      world.add(node);
    }
    // A stationary museum-like base emphasizes the diorama and gives the
    // viewer a fixed reference while the level scrolls behind it.
    scene.add(_box(0, -.35, .3, 16, .25, 2.9, neon ? 0x13223E : 0x244943));
    scene.add(_box(0, -.21, 1.72, 16, .05, .06, neon ? 0x54E7EC : 0xDACE8D));
  }

  void _buildBackground() {
    final far = _Boxes(), middle = _Boxes();
    for (var i = -3; i < 22; i++) {
      final x = i * 3.2;
      if (neon) {
        final h = 3.0 + (i * 7 % 5).abs();
        far.add(x, h / 2, -7, 2.5, h, 1.6, 0x172744);
        far.add(x, h + .06, -7, 2.6, .10, 1.7, 0x5761A5);
        for (var w = 0; w < 3; w++) {
          for (var r = 0; r < 4; r++) {
            far.add(
              x - .65 + w * .63,
              .8 + r * 1.1,
              -6.18,
              .12,
              .34,
              .03,
              (w + r + i) % 3 == 0 ? 0x765AD1 : 0x326D8F,
            );
          }
        }
        middle.add(x, 1.2, -3.5, .2, 2.4, .2, 0x365C74);
        middle.add(x, 2.4, -3.5, 1.5, .16, .25, 0x58A7B2);
      } else {
        final h = 2.3 + (i % 4).abs() * .55;
        far.add(x, h / 2, -8, 4.5, h, 2.5, 0x82BCA3);
        far.add(x + .5, h + .25, -8, 2.3, .7, 2, 0x9BCFB1);
        middle.add(x, .9, -3.6, .3, 1.8, .3, 0x967056);
        middle.add(x, 2.0, -3.6, 1.6, 1.2, .8, 0x4B9877);
        middle.add(x + .4, 2.7, -3.6, 1.1, .6, .7, 0x72B485);
        if (i % 3 == 0) {
          far.add(x, 7, -8, 2.5, .52, .8, 0xEDF3CF);
          far.add(x - .3, 7.35, -8, 1.2, .45, .7, 0xEDF3CF);
        }
      }
    }
    far.emit(_far);
    middle.emit(_middle);
    scene.add(
      _box(
        neon ? -5 : 5,
        neon ? 7.5 : 8.5,
        -10,
        1.6,
        1.6,
        .25,
        neon ? 0xA5B4DF : 0xFFE2A1,
      ),
    );
  }

  void sync(RetroGame game, double dt, double elapsed, {bool snap = false}) {
    final target = (game.hero.x + 2.0)
        .clamp(7.5, math.max(7.5, level.width - 7.5))
        .toDouble();
    _scroll = snap
        ? target
        : _scroll + (target - _scroll) * (1 - math.exp(-dt * 5));
    // In flutter_scene's left-handed view basis (screenRight = up x forward = -X),
    // negating world X maps +X in RetroGame (moving right) to screen-right (-X).
    world.localTransform = vm.Matrix4.translationValues(
      _scroll * tileScale,
      0,
      0,
    )..scaleByDouble(tileScale, tileScale, tileScale, 1);
    _far.localTransform = vm.Matrix4.translationValues(_scroll * .16, 0, 0);
    _middle.localTransform = vm.Matrix4.translationValues(_scroll * .3, 0, 0);
    _hero.localTransform =
        vm.Matrix4.translationValues(-game.hero.x, game.hero.y, .08)
          ..rotateY(-game.hero.facing * .25)
          ..scaleByDouble(1, RetroGame.heroHeight / 1.005, 1, 1);
    final stride = game.hero.grounded
        ? math.sin(elapsed * 15) * game.hero.vx.abs() * .018
        : .08;
    _leftLeg.localTransform = vm.Matrix4.translationValues(0, stride, 0);
    _rightLeg.localTransform = vm.Matrix4.translationValues(0, -stride, 0);
    for (final e in game.enemies) {
      final node = _enemies.putIfAbsent(e.id, () {
        final n = Node(name: 'retro_enemy_${e.id}');
        final sx = e.width / RetroGame.heroWidth;
        final sy = e.height / RetroGame.heroHeight;
        n.add(
          _box(
            0,
            .42 * sy,
            0,
            e.width,
            .76 * sy,
            .5,
            neon ? 0xE25B94 : 0x726396,
          ),
        );
        n.add(
          _box(
            0,
            .84 * sy,
            0,
            .5 * sx,
            .12 * sy,
            .5,
            e.boss ? 0xF5AD73 : 0x9D85B8,
          ),
        );
        n.add(_box(0, .69 * sy, .28, .43 * sx, .13 * sy, .04, 0xFBE9CB));
        n.add(_box(-.15 * sx, .70 * sy, .32, .07, .10, .02, 0x182D46));
        n.add(_box(.15 * sx, .70 * sy, .32, .07, .10, .02, 0x182D46));
        n.add(_box(-.22 * sx, .06 * sy, .02, .2 * sx, .12 * sy, .5, 0x33435F));
        n.add(_box(.22 * sx, .06 * sy, .02, .2 * sx, .12 * sy, .5, 0x33435F));
        world.add(n);
        return n;
      });
      node.visible = e.alive && (e.x - _scroll).abs() < 13;
      node.localTransform = vm.Matrix4.translationValues(-e.x, e.y, .08);
    }
    for (final g in game.gems) {
      final node = _gems.putIfAbsent(g.id, () {
        final n = _box(0, 0, 0, .22, .3, .16, neon ? 0x77F8E3 : 0xFFD67A);
        world.add(n);
        return n;
      });
      node.visible = !g.collected && (g.x - _scroll).abs() < 13;
      node.localTransform =
          vm.Matrix4.translationValues(
              -g.x,
              g.y + math.sin(elapsed * 3 + g.x) * .06,
              .2,
            )
            ..rotateZ(math.pi / 4)
            ..rotateY(elapsed * 1.5);
    }
    for (var i = 0; i < _shots.length; i++) {
      final node = _shots[i];
      node.visible = i < game.bullets.length;
      if (node.visible) {
        final b = game.bullets[i];
        node.localTransform = vm.Matrix4.translationValues(-b.x, b.y, .15);
      }
    }
  }
}

/// Bakes cuboids by palette color with face shading; a static level uses a
/// handful of mesh draws instead of hundreds of per-tile objects.
class _Boxes {
  final Map<int, List<double>> _positions = {}, _colors = {};
  void add(
    double x,
    double y,
    double z,
    double w,
    double h,
    double d,
    int color,
  ) {
    final cx = -x;
    final p = _positions.putIfAbsent(color, () => []),
        c = _colors.putIfAbsent(color, () => []);
    final corners = [
      [cx - w / 2, y - h / 2, z - d / 2],
      [cx + w / 2, y - h / 2, z - d / 2],
      [cx + w / 2, y + h / 2, z - d / 2],
      [cx - w / 2, y + h / 2, z - d / 2],
      [cx - w / 2, y - h / 2, z + d / 2],
      [cx + w / 2, y - h / 2, z + d / 2],
      [cx + w / 2, y + h / 2, z + d / 2],
      [cx - w / 2, y + h / 2, z + d / 2],
    ];
    const faces = [
      [4, 5, 6, 7],
      [1, 0, 3, 2],
      [0, 4, 7, 3],
      [5, 1, 2, 6],
      [7, 6, 2, 3],
      [0, 1, 5, 4],
    ];
    const shades = [1.0, .56, .70, .82, 1.10, .5];
    for (var f = 0; f < 6; f++) {
      for (final k in [0, 1, 2, 0, 2, 3]) {
        p.addAll(corners[faces[f][k]]);
        final s = shades[f];
        c.addAll([s, s, s, 1]);
      }
    }
  }

  void emit(Node parent) {
    for (final entry in _positions.entries) {
      parent.add(
        Node(
          mesh: Mesh(
            MeshGeometry.fromArrays(
              positions: Float32List.fromList(entry.value),
              colors: Float32List.fromList(_colors[entry.key]!),
              retainCpuData: false,
            ),
            RetroWorld._material(entry.key),
          ),
        )..raycastable = false,
      );
    }
  }
}
