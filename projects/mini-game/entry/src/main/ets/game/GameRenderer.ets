// entry/src/main/ets/game/GameRenderer.ets
import { BRICK_H, BRICK_W, DESIGN_H, DESIGN_W, GameState, PADDLE_H, PADDLE_W } from './GameConfig';
import { Brick, Particle } from './GameTypes';
import { GameWorld } from './GameWorld';

// 所有静态外观在启动时画进离屏画布，运行时每帧只贴图
class Sprites {
  background: ImageBitmap | null = null;
  paddle: ImageBitmap | null = null;
  ball: ImageBitmap | null = null;
  brick1: ImageBitmap | null = null;
  brick2: ImageBitmap | null = null;

  build(): void {
    this.background = this.buildBackground();
    this.paddle = this.buildPaddle();
    this.ball = this.buildBall();
    this.brick1 = this.buildBrick('#38BDF8', '#0EA5E9');
    this.brick2 = this.buildBrick('#FBBF24', '#F59E0B');
  }

  release(): void {
    const bitmaps: (ImageBitmap | null)[] = [
      this.background, this.paddle, this.ball, this.brick1, this.brick2
    ];
    for (let i = 0; i < bitmaps.length; i++) {
      const bmp: ImageBitmap | null = bitmaps[i];
      if (bmp !== null) {
        bmp.close();
        bitmaps[i] = null;
      }
    }
    this.background = null;
    this.paddle = null;
    this.ball = null;
    this.brick1 = null;
    this.brick2 = null;
  }

  private buildBackground(): ImageBitmap {
    const settings: RenderingContextSettings = new RenderingContextSettings(true);
    const canvas: OffscreenCanvas = new OffscreenCanvas(DESIGN_W, DESIGN_H);
    const c: OffscreenCanvasRenderingContext2D = canvas.getContext('2d', settings);
    const gradient: CanvasGradient = c.createLinearGradient(0, 0, 0, DESIGN_H);
    gradient.addColorStop(0, '#0B1220');
    gradient.addColorStop(0.55, '#0E1628');
    gradient.addColorStop(1, '#111C33');
    c.fillStyle = gradient;
    c.fillRect(0, 0, DESIGN_W, DESIGN_H);

    // 静态网格：每帧只画 1 次 drawImage，而不是几十条 stroke
    c.strokeStyle = 'rgba(80, 120, 190, 0.10)';
    c.lineWidth = 1;
    for (let x = 0; x <= DESIGN_W; x += 30) {
      c.beginPath();
      c.moveTo(x, 0);
      c.lineTo(x, DESIGN_H);
      c.stroke();
    }
    for (let y = 0; y <= DESIGN_H; y += 30) {
      c.beginPath();
      c.moveTo(0, y);
      c.lineTo(DESIGN_W, y);
      c.stroke();
    }

    // 球场的三面挡墙
    c.strokeStyle = 'rgba(120, 170, 255, 0.35)';
    c.lineWidth = 2;
    c.beginPath();
    c.moveTo(1, DESIGN_H);
    c.lineTo(1, 1);
    c.lineTo(DESIGN_W - 1, 1);
    c.lineTo(DESIGN_W - 1, DESIGN_H);
    c.stroke();
    return canvas.transferToImageBitmap();
  }

  private buildPaddle(): ImageBitmap {
    const settings: RenderingContextSettings = new RenderingContextSettings(true);
    // 精灵尺寸 = 逻辑尺寸，贴图时不用再换算，碰撞框和看到的框才会一致
    const canvas: OffscreenCanvas = new OffscreenCanvas(PADDLE_W, PADDLE_H);
    const c: OffscreenCanvasRenderingContext2D = canvas.getContext('2d', settings);
    const gradient: CanvasGradient = c.createLinearGradient(0, 0, 0, PADDLE_H);
    gradient.addColorStop(0, '#E2F2FF');
    gradient.addColorStop(1, '#6AA9FF');
    c.fillStyle = gradient;
    c.fillRect(0, 0, PADDLE_W, PADDLE_H);
    c.fillStyle = 'rgba(255, 255, 255, 0.55)';
    c.fillRect(6, 2, PADDLE_W - 12, 2);
    return canvas.transferToImageBitmap();
  }

  private buildBall(): ImageBitmap {
    const settings: RenderingContextSettings = new RenderingContextSettings(true);
    const canvas: OffscreenCanvas = new OffscreenCanvas(32, 32);
    const c: OffscreenCanvasRenderingContext2D = canvas.getContext('2d', settings);
    const gradient: CanvasGradient = c.createRadialGradient(12, 11, 2, 16, 16, 14);
    gradient.addColorStop(0, '#FFFFFF');
    gradient.addColorStop(1, '#7CC4FF');
    c.fillStyle = gradient;
    c.beginPath();
    c.arc(16, 16, 16, 0, Math.PI * 2);
    c.fill();
    return canvas.transferToImageBitmap();
  }

  private buildBrick(top: string, bottom: string): ImageBitmap {
    const settings: RenderingContextSettings = new RenderingContextSettings(true);
    const canvas: OffscreenCanvas = new OffscreenCanvas(BRICK_W * 2, BRICK_H * 2);
    const c: OffscreenCanvasRenderingContext2D = canvas.getContext('2d', settings);
    const gradient: CanvasGradient = c.createLinearGradient(0, 0, 0, BRICK_H * 2);
    gradient.addColorStop(0, top);
    gradient.addColorStop(1, bottom);
    c.fillStyle = gradient;
    c.fillRect(2, 2, BRICK_W * 2 - 4, BRICK_H * 2 - 4);
    c.fillStyle = 'rgba(255, 255, 255, 0.35)';
    c.fillRect(6, 6, BRICK_W * 2 - 12, 4);
    return canvas.transferToImageBitmap();
  }
}

export class GameRenderer {
  private sprites: Sprites = new Sprites();
  private frames: number = 0;
  private fpsTimer: number = 0;
  private fpsText: string = 'FPS --';

  private lastScore: number = -1;
  private lastLives: number = -1;
  private lastLevel: number = -1;
  private scoreText: string = '分数 0';
  private livesText: string = '生命 3';
  private levelText: string = '第 1 关';

  init(): void {
    this.sprites.build();
  }

  release(): void {
    this.sprites.release();
  }

  draw(ctx: CanvasRenderingContext2D, world: GameWorld, dt: number): void {
    const vw: number = ctx.width;
    const vh: number = ctx.height;
    const vp = world.viewport;
    if (vp.viewW !== vw || vp.viewH !== vh) {
      vp.update(vw, vh);
    }

    ctx.clearRect(0, 0, vw, vh);
    ctx.save();
    ctx.translate(vp.offsetX, vp.offsetY);
    ctx.scale(vp.scale, vp.scale);

    if (this.sprites.background !== null) {
      ctx.drawImage(this.sprites.background, 0, 0, DESIGN_W, DESIGN_H);
    }

    for (let i = 0; i < world.bricks.items.length; i++) {
      const brick: Brick = world.bricks.items[i];
      if (!brick.active) {
        continue;
      }
      const sprite: ImageBitmap | null = brick.hp > 1 ? this.sprites.brick2 : this.sprites.brick1;
      if (sprite !== null) {
        ctx.drawImage(sprite, brick.left, brick.top, brick.w, brick.h);
      }
    }

    // 粒子：一次设置样式，逐颗只改 globalAlpha
    ctx.fillStyle = '#FFD166';
    for (let i = 0; i < world.particles.items.length; i++) {
      const p: Particle = world.particles.items[i];
      if (!p.active) {
        continue;
      }
      ctx.globalAlpha = Math.max(0, p.life / p.maxLife);
      ctx.fillRect(p.x - p.size / 2, p.y - p.size / 2, p.size, p.size);
    }
    ctx.globalAlpha = 1;

    const paddle = world.paddle;
    if (this.sprites.paddle !== null) {
      ctx.drawImage(this.sprites.paddle, paddle.x - paddle.w / 2, paddle.y - paddle.h / 2,
        paddle.w, paddle.h);
    }
    const ball = world.ball;
    if (this.sprites.ball !== null) {
      ctx.drawImage(this.sprites.ball, ball.x - ball.r, ball.y - ball.r, ball.r * 2, ball.r * 2);
    }

    this.drawHud(ctx, world);
    ctx.restore();

    this.updateFps(dt);
  }

  private drawHud(ctx: CanvasRenderingContext2D, world: GameWorld): void {
    if (world.score !== this.lastScore) {
      this.lastScore = world.score;
      this.scoreText = `分数 ${world.score}`;
    }
    if (world.lives !== this.lastLives) {
      this.lastLives = world.lives;
      this.livesText = `生命 ${world.lives}`;
    }
    if (world.levelIndex !== this.lastLevel) {
      this.lastLevel = world.levelIndex;
      this.levelText = `第 ${world.levelIndex + 1}/${world.levelCount} 关`;
    }

    ctx.font = '16vp sans-serif';
    ctx.fillStyle = '#E7F0FF';
    ctx.fillText(this.scoreText, 14, 30);

    ctx.font = '13vp sans-serif';
    ctx.fillStyle = '#8FA6C8';
    ctx.fillText(this.levelText, 14, 52);

    ctx.textAlign = 'right';
    ctx.font = '14vp sans-serif';
    ctx.fillStyle = '#A8C6F0';
    ctx.fillText(this.livesText, DESIGN_W - 14, 30);
    ctx.textAlign = 'left';

    if (world.state === GameState.Playing && world.ball.stuck) {
      ctx.textAlign = 'center';
      ctx.font = '14vp sans-serif';
      ctx.fillStyle = 'rgba(180, 210, 255, 0.75)';
      ctx.fillText('点击屏幕 / 按 A 发球', DESIGN_W / 2, DESIGN_H - 110);
      ctx.textAlign = 'left';
    }

    ctx.font = '11vp sans-serif';
    ctx.fillStyle = 'rgba(120, 150, 190, 0.55)';
    ctx.fillText(this.fpsText, 14, DESIGN_H - 16);
  }

  private updateFps(dt: number): void {
    this.frames++;
    this.fpsTimer += dt;
    if (this.fpsTimer >= 0.5) {
      const fps: number = Math.round(this.frames / this.fpsTimer);
      this.fpsText = `FPS ${fps}`;
      this.frames = 0;
      this.fpsTimer = 0;
    }
  }
}
