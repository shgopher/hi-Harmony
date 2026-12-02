// entry/src/main/ets/game/GameTypes.ets
import {
  BALL_R, BALL_SPEED, BALL_SPEED_MAX, BALL_SPEEDUP, BRICK_COLS, BRICK_GAP, BRICK_H, BRICK_LEFT, BRICK_POOL_SIZE, BRICK_ROWS,
  BRICK_TOP, BRICK_W, DESIGN_H, DESIGN_W, PADDLE_FOLLOW_SPEED, PADDLE_H, PADDLE_SPEED, PADDLE_W, PADDLE_Y,
  PARTICLE_LIFE, PARTICLE_POOL_SIZE
} from './GameConfig';

// 确定性随机：同一 seed 得到同一局，单测和复现都靠它
export class Rng {
  private state: number = 1;

  constructor(seed: number) {
    this.state = seed >>> 0;
    if (this.state === 0) {
      this.state = 1;
    }
  }

  reset(seed: number): void {
    this.state = seed >>> 0;
    if (this.state === 0) {
      this.state = 1;
    }
  }

  next(): number {
    // 数值取自 Numerical Recipes 的 LCG 常量
    this.state = (Math.imul(this.state, 1664525) + 1013904223) >>> 0;
    return this.state / 4294967296;
  }

  range(min: number, max: number): number {
    return min + this.next() * (max - min);
  }
}

export class Ball {
  x: number = DESIGN_W / 2;
  y: number = PADDLE_Y - 40;
  vx: number = 0;
  vy: number = 0;
  r: number = BALL_R;
  speed: number = BALL_SPEED;
  stuck: boolean = true; // 未发球时贴在挡板上

  attachTo(paddleX: number): void {
    this.stuck = true;
    this.x = paddleX;
    this.y = PADDLE_Y - PADDLE_H / 2 - this.r;
    this.vx = 0;
    this.vy = 0;
    this.speed = BALL_SPEED;
  }

  launch(rng: Rng): void {
    if (!this.stuck) {
      return;
    }
    this.stuck = false;
    // 发球角度固定在 60° 附近，避免“贴着水平线飞”导致一局打不完
    const angle: number = rng.range(-Math.PI / 3, -Math.PI / 6);
    this.vx = Math.cos(angle) * this.speed;
    this.vy = Math.sin(angle) * this.speed;
  }

  speedUp(): void {
    this.speed = Math.min(BALL_SPEED_MAX, this.speed * BALL_SPEEDUP);
    const len: number = Math.sqrt(this.vx * this.vx + this.vy * this.vy);
    if (len > 0) {
      this.vx = this.vx / len * this.speed;
      this.vy = this.vy / len * this.speed;
    }
  }
}

export class Paddle {
  x: number = DESIGN_W / 2;
  y: number = PADDLE_Y;
  w: number = PADDLE_W;
  h: number = PADDLE_H;
  axis: number = 0;      // 键盘 / 手柄 / 摇杆，-1 ~ 1
  targetX: number = -1;  // 触屏目标点，-1 表示没有触屏输入

  reset(): void {
    this.x = DESIGN_W / 2;
    this.axis = 0;
    this.targetX = -1;
  }

  update(dt: number): void {
    if (this.targetX >= 0) {
      const dx: number = this.targetX - this.x;
      const maxStep: number = PADDLE_FOLLOW_SPEED * dt;
      this.x += Math.max(-maxStep, Math.min(maxStep, dx));
    } else {
      this.x += this.axis * PADDLE_SPEED * dt;
    }
    const half: number = this.w / 2;
    this.x = Math.max(half, Math.min(DESIGN_W - half, this.x));
  }
}

export class Brick {
  x: number = 0;
  y: number = 0;
  w: number = BRICK_W;
  h: number = BRICK_H;
  hp: number = 1;
  active: boolean = false;

  get left(): number {
    return this.x - this.w / 2;
  }

  get right(): number {
    return this.x + this.w / 2;
  }

  get top(): number {
    return this.y - this.h / 2;
  }

  get bottom(): number {
    return this.y + this.h / 2;
  }
}

// 池子容量 = 同屏上限；回收只置 active，不 delete、不 splice
export class BrickPool {
  readonly items: Brick[] = [];

  constructor(size: number) {
    for (let i = 0; i < size; i++) {
      this.items.push(new Brick());
    }
  }

  load(layout: number[]): void {
    for (let i = 0; i < this.items.length; i++) {
      this.items[i].active = false;
    }
    for (let index = 0; index < layout.length && index < BRICK_POOL_SIZE; index++) {
      const hp: number = layout[index];
      if (hp <= 0) {
        continue;
      }
      const row: number = Math.floor(index / BRICK_COLS);
      const col: number = index % BRICK_COLS;
      if (row >= BRICK_ROWS) {
        continue;
      }
      const brick: Brick = this.items[index];
      brick.w = BRICK_W;
      brick.h = BRICK_H;
      brick.x = BRICK_LEFT + BRICK_W / 2 + col * (BRICK_W + BRICK_GAP);
      brick.y = BRICK_TOP + BRICK_H / 2 + row * (BRICK_H + BRICK_GAP);
      brick.hp = hp;
      brick.active = true;
    }
  }

  activeCount(): number {
    let count: number = 0;
    for (let i = 0; i < this.items.length; i++) {
      if (this.items[i].active) {
        count++;
      }
    }
    return count;
  }

  clear(): void {
    for (let i = 0; i < this.items.length; i++) {
      this.items[i].active = false;
    }
  }
}

// 粒子：纯表现，池满就丢，绝不扩容
export class Particle {
  x: number = 0;
  y: number = 0;
  vx: number = 0;
  vy: number = 0;
  life: number = 0;
  maxLife: number = PARTICLE_LIFE;
  size: number = 2;
  active: boolean = false;
}

export class ParticlePool {
  readonly items: Particle[] = [];

  constructor(size: number) {
    for (let i = 0; i < size; i++) {
      this.items.push(new Particle());
    }
  }

  burst(x: number, y: number, count: number, rng: Rng): void {
    let spawned: number = 0;
    for (let i = 0; i < this.items.length && spawned < count; i++) {
      const p: Particle = this.items[i];
      if (p.active) {
        continue;
      }
      p.active = true;
      p.x = x;
      p.y = y;
      const angle: number = rng.range(0, Math.PI * 2);
      const speed: number = rng.range(40, 180);
      p.vx = Math.cos(angle) * speed;
      p.vy = Math.sin(angle) * speed;
      p.life = PARTICLE_LIFE;
      p.maxLife = PARTICLE_LIFE;
      p.size = rng.range(1, 3.5);
      spawned++;
    }
  }

  update(dt: number): void {
    for (let i = 0; i < this.items.length; i++) {
      const p: Particle = this.items[i];
      if (!p.active) {
        continue;
      }
      p.life -= dt;
      if (p.life <= 0) {
        p.active = false;
        continue;
      }
      p.vy += 420 * dt;
      p.x += p.vx * dt;
      p.y += p.vy * dt;
    }
  }

  clear(): void {
    for (let i = 0; i < this.items.length; i++) {
      this.items[i].active = false;
    }
  }
}

// 视口：设计空间 → 组件坐标，只算一次 scale
export class Viewport {
  viewW: number = 0;
  viewH: number = 0;
  scale: number = 1;
  offsetX: number = 0;
  offsetY: number = 0;

  update(viewW: number, viewH: number): void {
    this.viewW = viewW;
    this.viewH = viewH;
    this.scale = Math.min(viewW / DESIGN_W, viewH / DESIGN_H);
    this.offsetX = (viewW - DESIGN_W * this.scale) / 2;
    this.offsetY = (viewH - DESIGN_H * this.scale) / 2;
  }

  toDesignX(viewX: number): number {
    if (this.scale <= 0) {
      return viewX;
    }
    return (viewX - this.offsetX) / this.scale;
  }
}

// 扫掠结果：t 是 0~1 的位移比例，normalX/Y 是命中面的法线
export class SweepHit {
  t: number = 1;
  normalX: number = 0;
  normalY: number = 0;

  reset(): void {
    this.t = 1;
    this.normalX = 0;
    this.normalY = 0;
  }
}

// 点（球心）对扩张后的 AABB 做扫掠，避免高速球穿过薄砖/薄挡板
export function sweepPointToRect(px: number, py: number, dx: number, dy: number,
  minX: number, minY: number, maxX: number, maxY: number, out: SweepHit): boolean {
  let tEnter: number = 0;
  let tExit: number = 1;
  let normalX: number = 0;
  let normalY: number = 0;

  if (Math.abs(dx) < 1e-6) {
    if (px < minX || px > maxX) {
      return false;
    }
  } else {
    let t1: number = (minX - px) / dx;
    let t2: number = (maxX - px) / dx;
    if (t1 > t2) {
      const tmp: number = t1;
      t1 = t2;
      t2 = tmp;
    }
    if (t1 > tEnter) {
      tEnter = t1;
      normalX = dx > 0 ? -1 : 1;
      normalY = 0;
    }
    tExit = Math.min(tExit, t2);
    if (tEnter > tExit) {
      return false;
    }
  }

  if (Math.abs(dy) < 1e-6) {
    if (py < minY || py > maxY) {
      return false;
    }
  } else {
    let t1: number = (minY - py) / dy;
    let t2: number = (maxY - py) / dy;
    if (t1 > t2) {
      const tmp: number = t1;
      t1 = t2;
      t2 = tmp;
    }
    if (t1 > tEnter) {
      tEnter = t1;
      normalX = 0;
      normalY = dy > 0 ? -1 : 1;
    }
    tExit = Math.min(tExit, t2);
    if (tEnter > tExit) {
      return false;
    }
  }

  if (tEnter < 0 || tEnter > 1) {
    return false;
  }
  out.t = tEnter;
  out.normalX = normalX;
  out.normalY = normalY;
  return true;
}
