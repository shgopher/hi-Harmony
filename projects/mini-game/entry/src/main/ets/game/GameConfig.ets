// entry/src/main/ets/game/GameConfig.ets
// 所有魔法数字只出现一次；逻辑坐标全部在 360×640 的设计空间里。

export const DESIGN_W: number = 360;
export const DESIGN_H: number = 640;

export const FIXED_DT: number = 1 / 60;        // 逻辑步长固定 60 步/秒
export const MAX_STEPS_PER_FRAME: number = 3;  // 单帧最多追 3 步
export const MAX_FRAME_DT: number = 0.1;       // 单帧最多算 100ms

export const PADDLE_W: number = 78;
export const PADDLE_H: number = 12;
export const PADDLE_Y: number = DESIGN_H - 56;
export const PADDLE_SPEED: number = 520;        // vp/s，键盘/手柄推满
export const PADDLE_FOLLOW_SPEED: number = 1400; // vp/s，触屏跟随上限

export const BALL_R: number = 6;
export const BALL_SPEED: number = 430;          // vp/s，发球初速
export const BALL_SPEED_MAX: number = 780;      // vp/s，封顶
export const BALL_SPEEDUP: number = 1.025;      // 每次接球加速

export const BRICK_COLS: number = 8;
export const BRICK_ROWS: number = 7;
export const BRICK_W: number = 40;
export const BRICK_H: number = 18;
export const BRICK_GAP: number = 4;
export const BRICK_TOP: number = 88;
export const BRICK_LEFT: number = 6;
export const BRICK_POOL_SIZE: number = BRICK_COLS * BRICK_ROWS;

export const PARTICLE_POOL_SIZE: number = 96;
export const PARTICLES_PER_HIT: number = 8;
export const PARTICLE_LIFE: number = 0.45;

export const START_LIVES: number = 3;
export const MAX_BOUNCES_PER_STEP: number = 4;

export enum GameState {
  Ready = 0,
  Playing = 1,
  Paused = 2,
  LevelClear = 3,
  Over = 4,
  Win = 5
}

// 逻辑层只写事件位，由页面决定怎么发声：逻辑不认识音频
export enum SfxFlag {
  None = 0,
  Paddle = 1,
  Brick = 2,
  Lose = 4,
  LevelClear = 8,
  Win = 16
}
