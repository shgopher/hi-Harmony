// assets/scripts/core/GameConfig.ts
// 与 ArkTS 版一一对应的常量；改这里两边都要同步

export const DESIGN_W = 360;
export const DESIGN_H = 640;

export const FIXED_DT = 1 / 60;
export const MAX_STEPS_PER_FRAME = 3;
export const MAX_FRAME_DT = 0.1;

export const PADDLE_W = 78;
export const PADDLE_H = 12;
export const PADDLE_Y = DESIGN_H - 56;
export const PADDLE_SPEED = 520;
export const PADDLE_FOLLOW_SPEED = 1400;

export const BALL_R = 6;
export const BALL_SPEED = 430;
export const BALL_SPEED_MAX = 780;
export const BALL_SPEEDUP = 1.025;

export const BRICK_COLS = 8;
export const BRICK_ROWS = 7;
export const BRICK_W = 40;
export const BRICK_H = 18;
export const BRICK_GAP = 4;
export const BRICK_TOP = 88;
export const BRICK_LEFT = 6;
export const BRICK_POOL_SIZE = BRICK_COLS * BRICK_ROWS;

export const PARTICLE_POOL_SIZE = 96;
export const PARTICLES_PER_HIT = 8;
export const PARTICLE_LIFE = 0.45;

export const START_LIVES = 3;
export const MAX_BOUNCES_PER_STEP = 4;

export enum GameState {
  Ready = 0,
  Playing = 1,
  Paused = 2,
  LevelClear = 3,
  Over = 4,
  Win = 5
}

export enum SfxFlag {
  None = 0,
  Paddle = 1,
  Brick = 2,
  Lose = 4,
  LevelClear = 8,
  Win = 16
}
