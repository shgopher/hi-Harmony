// tests/gameworld.test.ts
// 与 ArkTS 版同一组用例：不依赖 Cocos 编辑器，可在 Node 里直接跑
import { DESIGN_H, FIXED_DT, GameState, PADDLE_Y } from '../assets/scripts/core/GameConfig';
import { GameWorld } from '../assets/scripts/core/GameWorld';
import { Brick } from '../assets/scripts/core/GameTypes';

let passed = 0;
const failures: string[] = [];

function eq(name: string, actual: number | boolean | string, expected: number | boolean | string): void {
  if (actual === expected) {
    passed++;
    return;
  }
  failures.push(`${name}: expect ${expected}, actual ${actual}`);
}

function ok(name: string, cond: boolean): void {
  eq(name, cond, true);
}

// 只留一块砖 + 一块远处的砖，避免清关奖励影响分数断言
function isolateBrick(world: GameWorld): Brick {
  for (let i = 0; i < world.bricks.items.length; i++) {
    world.bricks.items[i].active = false;
  }
  const brick = world.bricks.items[0];
  brick.active = true;
  brick.hp = 1;
  brick.x = 180;
  brick.y = 200;
  brick.w = 40;
  brick.h = 18;
  const far = world.bricks.items[1];
  far.active = true;
  far.hp = 1;
  far.x = 40;
  far.y = 460;
  far.w = 40;
  far.h = 18;
  return brick;
}

function run(): void {
  // 1. 重开
  {
    const world = new GameWorld();
    world.restart();
    eq('restart.state', world.state, GameState.Playing);
    eq('restart.score', world.score, 0);
    eq('restart.lives', world.lives, 3);
    eq('restart.level', world.levelIndex, 0);
    ok('restart.ballStuck', world.ball.stuck);
  }

  // 2. 发球
  {
    const world = new GameWorld();
    world.restart();
    world.launch();
    ok('launch.notStuck', !world.ball.stuck);
    ok('launch.vyNegative', world.ball.vy < 0);
    ok('launch.hasVx', Math.abs(world.ball.vx) > 0);
  }

  // 3. 左墙反弹
  {
    const world = new GameWorld();
    world.restart();
    world.ball.stuck = false;
    world.ball.x = 10;
    world.ball.y = 300;
    world.ball.vx = -500;
    world.ball.vy = 0;
    world.step(FIXED_DT);
    ok('wall.vxFlipped', world.ball.vx > 0);
    ok('wall.inside', world.ball.x >= world.ball.r);
  }

  // 4. 命中砖块
  {
    const world = new GameWorld();
    world.restart();
    const brick = isolateBrick(world);
    world.ball.stuck = false;
    world.ball.x = brick.x;
    world.ball.y = brick.bottom + world.ball.r + 1;
    world.ball.vx = 0;
    world.ball.vy = -600;
    world.step(FIXED_DT);
    eq('brick.score', world.score, 10);
    ok('brick.vyFlipped', world.ball.vy > 0);
  }

  // 5. 扫掠：故意超过速度封顶，仍必须命中
  {
    const world = new GameWorld();
    world.restart();
    const brick = isolateBrick(world);
    world.ball.stuck = false;
    world.ball.x = brick.x;
    world.ball.y = brick.bottom + world.ball.r + 2;
    world.ball.vx = 0;
    world.ball.vy = -900;
    world.step(FIXED_DT);
    eq('sweep.score', world.score, 10);
  }

  // 6. 挡板反弹
  {
    const world = new GameWorld();
    world.restart();
    world.ball.stuck = false;
    world.ball.x = world.paddle.x;
    world.ball.y = PADDLE_Y - world.ball.r - 8;
    world.ball.vx = 0;
    world.ball.vy = 600;
    world.step(FIXED_DT);
    ok('paddle.vyNegative', world.ball.vy < 0);
  }

  // 7. 掉命
  {
    const world = new GameWorld();
    world.restart();
    world.ball.stuck = false;
    world.ball.x = 180;
    world.ball.y = DESIGN_H + world.ball.r + 2;
    world.ball.vx = 0;
    world.ball.vy = 300;
    world.step(FIXED_DT);
    eq('life.count', world.lives, 2);
    ok('life.ballStuck', world.ball.stuck);
  }

  // 8. 清关
  {
    const world = new GameWorld();
    world.restart();
    for (let i = 0; i < world.bricks.items.length; i++) {
      world.bricks.items[i].active = false;
    }
    world.step(FIXED_DT);
    eq('clear.state', world.state, GameState.LevelClear);
    ok('clear.scoreUp', world.score > 0);
  }

  console.log(`\nGameWorld (Cocos/TS): ${passed} passed, ${failures.length} failed`);
  if (failures.length > 0) {
    for (let i = 0; i < failures.length; i++) {
      console.log(`  FAIL ${failures[i]}`);
    }
    throw new Error('selftest failed');
  }
}

run();
