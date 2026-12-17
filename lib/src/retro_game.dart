import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:vrlizate_apps/vrlizate_apps.dart';

class RetroHero {
  double x = 0, y = 0, vx = 0, vy = 0;
  int facing = 1, health = 3;
  bool grounded = false;
}

class RetroEnemy extends RetroHero {
  RetroEnemy(this.id, this.spawnX, this.spawnY, this.boss, this.maxHealth) {
    x = spawnX;
    y = spawnY;
    health = maxHealth;
  }
  final int id, maxHealth;
  final double spawnX, spawnY;
  final bool boss;
  bool get alive => health > 0;
  double _shotClock = 1;
  double get width => boss ? 1.25 : RetroGame.heroWidth;
  double get height => boss ? 1.35 : RetroGame.heroHeight;
}

class RetroGem {
  RetroGem(this.id, this.x, this.y);
  final int id;
  final double x, y;
  bool collected = false;
}

class RetroBullet {
  RetroBullet(this.x, this.y, this.vx, this.vy, this.enemy);
  double x, y, vx, vy;
  final bool enemy;
  double _life = 4;
}

/// Deterministic tile simulation. Coordinates use world-up Y; actor Y is feet.
/// Rendering, input devices, audio and the host's content hash stay outside it.
class RetroGame {
  RetroGame(this.level) {
    _levelKey = sha256
        .convert(utf8.encode(jsonEncode(level.toJson())))
        .toString();
    restart();
  }

  static const heroWidth = 0.65, heroHeight = 0.9;
  static const fixedStep = 1 / 120;
  static const maxFrameDelta = 0.1;
  static const maxBullets = 96;
  final VrlzRetroLevel level;
  final hero = RetroHero();
  final List<RetroEnemy> enemies = [];
  final List<RetroGem> gems = [];
  final List<RetroBullet> bullets = [];
  bool paused = false, won = false;
  int deaths = 0, eventSerial = 0;
  String? lastEvent;
  double checkpointX = 0, checkpointY = 0;
  double get goalX => _goalX;
  double get goalY => _goalY;
  int get gemsCollected => gems.where((gem) => gem.collected).length;
  bool get bossAlive => enemies.any((enemy) => enemy.boss && enemy.alive);
  bool get invulnerable => _invulnerable > 0;
  late final String _levelKey;
  double _spawnX = 0, _spawnY = 0, _goalX = 0, _goalY = 0;
  double _accumulator = 0, _coyote = 0, _jumpBuffer = 0;
  double _shotClock = 0, _invulnerable = 0;
  bool _jumpHeld = false;
  bool _firePending = false;
  final List<(double, double)> _checkpoints = [];

  void _event(String value) {
    lastEvent = value;
    eventSerial++;
  }

  void restart() {
    enemies.clear();
    gems.clear();
    bullets.clear();
    _checkpoints.clear();
    for (var row = 0; row < level.height; row++) {
      for (var col = 0; col < level.width; col++) {
        final x = col + 0.5, y = (level.height - 1 - row).toDouble();
        switch (level.rows[row][col]) {
          case 'S':
            _spawnX = x;
            _spawnY = y;
          case 'G':
            _goalX = x;
            _goalY = y;
          case '*':
            gems.add(RetroGem(gems.length, x, y + 0.5));
          case 'E':
          case 'B':
            final boss = level.rows[row][col] == 'B';
            enemies.add(
              RetroEnemy(
                enemies.length,
                x,
                y,
                boss,
                boss ? 12 : (level.mode == 'blaster' ? 3 : 1),
              ),
            );
          case 'K':
            _checkpoints.add((x, y));
        }
      }
    }
    checkpointX = _spawnX;
    checkpointY = _spawnY;
    paused = won = false;
    deaths = 0;
    _resetHero();
    lastEvent = null;
    eventSerial = 0;
  }

  void _resetHero() {
    hero
      ..x = checkpointX
      ..y = checkpointY
      ..vx = 0
      ..vy = 0
      ..facing = 1
      ..health = 3
      ..grounded = _solid(hero.x.floor(), (hero.y - 0.01).floor());
    _accumulator = _jumpBuffer = _shotClock = 0;
    _coyote = hero.grounded ? 0.1 : 0;
    _invulnerable = 0.8;
    _jumpHeld = false;
    _firePending = false;
    bullets.clear();
  }

  /// Return to the current checkpoint without erasing gems or defeated enemies.
  void respawn() {
    won = false;
    _resetHero();
    _event('respawn');
  }

  void _die() {
    deaths++;
    respawn();
    _event('death');
  }

  /// Release device input on lifecycle/route changes without moving actors.
  void releaseInput() {
    _jumpHeld = false;
    _jumpBuffer = _accumulator = 0;
    _firePending = false;
  }

  void update(
    double dt, {
    required double move,
    required bool jump,
    required bool fire,
    bool dashAction = false,
  }) {
    if (paused || won) {
      _jumpHeld = jump;
      _jumpBuffer = _accumulator = 0;
      _firePending = false;
      return;
    }
    if (!dt.isFinite || dt <= 0) return;
    if (jump && !_jumpHeld) _jumpBuffer = 0.12;
    if (!jump && _jumpHeld && hero.vy > 0) hero.vy *= 0.45;
    _jumpHeld = jump;
    _firePending |= fire;
    final axis = move.isFinite ? move.clamp(-1.0, 1.0) : 0.0;
    _accumulator += math.min(dt, maxFrameDelta);
    var steps = 0;
    while (_accumulator + 1e-10 >= fixedStep && steps++ < 13) {
      _accumulator = math.max(0, _accumulator - fixedStep);
      _step(axis, fire || _firePending, dashAction: dashAction);
      _firePending = false;
      if (won) {
        _accumulator = 0;
        break;
      }
    }
  }

  void _step(double move, bool fire, {bool dashAction = false}) {
    const dt = fixedStep;
    _invulnerable = math.max(0, _invulnerable - dt);
    _shotClock = math.max(0, _shotClock - dt);
    _coyote = hero.grounded ? 0.1 : math.max(0, _coyote - dt);
    _jumpBuffer = math.max(0, _jumpBuffer - dt);
    if (_jumpBuffer > 0 && _coyote > 0) {
      hero.vy = _jumpHeld ? 13.5 : 8.5;
      hero.grounded = false;
      _coyote = _jumpBuffer = 0;
      _event('jump');
    }
    if (move.abs() > 0.05) hero.facing = move.sign.toInt();
    final target = move * 5.2;
    final change = (move == 0 ? 42 : 52) * dt;
    hero.vx += (target - hero.vx).clamp(-change, change);
    hero.vy = math.max(-26, hero.vy - 27 * dt);
    final previousY = hero.y;
    _move(hero, heroWidth, heroHeight, dt);
    if (hero.y < -3 || _touchesTile('^')) {
      _die();
      return;
    }
    for (final point in _checkpoints) {
      if (_overlap(
            hero.x,
            hero.y,
            heroWidth,
            heroHeight,
            point.$1,
            point.$2,
            0.8,
            1,
          ) &&
          (checkpointX != point.$1 || checkpointY != point.$2)) {
        checkpointX = point.$1;
        checkpointY = point.$2;
        _event('checkpoint');
      }
    }
    for (final gem in gems) {
      if (!gem.collected &&
          _overlap(
            hero.x,
            hero.y,
            heroWidth,
            heroHeight,
            gem.x,
            gem.y - 0.3,
            0.6,
            0.6,
          )) {
        gem.collected = true;
        _event('gem');
      }
    }
    if ((fire && level.mode == 'blaster' || dashAction) && _shotClock <= 0) {
      _shotClock = level.mode == 'blaster' ? 0.18 : 0.28;
      if (dashAction && level.mode != 'blaster') {
        hero.vx = hero.facing * 6.8;
      }
      _shoot(
        hero.x + hero.facing * 0.48,
        hero.y + 0.52,
        hero.facing * 12.0,
        0,
        false,
      );
      _event('shoot');
    }
    for (final enemy in enemies) {
      if (!enemy.alive) continue;
      if (level.mode == 'platformer' || enemy.boss) {
        final edge = enemy.x + enemy.facing * (enemy.width / 2 + 0.12);
        if ((enemy.x - enemy.spawnX).abs() > 2.2) {
          enemy.facing = enemy.x > enemy.spawnX ? -1 : 1;
        } else if (enemy.grounded &&
            !_solid(edge.floor(), (enemy.y - 0.1).floor())) {
          enemy.facing *= -1;
        }
        enemy.vx = enemy.facing * (enemy.boss ? 0.65 : 1.0);
      } else {
        enemy.vx = 0;
        enemy.facing = hero.x < enemy.x ? -1 : 1;
      }
      final attemptedVx = enemy.vx;
      enemy.vy = math.max(-26, enemy.vy - 27 * dt);
      _move(enemy, enemy.width, enemy.height, dt);
      if (attemptedVx != 0 && enemy.vx == 0) enemy.facing *= -1;
      if (enemy.y < -3) {
        enemy.health = 0;
        enemy.y = -3;
        enemy.vx = enemy.vy = 0;
        continue;
      }
      if (_overlap(
        hero.x,
        hero.y,
        heroWidth,
        heroHeight,
        enemy.x,
        enemy.y,
        enemy.width,
        enemy.height,
      )) {
        if (level.mode == 'platformer' &&
            hero.vy <= 0 &&
            previousY >= enemy.y + enemy.height - 0.16) {
          enemy.health--;
          hero.y = enemy.y + enemy.height;
          hero.vy = 8.2;
          hero.grounded = false;
          _event(enemy.alive ? 'stomp' : (enemy.boss ? 'boss' : 'enemy'));
        } else {
          _hurt(enemy.x);
        }
      }
      enemy._shotClock = math.max(0, enemy._shotClock - dt);
      if (enemy.alive &&
          level.mode == 'blaster' &&
          enemy._shotClock == 0 &&
          (hero.x - enemy.x).abs() < 18) {
        enemy._shotClock = enemy.boss ? 0.8 : 1.8;
        final dx = hero.x - enemy.x, dy = hero.y + 0.45 - (enemy.y + 0.6);
        final distance = math.max(0.1, math.sqrt(dx * dx + dy * dy));
        _shoot(
          enemy.x,
          enemy.y + 0.6,
          dx / distance * 4.8,
          dy / distance * 4.8,
          true,
        );
      }
    }
    _advanceBullets(dt);
    if (!bossAlive &&
        _overlap(
          hero.x,
          hero.y,
          heroWidth,
          heroHeight,
          _goalX,
          _goalY,
          0.8,
          1,
        )) {
      won = true;
      hero.vx = hero.vy = 0;
      _event('win');
    }
  }

  void _hurt(double sourceX) {
    if (_invulnerable > 0) return;
    hero.health--;
    if (hero.health <= 0) {
      _die();
    } else {
      _invulnerable = 1;
      hero.vx = hero.x < sourceX ? -5 : 5;
      hero.vy = 4;
      _event('hurt');
    }
  }

  void _shoot(double x, double y, double vx, double vy, bool enemy) {
    if (bullets.length < maxBullets) {
      bullets.add(RetroBullet(x, y, vx, vy, enemy));
    }
  }

  void _advanceBullets(double dt) {
    // Iterate a copy because death clears every projectile immediately.
    for (final bullet in List<RetroBullet>.of(bullets)) {
      if (!bullets.contains(bullet)) continue;
      bullet.x += bullet.vx * dt;
      bullet.y += bullet.vy * dt;
      bullet._life -= dt;
      if (bullet._life <= 0 ||
          bullet.x < 0 ||
          bullet.x > level.width ||
          bullet.y < -2 ||
          bullet.y > level.height + 2 ||
          _solid(bullet.x.floor(), bullet.y.floor())) {
        bullets.remove(bullet);
        continue;
      }
      if (bullet.enemy) {
        if (_overlap(
          hero.x,
          hero.y,
          heroWidth,
          heroHeight,
          bullet.x,
          bullet.y - 0.08,
          0.16,
          0.16,
        )) {
          bullets.remove(bullet);
          _hurt(bullet.x - bullet.vx * dt);
        }
      } else {
        for (final enemy in enemies) {
          if (enemy.alive &&
              _overlap(
                enemy.x,
                enemy.y,
                enemy.width,
                enemy.height,
                bullet.x,
                bullet.y - 0.08,
                0.16,
                0.16,
              )) {
            enemy.health--;
            bullets.remove(bullet);
            _event(enemy.alive ? 'hit' : (enemy.boss ? 'boss' : 'enemy'));
            break;
          }
        }
      }
    }
  }

  bool _solid(int x, int y) => x < 0 || x >= level.width || _tile(x, y) == '#';
  String _tile(int x, int y) =>
      x < 0 || x >= level.width || y < 0 || y >= level.height
      ? '.'
      : level.rows[level.height - 1 - y][x];

  bool _touchesTile(String tile) {
    for (
      var x = (hero.x - heroWidth / 2 + 0.001).floor();
      x <= (hero.x + heroWidth / 2 - 0.001).floor();
      x++
    ) {
      for (
        var y = (hero.y + 0.001).floor();
        y <= (hero.y + heroHeight - 0.001).floor();
        y++
      ) {
        if (_tile(x, y) == tile) return true;
      }
    }
    return false;
  }

  void _move(RetroHero actor, double width, double height, double dt) {
    const epsilon = 0.00001;
    actor.x += actor.vx * dt;
    for (
      var x = (actor.x - width / 2 + epsilon).floor();
      x <= (actor.x + width / 2 - epsilon).floor();
      x++
    ) {
      for (
        var y = (actor.y + epsilon).floor();
        y <= (actor.y + height - epsilon).floor();
        y++
      ) {
        if (!_solid(x, y)) continue;
        if (actor.vx > 0) actor.x = math.min(actor.x, x - width / 2);
        if (actor.vx < 0) actor.x = math.max(actor.x, x + 1 + width / 2);
        actor.vx = 0;
      }
    }
    actor.y += actor.vy * dt;
    actor.grounded = false;
    for (
      var x = (actor.x - width / 2 + epsilon).floor();
      x <= (actor.x + width / 2 - epsilon).floor();
      x++
    ) {
      for (
        var y = (actor.y + epsilon).floor();
        y <= (actor.y + height - epsilon).floor();
        y++
      ) {
        if (!_solid(x, y)) continue;
        if (actor.vy < 0) {
          actor.y = math.max(actor.y, y + 1.0);
          actor.grounded = true;
        } else if (actor.vy > 0) {
          actor.y = math.min(actor.y, y - height);
        }
        actor.vy = 0;
      }
    }
  }

  static bool _overlap(
    double ax,
    double ay,
    double aw,
    double ah,
    double bx,
    double by,
    double bw,
    double bh,
  ) => (ax - bx).abs() < (aw + bw) / 2 && ay < by + bh && ay + ah > by;

  Map<String, Object?> _actorJson(RetroHero actor) => {
    'x': actor.x,
    'y': actor.y,
    'vx': actor.vx,
    'vy': actor.vy,
    'facing': actor.facing,
    'health': actor.health,
    'grounded': actor.grounded,
  };

  Map<String, Object?> toJson() => {
    'schema': 1,
    'level': _levelKey,
    'hero': _actorJson(hero),
    'enemies': [
      for (final enemy in enemies)
        {..._actorJson(enemy), 'id': enemy.id, 'shotClock': enemy._shotClock},
    ],
    'gems': [
      for (final gem in gems)
        if (gem.collected) gem.id,
    ],
    'bullets': [
      for (final bullet in bullets)
        {
          'x': bullet.x,
          'y': bullet.y,
          'vx': bullet.vx,
          'vy': bullet.vy,
          'enemy': bullet.enemy,
          'life': bullet._life,
        },
    ],
    'checkpoint': [checkpointX, checkpointY],
    'deaths': deaths,
    'won': won,
    'accumulator': _accumulator,
    'coyote': _coyote,
    'jumpBuffer': _jumpBuffer,
    'jumpHeld': _jumpHeld,
    'firePending': _firePending,
    'shotClock': _shotClock,
    'invulnerable': _invulnerable,
  };

  /// Reject invalid/incompatible saves atomically, preserving the live session.
  /// The host additionally binds its save file to the complete package hash.
  bool restore(Map<String, Object?> json) {
    try {
      void require(bool value) {
        if (!value) throw const FormatException('Invalid retro save.');
      }

      double number(Object? value, double min, double max) {
        require(value is num && value.isFinite && value >= min && value <= max);
        return (value as num).toDouble();
      }

      int integer(Object? value, int min, int max) {
        require(value is int && value >= min && value <= max);
        return value as int;
      }

      bool boolean(Object? value) {
        require(value is bool);
        return value as bool;
      }

      Map<String, Object?> map(Object? value) {
        require(value is Map<String, Object?>);
        return value as Map<String, Object?>;
      }

      RetroHero actor(Object? value, int maxHealth) {
        final data = map(value);
        final facing = integer(data['facing'], -1, 1);
        require(facing != 0);
        return RetroHero()
          ..x = number(data['x'], 0, level.width.toDouble())
          ..y = number(data['y'], -3, level.height + 3.0)
          ..vx = number(data['vx'], -26, 26)
          ..vy = number(data['vy'], -26, 16)
          ..facing = facing
          ..health = integer(data['health'], 0, maxHealth)
          ..grounded = boolean(data['grounded']);
      }

      require(
        json['schema'] is int &&
            json['schema'] == 1 &&
            json['level'] == _levelKey,
      );
      final restoredHero = actor(json['hero'], 3);
      require(restoredHero.health > 0);
      final enemyData = json['enemies'];
      require(enemyData is List && enemyData.length == enemies.length);
      final restoredEnemies = <(RetroHero, double)>[];
      for (var index = 0; index < enemies.length; index++) {
        final data = map((enemyData as List)[index]);
        require(data['id'] == index);
        restoredEnemies.add((
          actor(data, enemies[index].maxHealth),
          number(data['shotClock'], 0, 2),
        ));
      }
      final gemData = json['gems'];
      require(gemData is List && gemData.length <= gems.length);
      final collected = <int>{};
      for (final id in gemData as List) {
        require(collected.add(integer(id, 0, gems.length - 1)));
      }
      final bulletData = json['bullets'];
      require(bulletData is List && bulletData.length <= maxBullets);
      final restoredBullets = <RetroBullet>[];
      for (final item in bulletData as List) {
        final data = map(item);
        restoredBullets.add(
          RetroBullet(
            number(data['x'], 0, level.width.toDouble()),
            number(data['y'], -2, level.height + 2.0),
            number(data['vx'], -16, 16),
            number(data['vy'], -16, 16),
            boolean(data['enemy']),
          ).._life = number(data['life'], 0, 4),
        );
      }
      final checkpoint = json['checkpoint'];
      require(checkpoint is List && checkpoint.length == 2);
      final cx = number((checkpoint as List)[0], 0, level.width.toDouble());
      final cy = number(checkpoint[1], 0, level.height.toDouble());
      require(
        (cx == _spawnX && cy == _spawnY) || _checkpoints.contains((cx, cy)),
      );
      final nextDeaths = integer(json['deaths'], 0, 1000000000);
      final nextWon = boolean(json['won']);
      final accumulator = number(json['accumulator'], 0, fixedStep + 1e-8);
      final coyote = number(json['coyote'], 0, 0.1);
      final buffer = number(json['jumpBuffer'], 0, 0.12);
      final held = boolean(json['jumpHeld']);
      final firePending = boolean(json['firePending']);
      final shotClock = number(json['shotClock'], 0, 0.18);
      final invulnerability = number(json['invulnerable'], 0, 1);
      void apply(RetroHero target, RetroHero source) {
        target
          ..x = source.x
          ..y = source.y
          ..vx = source.vx
          ..vy = source.vy
          ..facing = source.facing
          ..health = source.health
          ..grounded = source.grounded;
      }

      apply(hero, restoredHero);
      for (var index = 0; index < enemies.length; index++) {
        apply(enemies[index], restoredEnemies[index].$1);
        enemies[index]._shotClock = restoredEnemies[index].$2;
      }
      for (final gem in gems) {
        gem.collected = collected.contains(gem.id);
      }
      bullets
        ..clear()
        ..addAll(restoredBullets);
      checkpointX = cx;
      checkpointY = cy;
      deaths = nextDeaths;
      won = nextWon;
      _accumulator = accumulator;
      _coyote = coyote;
      _jumpBuffer = buffer;
      _jumpHeld = held;
      _firePending = firePending;
      _shotClock = shotClock;
      _invulnerable = invulnerability;
      _event('restored');
      return true;
    } on FormatException {
      return false;
    }
  }
}
