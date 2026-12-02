// assets/scripts/core/GameTypes.ts
// 纯 TypeScript：不 import 'cc'，因此能被 Node 直接单测
import {
  BALL_R, BALL_SPEED, BALL_SPEED_MAX, BALL_SPEEDUP, BRICK_COLS, BRICK_GAP, BRICK_H,
  BRICK_LEFT, BRICK_POOL_SIZE, BRICK_ROWS, BRICK_TOP, BRICK_W, DESIGN_H, DESIGN_W,
  PADDLE_FOLLOW_SPEED, PADDLE_H, PADDLE_SPEED, PADDLE_W, PADDLE_Y, PARTICLE_LIFE
} from './GameConfig';

export class Rng {
  private state = 1;

  constructor(seed: number) {
    this.reset(seed);
  }

  reset(seed: number): void {
    this.state = seed >>> 0;
    if (this.state === 0) {
      this.state = 1;
    }
  }

  next(): number {
    this.state = (Math.imul(this.state, 1664525) + 1013904223) >>> 0;
    return this.state / 4294967296;
  }

  range(min: number, max: number): number {
    return min + this.next() * (max - min);
  }
}

export class Ball {
  x = DESIGN_W / 2;
  y = PADDLE_Y - 40;
  vx = 0;
  vy = 0;
  r = BALL_R;
  speed = BALL_SPEED;
  stuck = true;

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
    const angle = rng.range(-Math.PI / 3, -Math.PI / 6);
    this.vx = Math.cos(angle) * this.speed;
    this.vy = Math.sin(angle) * this.speed;
  }

  speedUp(): void {
    this.speed = Math.min(BALL_SPEED_MAX, this.speed * BALL_SPEEDUP);
    const len = Math.sqrt(this.vx * this.vx + this.vy * this.vy);
    if (len > 0) {
      this.vx = this.vx / len * this.speed;
      this.vy = this.vy / len * this.speed;
    }
  }
}

export class Paddle {
  x = DESIGN_W / 2;
  y = PADDLE_Y;
  w = PADDLE_W;
  h = PADDLE_H;
  axis = 0;
  targetX = -1;

  reset(): void {
    this.x = DESIGN_W / 2;
    this.y = PADDLE_Y;
    this.axis = 0;
    this.targetX = -1;
  }

  update(dt: number): void {
    if (this.targetX >= 0) {
      const dx = this.targetX - this.x;
      const maxStep = PADDLE_FOLLOW_SPEED * dt;
      this.x += Math.max(-maxStep, Math.min(maxStep, dx));
    } else {
      this.x += this.axis * PADDLE_SPEED * dt;
    }
    const half = this.w / 2;
    this.x = Math.max(half, Math.min(DESIGN_W - half, this.x));
  }
}

export class Brick {
  x = 0;
  y = 0;
  w = BRICK_W;
  h = BRICK_H;
  hp = 1;
  active = false;

  get left(): number { return this.x - this.w / 2; }
  get right(): number { return this.x + this.w / 2; }
  get top(): number { return this.y - this.h / 2; }
  get bottom(): number { return this.y + this.h / 2; }
}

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
      const hp = layout[index];
      if (hp <= 0) {
        continue;
      }
      const row = Math.floor(index / BRICK_COLS);
      const col = index % BRICK_COLS;
      if (row >= BRICK_ROWS) {
        continue;
      }
      const brick = this.items[index];
      brick.w = BRICK_W;
      brick.h = BRICK_H;
      brick.x = BRICK_LEFT + BRICK_W / 2 + col * (BRICK_W + BRICK_GAP);
      brick.y = BRICK_TOP + BRICK_H / 2 + row * (BRICK_H + BRICK_GAP);
      brick.hp = hp;
      brick.active = true;
    }
  }

  activeCount(): number {
    let count = 0;
    for (let i = 0; i < this.items.length; i++) {
      if (this.items[i].active) {
        count++;
      }
    }
    return count;
  }
}

export class Particle {
  x = 0;
  y = 0;
  vx = 0;
  vy = 0;
  life = 0;
  maxLife = PARTICLE_LIFE;
  size = 2;
  active = false;
}

export class ParticlePool {
  readonly items: Particle[] = [];

  constructor(size: number) {
    for (let i = 0; i < size; i++) {
      this.items.push(new Particle());
    }
  }

  burst(x: number, y: number, count: number, rng: Rng): void {
    let spawned = 0;
    for (let i = 0; i < this.items.length && spawned < count; i++) {
      const p = this.items[i];
      if (p.active) {
        continue;
      }
      p.active = true;
      p.x = x;
      p.y = y;
      const angle = rng.range(0, Math.PI * 2);
      const speed = rng.range(40, 180);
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
      const p = this.items[i];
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

export class Viewport {
  viewW = 0;
  viewH = 0;
  scale = 1;
  offsetX = 0;
  offsetY = 0;

  update(viewW: number, viewH: number): void {
    this.viewW = viewW;
    this.viewH = viewH;
    this.scale = Math.min(viewW / DESIGN_W, viewH / DESIGN_H);
    this.offsetX = (viewW - DESIGN_W * this.scale) / 2;
    this.offsetY = (viewH - DESIGN_H * this.scale) / 2;
  }
}

export class SweepHit {
  t = 1;
  normalX = 0;
  normalY = 0;
}

export function sweepPointToRect(px: number, py: number, dx: number, dy: number,
  minX: number, minY: number, maxX: number, maxY: number, out: SweepHit): boolean {
  let tEnter = 0;
  let tExit = 1;
  let normalX = 0;
  let normalY = 0;

  if (Math.abs(dx) < 1e-6) {
    if (px < minX || px > maxX) {
      return false;
    }
  } else {
    let t1 = (minX - px) / dx;
    let t2 = (maxX - px) / dx;
    if (t1 > t2) {
      const tmp = t1;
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
    let t1 = (minY - py) / dy;
    let t2 = (maxY - py) / dy;
    if (t1 > t2) {
      const tmp = t1;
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
