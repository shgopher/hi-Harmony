// assets/scripts/GameRoot.ts
// Cocos Creator 侧的唯一驱动组件：固定步长、节点池、输入、HUD、暂停、存档触发
import {
  _decorator, Color, Component, EventKeyboard, EventTouch, Game, game, Graphics, input,
  Input, KeyCode, Label, Node, UIOpacity, UITransform, Vec3, view
} from 'cc';
import {
  DESIGN_H, DESIGN_W, FIXED_DT, GameState, MAX_FRAME_DT, MAX_STEPS_PER_FRAME,
  PADDLE_H, PADDLE_W, SfxFlag
} from './core/GameConfig';
import { GameWorld } from './core/GameWorld';
import { Brick } from './core/GameTypes';
import { BestScore } from './BestScore';
import { SfxPlayer } from './SfxPlayer';

const { ccclass, property } = _decorator;

const COLOR_BG = new Color(8, 16, 32, 255);
const COLOR_GRID = new Color(80, 120, 190, 26);
const COLOR_BORDER = new Color(120, 170, 255, 90);
const COLOR_BALL = new Color(220, 240, 255, 255);
const COLOR_PADDLE = new Color(150, 200, 255, 255);
const COLOR_BRICK_1 = new Color(56, 189, 248, 255);
const COLOR_BRICK_2 = new Color(251, 191, 36, 255);
const COLOR_PARTICLE = new Color(255, 209, 102, 255);

@ccclass('GameRoot')
export class GameRoot extends Component {
  @property(SfxPlayer)
  sfx: SfxPlayer = null!;

  private world = new GameWorld();
  private worldRoot: Node | null = null;
  private worldUI: UITransform | null = null;

  private brickNodes: Node[] = [];
  private brickGfx: Graphics[] = [];
  private brickHp: number[] = [];
  private particleNodes: Node[] = [];
  private particleOpacity: UIOpacity[] = [];
  private ballNode: Node | null = null;
  private paddleNode: Node | null = null;

  private scoreLabel: Label | null = null;
  private levelLabel: Label | null = null;
  private livesLabel: Label | null = null;
  private hintLabel: Label | null = null;
  private fpsLabel: Label | null = null;
  private overlayNode: Node | null = null;
  private overlayLabel: Label | null = null;
  private pauseNode: Node | null = null;

  private accumulator = 0;
  private frames = 0;
  private fpsTimer = 0;
  private bestSaved = false;
  private lastState: GameState = GameState.Ready;

  onLoad(): void {
    this.buildScene();
    this.world.applyBest(BestScore.load());
  }

  start(): void {
    input.on(Input.EventType.TOUCH_START, this.onTouchStart, this);
    input.on(Input.EventType.TOUCH_MOVE, this.onTouchMove, this);
    input.on(Input.EventType.TOUCH_END, this.onTouchEnd, this);
    input.on(Input.EventType.TOUCH_CANCEL, this.onTouchEnd, this);
    input.on(Input.EventType.KEY_DOWN, this.onKeyDown, this);
    input.on(Input.EventType.KEY_UP, this.onKeyUp, this);
    game.on(Game.EVENT_HIDE, this.onAppHide, this);
    this.fit();
    this.syncHud(true);
  }

  onDestroy(): void {
    input.off(Input.EventType.TOUCH_START, this.onTouchStart, this);
    input.off(Input.EventType.TOUCH_MOVE, this.onTouchMove, this);
    input.off(Input.EventType.TOUCH_END, this.onTouchEnd, this);
    input.off(Input.EventType.TOUCH_CANCEL, this.onTouchEnd, this);
    input.off(Input.EventType.KEY_DOWN, this.onKeyDown, this);
    input.off(Input.EventType.KEY_UP, this.onKeyUp, this);
    game.off(Game.EVENT_HIDE, this.onAppHide, this);
  }

  update(dt: number): void {
    this.fit();
    const frameDt = Math.min(dt, MAX_FRAME_DT);

    if (this.world.state === GameState.Playing) {
      this.accumulator += frameDt;
      let steps = 0;
      while (this.accumulator >= FIXED_DT && steps < MAX_STEPS_PER_FRAME) {
        this.world.step(FIXED_DT);
        this.accumulator -= FIXED_DT;
        steps++;
      }
      if (steps === MAX_STEPS_PER_FRAME) {
        this.accumulator = 0;
      }
    } else {
      this.accumulator = 0;
    }

    this.syncEntities();
    this.playSfx();
    this.syncHud(false);
    this.updateFps(frameDt);
  }

  // ---------- 场景搭建：所有外观只画一次，运行时只移动节点 ----------

  private buildScene(): void {
    const root = new Node('WorldRoot');
    this.node.addChild(root);
    this.worldRoot = root;
    this.worldUI = root.addComponent(UITransform);
    this.worldUI.setContentSize(DESIGN_W, DESIGN_H);

    this.drawBackground(root);

    for (let i = 0; i < this.world.bricks.items.length; i++) {
      const node = this.makeNode(`brick_${i}`, root);
      const g = node.addComponent(Graphics);
      this.brickNodes.push(node);
      this.brickGfx.push(g);
      this.brickHp.push(-1);
      node.active = false;
    }

    for (let i = 0; i < this.world.particles.items.length; i++) {
      const node = this.makeNode(`particle_${i}`, root);
      const g = node.addComponent(Graphics);
      g.fillColor = COLOR_PARTICLE;
      g.circle(0, 0, 2);
      g.fill();
      const opacity = node.addComponent(UIOpacity);
      this.particleOpacity.push(opacity);
      this.particleNodes.push(node);
      node.active = false;
    }

    this.paddleNode = this.makeNode('paddle', root);
    const paddleG = this.paddleNode.addComponent(Graphics);
    paddleG.fillColor = COLOR_PADDLE;
    paddleG.rect(-PADDLE_W / 2, -PADDLE_H / 2, PADDLE_W, PADDLE_H);
    paddleG.fill();

    this.ballNode = this.makeNode('ball', root);
    const ballG = this.ballNode.addComponent(Graphics);
    ballG.fillColor = COLOR_BALL;
    ballG.circle(0, 0, 6);
    ballG.fill();

    this.scoreLabel = this.makeLabel('score', root, 16, new Color(231, 240, 255, 255), -110, 300);
    this.levelLabel = this.makeLabel('level', root, 13, new Color(143, 166, 200, 255), -130, 276);
    this.livesLabel = this.makeLabel('lives', root, 14, new Color(168, 198, 240, 255), 120, 300);
    this.hintLabel = this.makeLabel('hint', root, 14, new Color(180, 210, 255, 190), 0, -210);
    this.fpsLabel = this.makeLabel('fps', root, 11, new Color(120, 150, 190, 140), -130, -306);

    this.buildOverlay(root);
  }

  private drawBackground(parent: Node): void {
    const node = this.makeNode('background', parent);
    const g = node.addComponent(Graphics);
    g.fillColor = COLOR_BG;
    g.rect(-DESIGN_W / 2, -DESIGN_H / 2, DESIGN_W, DESIGN_H);
    g.fill();

    g.strokeColor = COLOR_GRID;
    g.lineWidth = 1;
    for (let x = -DESIGN_W / 2; x <= DESIGN_W / 2; x += 30) {
      g.moveTo(x, -DESIGN_H / 2);
      g.lineTo(x, DESIGN_H / 2);
    }
    for (let y = -DESIGN_H / 2; y <= DESIGN_H / 2; y += 30) {
      g.moveTo(-DESIGN_W / 2, y);
      g.lineTo(DESIGN_W / 2, y);
    }
    g.stroke();

    g.strokeColor = COLOR_BORDER;
    g.lineWidth = 2;
    g.moveTo(-DESIGN_W / 2 + 1, -DESIGN_H / 2);
    g.lineTo(-DESIGN_W / 2 + 1, DESIGN_H / 2 - 1);
    g.lineTo(DESIGN_W / 2 - 1, DESIGN_H / 2 - 1);
    g.lineTo(DESIGN_W / 2 - 1, -DESIGN_H / 2);
    g.stroke();
  }

  private buildOverlay(parent: Node): void {
    const overlay = this.makeNode('overlay', parent);
    const g = overlay.addComponent(Graphics);
    g.fillColor = new Color(8, 16, 32, 204);
    g.rect(-DESIGN_W / 2, -DESIGN_H / 2, DESIGN_W, DESIGN_H);
    g.fill();
    this.overlayLabel = this.makeLabel('overlayText', overlay, 20, new Color(232, 240, 255, 255), 0, 0);
    this.overlayNode = overlay;

    const pauseNode = this.makeNode('pauseButton', parent);
    pauseNode.setPosition(140, 300, 0);
    const pauseUI = pauseNode.addComponent(UITransform);
    pauseUI.setContentSize(60, 32);
    const pauseG = pauseNode.addComponent(Graphics);
    pauseG.fillColor = new Color(80, 110, 160, 120);
    pauseG.rect(-24, -12, 48, 24);
    pauseG.fill();
    this.makeLabel('pauseText', pauseNode, 12, new Color(187, 214, 245, 255), 0, 0).string = '暂停';
    this.pauseNode = pauseNode;
  }

  private makeNode(name: string, parent: Node): Node {
    const node = new Node(name);
    parent.addChild(node);
    return node;
  }

  private makeLabel(name: string, parent: Node, size: number, color: Color, x: number, y: number): Label {
    const node = this.makeNode(name, parent);
    const label = node.addComponent(Label);
    label.fontSize = size;
    label.lineHeight = Math.round(size * 1.45);
    label.color = color;
    node.setPosition(x, y, 0);
    return label;
  }

  // ---------- 每帧同步：只改节点状态，不重建 Graphics ----------

  private syncEntities(): void {
    const bricks = this.world.bricks.items;
    for (let i = 0; i < bricks.length; i++) {
      const brick: Brick = bricks[i];
      const node = this.brickNodes[i];
      if (node.active !== brick.active) {
        node.active = brick.active;
      }
      if (!brick.active) {
        continue;
      }
      node.setPosition(this.lx(brick.x), this.ly(brick.y), 0);
      if (this.brickHp[i] !== brick.hp) {
        this.brickHp[i] = brick.hp;
        this.paintBrick(this.brickGfx[i], brick.hp);
      }
    }

    const particles = this.world.particles.items;
    for (let i = 0; i < particles.length; i++) {
      const p = particles[i];
      const node = this.particleNodes[i];
      if (node.active !== p.active) {
        node.active = p.active;
      }
      if (!p.active) {
        continue;
      }
      node.setPosition(this.lx(p.x), this.ly(p.y), 0);
      const scale = p.size / 2;
      node.setScale(scale, scale, 1);
      this.particleOpacity[i].opacity = Math.max(0, Math.round(255 * p.life / p.maxLife));
    }

    if (this.paddleNode) {
      this.paddleNode.setPosition(this.lx(this.world.paddle.x), this.ly(this.world.paddle.y), 0);
    }
    if (this.ballNode) {
      this.ballNode.setPosition(this.lx(this.world.ball.x), this.ly(this.world.ball.y), 0);
    }
  }

  private paintBrick(g: Graphics, hp: number): void {
    g.clear();
    g.fillColor = hp > 1 ? COLOR_BRICK_2 : COLOR_BRICK_1;
    g.rect(-20, -9, 40, 18);
    g.fill();
    g.fillColor = new Color(255, 255, 255, 90);
    g.rect(-14, 4, 28, 2);
    g.fill();
  }

  private syncHud(force: boolean): void {
    // 只在值变化时写 Label，避免每帧触发文本重排
    if (this.scoreLabel) {
      const text = `分数 ${this.world.score}`;
      if (force || this.scoreLabel.string !== text) {
        this.scoreLabel.string = text;
      }
    }
    if (this.levelLabel) {
      const text = `第 ${this.world.levelIndex + 1}/${this.world.levelCount} 关`;
      if (force || this.levelLabel.string !== text) {
        this.levelLabel.string = text;
      }
    }
    if (this.livesLabel) {
      const text = `生命 ${this.world.lives}`;
      if (force || this.livesLabel.string !== text) {
        this.livesLabel.string = text;
      }
    }
    if (this.hintLabel) {
      const visible = this.world.state === GameState.Playing && this.world.ball.stuck;
      this.hintLabel.node.active = visible;
    }
    if (this.pauseNode) {
      this.pauseNode.active = this.world.state === GameState.Playing;
    }

    if (force || this.world.state !== this.lastState) {
      this.lastState = this.world.state;
      this.refreshOverlay();
      if (this.lastState === GameState.LevelClear || this.lastState === GameState.Over ||
        this.lastState === GameState.Win) {
        this.saveBestOnce();
      }
    }
  }

  private refreshOverlay(): void {
    if (!this.overlayNode || !this.overlayLabel) {
      return;
    }
    const state = this.world.state;
    const show = state === GameState.Ready || state === GameState.Paused ||
      state === GameState.LevelClear || state === GameState.Over || state === GameState.Win;
    this.overlayNode.active = show;
    if (!show) {
      return;
    }
    let text = '';
    if (state === GameState.Ready) {
      text = '方块守卫\n\n点击开始\n触屏拖动 / A·D 移动 / ESC 暂停';
    } else if (state === GameState.Paused) {
      text = '已暂停\n\n点击继续';
    } else if (state === GameState.LevelClear) {
      text = `第 ${this.world.levelIndex + 1} 关完成\n\n点击进入下一关`;
    } else if (state === GameState.Over) {
      text = `游戏结束\n\n分数 ${this.world.score}　最佳 ${this.world.best}\n\n点击重开`;
    } else {
      text = `全部通关\n\n分数 ${this.world.score}　最佳 ${this.world.best}\n\n点击再玩一次`;
    }
    this.overlayLabel.string = text;
  }

  private saveBestOnce(): void {
    if (this.bestSaved) {
      return;
    }
    this.bestSaved = true;
    BestScore.save(this.world.best);
  }

  private playSfx(): void {
    const mask = this.world.consumeSfx();
    if (!this.sfx || mask === SfxFlag.None) {
      return;
    }
    if (mask & SfxFlag.Paddle) {
      this.sfx.play(SfxFlag.Paddle);
    }
    if (mask & SfxFlag.Brick) {
      this.sfx.play(SfxFlag.Brick);
    }
    if (mask & SfxFlag.Lose) {
      this.sfx.play(SfxFlag.Lose);
    }
    if (mask & SfxFlag.LevelClear) {
      this.sfx.play(SfxFlag.LevelClear);
    }
    if (mask & SfxFlag.Win) {
      this.sfx.play(SfxFlag.Win);
    }
  }

  private updateFps(dt: number): void {
    this.frames++;
    this.fpsTimer += dt;
    if (this.fpsTimer >= 0.5) {
      const fps = Math.round(this.frames / this.fpsTimer);
      if (this.fpsLabel) {
        this.fpsLabel.string = `FPS ${fps}`;
      }
      this.frames = 0;
      this.fpsTimer = 0;
    }
  }

  // ---------- 输入 ----------

  private onTouchStart(event: EventTouch): void {
    const ui = event.getUILocation();
    const local = this.worldUI
      ? this.worldUI.convertToNodeSpaceAR(new Vec3(ui.x, ui.y, 0))
      : new Vec3(ui.x, ui.y, 0);
    const designX = local.x + DESIGN_W / 2;
    const designY = DESIGN_H / 2 - local.y;

    if (this.world.state === GameState.Playing && designX > DESIGN_W - 70 && designY < 44) {
      this.pause();
      return;
    }
    if (this.world.state !== GameState.Playing) {
      this.primaryAction();
      return;
    }
    if (this.world.ball.stuck) {
      this.world.launch();
    }
    this.world.paddle.targetX = Math.max(0, Math.min(DESIGN_W, designX));
    this.world.paddle.axis = 0;
  }

  private onTouchMove(event: EventTouch): void {
    if (this.world.state !== GameState.Playing || !this.worldUI) {
      return;
    }
    const ui = event.getUILocation();
    const local = this.worldUI.convertToNodeSpaceAR(new Vec3(ui.x, ui.y, 0));
    this.world.paddle.targetX = Math.max(0, Math.min(DESIGN_W, local.x + DESIGN_W / 2));
    this.world.paddle.axis = 0;
  }

  private onTouchEnd(): void {
    this.world.paddle.targetX = -1;
  }

  private onKeyDown(event: EventKeyboard): void {
    switch (event.keyCode) {
      case KeyCode.KEY_A:
      case KeyCode.ARROW_LEFT:
        this.world.paddle.axis = -1;
        this.world.paddle.targetX = -1;
        break;
      case KeyCode.KEY_D:
      case KeyCode.ARROW_RIGHT:
        this.world.paddle.axis = 1;
        this.world.paddle.targetX = -1;
        break;
      case KeyCode.SPACE:
      case KeyCode.ENTER:
        this.primaryAction();
        break;
      case KeyCode.ESCAPE:
        if (this.world.state === GameState.Playing) {
          this.pause();
        } else if (this.world.state === GameState.Paused) {
          this.resume();
        }
        break;
      default:
        break;
    }
  }

  private onKeyUp(event: EventKeyboard): void {
    if (event.keyCode === KeyCode.KEY_A || event.keyCode === KeyCode.ARROW_LEFT ||
      event.keyCode === KeyCode.KEY_D || event.keyCode === KeyCode.ARROW_RIGHT) {
      this.world.paddle.axis = 0;
    }
  }

  private onAppHide(): void {
    // 与 ArkTS 版一致：切后台先暂停，回来由玩家主动继续
    if (this.world.state === GameState.Playing) {
      this.world.pause();
      this.refreshOverlay();
    }
  }

  // ---------- 流程 ----------

  private primaryAction(): void {
    if (this.world.state === GameState.Ready || this.world.state === GameState.Over ||
      this.world.state === GameState.Win) {
      this.startGame();
    } else if (this.world.state === GameState.Paused) {
      this.resume();
    } else if (this.world.state === GameState.LevelClear) {
      this.nextLevel();
    } else {
      this.world.launch();
    }
  }

  private startGame(): void {
    this.world.restart();
    this.bestSaved = false;
    this.accumulator = 0;
    this.syncHud(true);
  }

  private nextLevel(): void {
    this.world.startLevel(this.world.levelIndex + 1);
    this.accumulator = 0;
    this.syncHud(true);
  }

  private pause(): void {
    this.world.pause();
    this.syncHud(true);
  }

  private resume(): void {
    this.world.togglePause();
    this.syncHud(true);
  }

  // ---------- 坐标 ----------

  private lx(designX: number): number {
    return designX - DESIGN_W / 2;
  }

  private ly(designY: number): number {
    return DESIGN_H / 2 - designY;
  }

  private fit(): void {
    const size = view.getVisibleSize();
    const scale = Math.min(size.width / DESIGN_W, size.height / DESIGN_H);
    if (this.worldRoot) {
      this.worldRoot.setScale(scale, scale, 1);
    }
  }
}
