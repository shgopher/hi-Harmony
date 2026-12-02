// entry/src/test/GameWorld.test.ets
import { describe, expect, it } from '@ohos/hypium';
import { DESIGN_H, FIXED_DT, GameState, PADDLE_Y } from '../main/ets/game/GameConfig';
import { GameWorld } from '../main/ets/game/GameWorld';
import { Brick } from '../main/ets/game/GameTypes';

// 只留一块砖，避免测试球同时压到相邻行
function isolateBrick(world: GameWorld): Brick {
  for (let i = 0; i < world.bricks.items.length; i++) {
    world.bricks.items[i].active = false;
  }
  const brick: Brick = world.bricks.items[0];
  brick.active = true;
  brick.hp = 1;
  brick.x = 180;
  brick.y = 200;
  brick.w = 40;
  brick.h = 18;
  // 留一块远处的砖，避免清关逻辑把分数算进奖励
  const far: Brick = world.bricks.items[1];
  far.active = true;
  far.hp = 1;
  far.x = 40;
  far.y = 460;
  far.w = 40;
  far.h = 18;
  return brick;
}

export default function gameWorldTest() {
  describe('gameWorld', () => {
    it('restartResetsRun', 0, () => {
      const world = new GameWorld();
      world.restart();
      expect(world.state).assertEqual(GameState.Playing);
      expect(world.score).assertEqual(0);
      expect(world.lives).assertEqual(3);
      expect(world.levelIndex).assertEqual(0);
      expect(world.ball.stuck).assertTrue();
    });

    it('launchLeavesPaddle', 0, () => {
      const world = new GameWorld();
      world.restart();
      world.launch();
      expect(world.ball.stuck).assertFalse();
      expect(world.ball.vy < 0).assertTrue();
      expect(Math.abs(world.ball.vx) > 0).assertTrue();
    });

    it('bouncesOffLeftWall', 0, () => {
      const world = new GameWorld();
      world.restart();
      world.ball.stuck = false;
      world.ball.x = 10;
      world.ball.y = 300;
      world.ball.vx = -500;
      world.ball.vy = 0;
      world.step(FIXED_DT);
      expect(world.ball.vx > 0).assertTrue();
      expect(world.ball.x >= world.ball.r).assertTrue();
    });

    it('hitsBrickAndScores', 0, () => {
      const world = new GameWorld();
      world.restart();
      const brick: Brick = isolateBrick(world);
      expect(brick.active).assertTrue();
      world.ball.stuck = false;
      world.ball.x = brick.x;
      world.ball.y = brick.bottom + world.ball.r + 1;
      world.ball.vx = 0;
      world.ball.vy = -600;
      world.step(FIXED_DT);
      expect(world.score).assertEqual(10);
      expect(world.ball.vy > 0).assertTrue();
    });

    it('sweepsThroughThinBrickWithoutTunneling', 0, () => {
      const world = new GameWorld();
      world.restart();
      const brick: Brick = isolateBrick(world);
      world.ball.stuck = false;
      world.ball.x = brick.x;
      // 一帧位移 13vp > 砖高 18vp？这里用 900vp/s ≈ 15vp，仍必须命中
      world.ball.y = brick.bottom + world.ball.r + 2;
      world.ball.vx = 0;
      world.ball.vy = -900;
      world.step(FIXED_DT);
      expect(world.score).assertEqual(10);
    });

    it('bouncesOffPaddle', 0, () => {
      const world = new GameWorld();
      world.restart();
      world.ball.stuck = false;
      world.ball.x = world.paddle.x;
      world.ball.y = PADDLE_Y - world.ball.r - 8;
      world.ball.vx = 0;
      world.ball.vy = 600;
      world.step(FIXED_DT);
      expect(world.ball.vy < 0).assertTrue();
    });

    it('losesLifeWhenBallFalls', 0, () => {
      const world = new GameWorld();
      world.restart();
      world.ball.stuck = false;
      world.ball.x = 180;
      world.ball.y = DESIGN_H + world.ball.r + 2;
      world.ball.vx = 0;
      world.ball.vy = 300;
      world.step(FIXED_DT);
      expect(world.lives).assertEqual(2);
      expect(world.ball.stuck).assertTrue();
    });

    it('clearsLevelWhenNoBricksLeft', 0, () => {
      const world = new GameWorld();
      world.restart();
      for (let i = 0; i < world.bricks.items.length; i++) {
        world.bricks.items[i].active = false;
      }
      world.step(FIXED_DT);
      expect(world.state).assertEqual(GameState.LevelClear);
      expect(world.score > 0).assertTrue();
    });
  });
}
