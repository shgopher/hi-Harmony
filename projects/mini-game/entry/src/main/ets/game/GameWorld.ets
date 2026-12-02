// entry/src/main/ets/game/GameWorld.ets
import {
  BRICK_POOL_SIZE, DESIGN_H, DESIGN_W, GameState, MAX_BOUNCES_PER_STEP,
  PADDLE_H, PADDLE_Y, PARTICLES_PER_HIT, PARTICLE_POOL_SIZE, SfxFlag, START_LIVES
} from './GameConfig';
import {
  Ball, Brick, BrickPool, ParticlePool, Paddle, Rng, SweepHit, Viewport, sweepPointToRect
} from './GameTypes';
import { LEVEL_DEFS, LevelData } from './Levels';

const SEED: number = 20260601;
const SCORE_PER_BRICK: number = 10;
const SCORE_PER_LEVEL: number = 50;

/**
 * 纯逻辑世界：不认识 Canvas，不认识 SoundPool，不认识 UI。
 * 页面只做三件事：喂 dt、喂输入、读状态。
 */
export class GameWorld {
  readonly ball: Ball = new Ball();
  readonly paddle: Paddle = new Paddle();
  readonly bricks: BrickPool = new BrickPool(BRICK_POOL_SIZE);
  readonly particles: ParticlePool = new ParticlePool(PARTICLE_POOL_SIZE);
  readonly viewport: Viewport = new Viewport();
  readonly rng: Rng = new Rng(SEED);

  state: GameState = GameState.Ready;
  score: number = 0;
  best: number = 0;
  lives: number = START_LIVES;
  levelIndex: number = 0;
  levelName: string = '';

  private readonly hit: SweepHit = new SweepHit();
  private level: LevelData = new LevelData(LEVEL_DEFS[0]);
  private sfxMask: number = SfxFlag.None;

  constructor() {
    this.loadLevel(0);
  }

  get levelCount(): number {
    return LEVEL_DEFS.length;
  }

  // 一局从头开始：分数、命数、关卡全部复位
  restart(): void {
    this.score = 0;
    this.lives = START_LIVES;
    this.levelIndex = 0;
    this.rng.reset(SEED);
    this.loadLevel(0);
    this.state = GameState.Playing;
  }

  startLevel(index: number): void {
    this.loadLevel(index);
    this.state = GameState.Playing;
  }

  // 逻辑步：唯一入口，dt 永远是 FIXED_DT
  step(dt: number): void {
    if (this.state === GameState.Playing) {
      this.paddle.update(dt);
      this.particles.update(dt);
      if (this.ball.stuck) {
        this.ball.x = this.paddle.x;
        this.ball.y = PADDLE_Y - PADDLE_H / 2 - this.ball.r;
      } else {
        this.moveBall(dt);
      }
      if (this.bricks.activeCount() === 0 && this.state === GameState.Playing) {
        this.finishLevel();
      }
      return;
    }
    // 结算画面里粒子继续落，逻辑不再推进
    if (this.state === GameState.LevelClear || this.state === GameState.Over ||
      this.state === GameState.Win) {
      this.particles.update(dt);
    }
  }

  launch(): void {
    if (this.state === GameState.Playing && this.ball.stuck) {
      this.ball.launch(this.rng);
      this.sfxMask |= SfxFlag.Paddle;
    }
  }

  togglePause(): void {
    if (this.state === GameState.Playing) {
      this.state = GameState.Paused;
    } else if (this.state === GameState.Paused) {
      this.state = GameState.Playing;
    }
  }

  pause(): void {
    if (this.state === GameState.Playing) {
      this.state = GameState.Paused;
    }
  }

  // 页面每帧读一次，读完清零：逻辑不直接调音频
  consumeSfx(): number {
    const mask: number = this.sfxMask;
    this.sfxMask = SfxFlag.None;
    return mask;
  }

  applyBest(best: number): void {
    this.best = best;
  }

  private loadLevel(index: number): void {
    this.levelIndex = index;
    this.level = new LevelData(LEVEL_DEFS[index]);
    this.levelName = this.level.name;
    this.bricks.load(this.level.layout);
    this.particles.clear();
    this.paddle.reset();
    this.ball.attachTo(this.paddle.x);
  }

  private finishLevel(): void {
    this.score += SCORE_PER_LEVEL + this.lives * 20;
    if (this.levelIndex + 1 >= LEVEL_DEFS.length) {
      this.state = GameState.Win;
      this.sfxMask |= SfxFlag.Win;
    } else {
      this.state = GameState.LevelClear;
      this.sfxMask |= SfxFlag.LevelClear;
    }
    if (this.score > this.best) {
      this.best = this.score;
    }
  }

  private loseLife(): void {
    this.lives--;
    this.sfxMask |= SfxFlag.Lose;
    if (this.lives <= 0) {
      this.state = GameState.Over;
      if (this.score > this.best) {
        this.best = this.score;
      }
      return;
    }
    this.ball.attachTo(this.paddle.x);
    this.paddle.axis = 0;
    this.paddle.targetX = -1;
  }

  /**
   * 扫掠移动：一次位移里可能撞墙、撞挡板、撞砖，取最早的那次。
   * 处理完反弹后用剩余时间继续走，直到时间用完或反弹次数到上限。
   */
  private moveBall(dt: number): void {
    let timeLeft: number = dt;

    for (let bounce = 0; bounce < MAX_BOUNCES_PER_STEP && timeLeft > 1e-6; bounce++) {
      const dx: number = this.ball.vx * timeLeft;
      const dy: number = this.ball.vy * timeLeft;
      let bestT: number = 1;
      let normalX: number = 0;
      let normalY: number = 0;
      let hitBrick: Brick | null = null;
      let hitPaddle: boolean = false;

      // 三面墙：等价于对两个 y 平面、两个 x 平面做扫掠
      if (dx < 0) {
        const t: number = (this.ball.r - this.ball.x) / dx;
        if (t >= 0 && t < bestT) {
          bestT = t;
          normalX = 1;
          normalY = 0;
        }
      } else if (dx > 0) {
        const t: number = (DESIGN_W - this.ball.r - this.ball.x) / dx;
        if (t >= 0 && t < bestT) {
          bestT = t;
          normalX = -1;
          normalY = 0;
        }
      }
      if (dy < 0) {
        const t: number = (this.ball.r - this.ball.y) / dy;
        if (t >= 0 && t < bestT) {
          bestT = t;
          normalX = 0;
          normalY = 1;
        }
      }

      // 挡板：只在下落时检测
      if (this.ball.vy > 0) {
        const hit: boolean = sweepPointToRect(this.ball.x, this.ball.y, dx, dy,
          this.paddle.x - this.paddle.w / 2 - this.ball.r,
          PADDLE_Y - this.paddle.h / 2 - this.ball.r,
          this.paddle.x + this.paddle.w / 2 + this.ball.r,
          PADDLE_Y + this.paddle.h / 2 + this.ball.r, this.hit);
        if (hit && this.hit.t < bestT) {
          bestT = this.hit.t;
          normalX = this.hit.normalX;
          normalY = this.hit.normalY;
          hitPaddle = true;
        }
      }

      // 砖块：遍历活跃砖，取最早命中
      for (let i = 0; i < this.bricks.items.length; i++) {
        const brick: Brick = this.bricks.items[i];
        if (!brick.active) {
          continue;
        }
        const hit: boolean = sweepPointToRect(this.ball.x, this.ball.y, dx, dy,
          brick.left - this.ball.r, brick.top - this.ball.r,
          brick.right + this.ball.r, brick.bottom + this.ball.r, this.hit);
        if (hit && this.hit.t < bestT) {
          bestT = this.hit.t;
          normalX = this.hit.normalX;
          normalY = this.hit.normalY;
          hitBrick = brick;
        }
      }

      // 移动到命中点
      this.ball.x += dx * bestT;
      this.ball.y += dy * bestT;

      if (bestT >= 1) {
        break;
      }

      // 反弹：法线来自哪根轴就翻哪根速度
      if (normalX !== 0) {
        this.ball.vx = -this.ball.vx;
      }
      if (normalY !== 0) {
        this.ball.vy = -this.ball.vy;
      }

      if (hitBrick !== null) {
        this.hitBrick(hitBrick);
      } else if (hitPaddle && normalY !== 0) {
        // 只有打到挡板顶面才做“按偏移改角度”；侧面命中只翻 vx
        this.bounceOnPaddle();
      }

      // 推出表面 0.5vp，避免下一轮 t=0 反复命中同一面
      if (normalX !== 0) {
        this.ball.x += normalX * 0.5;
      }
      if (normalY !== 0) {
        this.ball.y += normalY * 0.5;
      }
      // 起点已经在扩张矩形内部时法线为 0：这一帧只算一次命中，直接收手
      if (normalX === 0 && normalY === 0) {
        break;
      }
      timeLeft *= (1 - bestT);
    }

    // 出界：球心越过底边
    if (this.ball.y - this.ball.r > DESIGN_H) {
      this.loseLife();
    }
  }

  private bounceOnPaddle(): void {
    // 命中点相对挡板中心的偏移决定水平速度：越靠边，角度越斜
    const offset: number = Math.max(-1, Math.min(1,
      (this.ball.x - this.paddle.x) / (this.paddle.w / 2)));
    this.ball.speedUp();
    this.ball.vx = offset * this.ball.speed * 0.85;
    const vySquared: number = this.ball.speed * this.ball.speed - this.ball.vx * this.ball.vx;
    this.ball.vy = -Math.sqrt(Math.max(1, vySquared));
    this.ball.y = PADDLE_Y - PADDLE_H / 2 - this.ball.r - 0.5;
    this.sfxMask |= SfxFlag.Paddle;
  }

  private hitBrick(brick: Brick): void {
    brick.hp--;
    this.score += SCORE_PER_BRICK;
    this.particles.burst(brick.x, brick.y, PARTICLES_PER_HIT, this.rng);
    this.sfxMask |= SfxFlag.Brick;
    if (brick.hp <= 0) {
      brick.active = false;
    }
    if (this.score > this.best) {
      this.best = this.score;
    }
  }
}
