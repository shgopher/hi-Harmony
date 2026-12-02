// entry/src/main/ets/pages/Index.ets
import { displaySync } from '@kit.ArkGraphics2D';
import { KeyCode } from '@kit.InputKit';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  FIXED_DT, GameState, MAX_FRAME_DT, MAX_STEPS_PER_FRAME, SfxFlag
} from '../game/GameConfig';
import { GameWorld } from '../game/GameWorld';
import { GameRenderer } from '../game/GameRenderer';
import { Sfx } from '../game/Sfx';
import { BestScoreStore } from '../game/BestScore';

const TAG: string = 'MiniGame';

@Entry
@ComponentV2
struct Index {
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private world: GameWorld = new GameWorld();
  private renderer: GameRenderer = new GameRenderer();
  private sfx: Sfx = new Sfx();
  private bestStore: BestScoreStore = new BestScoreStore();
  private sync: displaySync.DisplaySync | undefined = undefined;
  private lastNs: number = 0;
  private accumulator: number = 0;
  private canvasReady: boolean = false;
  private bestSaved: boolean = false;
  private visibleOptions: VisibleAreaEventOptions = { ratios: [0.0] };

  // UI 状态只在值真的变化时更新；每帧数据全部留在 Canvas 里
  @Local phase: GameState = GameState.Ready;
  @Local hudScore: number = 0;
  @Local hudBest: number = 0;
  @Local hudLives: number = 3;
  @Local hudLevel: number = 1;
  @Local levelName: string = '';

  aboutToAppear(): void {
    this.initServices();
  }

  aboutToDisappear(): void {
    this.stopLoop();
    this.renderer.release();
    void this.sfx.release();
  }

  onPageShow(): void {
    if (this.phase === GameState.Playing) {
      this.startLoop();
    }
  }

  onPageHide(): void {
    // 切页与切后台都会走这里：先停帧，再把游戏置为暂停，回来由玩家主动继续
    this.stopLoop();
    if (this.world.state === GameState.Playing) {
      this.world.pause();
      this.phase = this.world.state;
    }
  }

  private async initServices(): Promise<void> {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const best: number = await this.bestStore.init(context);
    this.world.applyBest(best);
    this.hudBest = best;
    await this.sfx.init(context);
    // 音频不可用不影响玩法：init 内部失败只会把 pool 置空
    this.sfx.setEnabled(true);
  }

  private startGame(): void {
    this.world.restart();
    this.bestSaved = false;
    this.phase = this.world.state;
    this.syncHud(true);
    this.startLoop();
  }

  private nextLevel(): void {
    this.world.startLevel(this.world.levelIndex + 1);
    this.phase = this.world.state;
    this.syncHud(true);
    this.startLoop();
  }

  private resume(): void {
    this.world.togglePause();
    this.phase = this.world.state;
    this.startLoop();
  }

  private pause(): void {
    if (this.world.state !== GameState.Playing) {
      return;
    }
    this.world.togglePause();
    this.phase = this.world.state;
    this.stopLoop();
  }

  private primaryAction(): void {
    if (this.phase === GameState.Ready || this.phase === GameState.Over || this.phase === GameState.Win) {
      this.startGame();
    } else if (this.phase === GameState.Paused) {
      this.resume();
    } else if (this.phase === GameState.LevelClear) {
      this.nextLevel();
    } else {
      this.world.launch();
    }
  }

  private startLoop(): void {
    if (!this.canvasReady || this.sync !== undefined) {
      return;
    }
    this.accumulator = 0;
    this.lastNs = 0;
    const sync: displaySync.DisplaySync = displaySync.create();
    const range: ExpectedFrameRateRange = { expected: 60, min: 30, max: 120 };
    sync.setExpectedFrameRateRange(range);
    sync.on('frame', (info: displaySync.IntervalInfo) => {
      this.onFrame(info);
    });
    sync.start();
    this.sync = sync;
  }

  private stopLoop(): void {
    if (this.sync !== undefined) {
      this.sync.stop();
      this.sync = undefined;
    }
    this.lastNs = 0;
    this.accumulator = 0;
  }

  private onFrame(info: displaySync.IntervalInfo): void {
    const nowNs: number = info.timestamp;
    if (this.lastNs === 0) {
      this.lastNs = nowNs; // 恢复后的第一帧只校准
      this.renderer.draw(this.ctx, this.world, 0);
      return;
    }
    let dt: number = (nowNs - this.lastNs) / 1e9;
    this.lastNs = nowNs;
    if (dt > MAX_FRAME_DT) {
      dt = MAX_FRAME_DT;
    }
    this.accumulator += dt;

    let steps: number = 0;
    while (this.accumulator >= FIXED_DT && steps < MAX_STEPS_PER_FRAME) {
      this.world.step(FIXED_DT);
      this.accumulator -= FIXED_DT;
      steps++;
    }
    if (steps === MAX_STEPS_PER_FRAME) {
      this.accumulator = 0;
    }

    this.renderer.draw(this.ctx, this.world, dt);
    this.playPendingSfx();
    this.syncHud(false);
  }

  private playPendingSfx(): void {
    const mask: number = this.world.consumeSfx();
    if (mask === SfxFlag.None) {
      return;
    }
    if ((mask & SfxFlag.Paddle) !== 0) {
      this.sfx.play(SfxFlag.Paddle);
    }
    if ((mask & SfxFlag.Brick) !== 0) {
      this.sfx.play(SfxFlag.Brick);
    }
    if ((mask & SfxFlag.Lose) !== 0) {
      this.sfx.play(SfxFlag.Lose);
    }
    if ((mask & SfxFlag.LevelClear) !== 0) {
      this.sfx.play(SfxFlag.LevelClear);
    }
    if ((mask & SfxFlag.Win) !== 0) {
      this.sfx.play(SfxFlag.Win);
    }
  }

  // 把逻辑状态“投影”成 UI 状态：值没变就不写，避免每帧触发一次重渲染
  private syncHud(force: boolean): void {
    if (force || this.world.score !== this.hudScore) {
      this.hudScore = this.world.score;
    }
    if (force || this.world.lives !== this.hudLives) {
      this.hudLives = this.world.lives;
    }
    if (force || this.world.levelIndex + 1 !== this.hudLevel) {
      this.hudLevel = this.world.levelIndex + 1;
    }
    if (force || this.world.levelName !== this.levelName) {
      this.levelName = this.world.levelName;
    }
    if (force || this.world.best !== this.hudBest) {
      this.hudBest = this.world.best;
    }

    if (this.world.state !== this.phase) {
      this.phase = this.world.state;
      if (this.phase === GameState.Paused) {
        this.stopLoop();
      } else if (this.phase === GameState.LevelClear || this.phase === GameState.Over ||
        this.phase === GameState.Win) {
        this.stopLoop();
        this.saveBestOnce();
      }
    }
  }

  private saveBestOnce(): void {
    if (this.bestSaved) {
      return;
    }
    this.bestSaved = true;
    this.bestStore.save(this.world.best).catch(() => {
      hilog.warn(0x0000, TAG, 'save best failed');
    });
  }

  private onCanvasReady(): void {
    this.world.viewport.update(this.ctx.width, this.ctx.height);
    this.renderer.init();
    this.canvasReady = true;
    this.renderer.draw(this.ctx, this.world, 0);
    this.startLoop();
  }

  // 覆盖层自己处理点击，Canvas 只在游玩时接管触摸，避免一次点击触发两次动作
  private onTouchEvent(event: TouchEvent): void {
    if (this.phase !== GameState.Playing) {
      return;
    }
    if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      this.world.paddle.targetX = -1; // 抬手必须清，否则挡板一直往最后触点跑
      return;
    }
    if (event.touches.length === 0) {
      return;
    }
    if (this.world.ball.stuck) {
      this.world.launch();
    }
    this.world.paddle.targetX = this.world.viewport.toDesignX(event.touches[0].x);
    this.world.paddle.axis = 0;
  }

  private onKey(event: KeyEvent): void {
    if (event.type === KeyType.Down) {
      if (event.keyCode === KeyCode.KEYCODE_BUTTON_START || event.keyCode === KeyCode.KEYCODE_ESCAPE) {
        if (this.phase === GameState.Playing) {
          this.pause();
        } else if (this.phase === GameState.Paused) {
          this.resume();
        }
        return;
      }
      if (event.keyCode === KeyCode.KEYCODE_BUTTON_A || event.keyCode === KeyCode.KEYCODE_SPACE ||
        event.keyCode === KeyCode.KEYCODE_ENTER) {
        this.primaryAction();
        return;
      }
      if (event.keyCode === KeyCode.KEYCODE_DPAD_LEFT || event.keyCode === KeyCode.KEYCODE_A) {
        this.world.paddle.axis = -1;
        this.world.paddle.targetX = -1;
      } else if (event.keyCode === KeyCode.KEYCODE_DPAD_RIGHT || event.keyCode === KeyCode.KEYCODE_D) {
        this.world.paddle.axis = 1;
        this.world.paddle.targetX = -1;
      } else if (event.keyCode === KeyCode.KEYCODE_DPAD_UP) {
        this.primaryAction();
      }
    } else if (event.type === KeyType.Up) {
      if (event.keyCode === KeyCode.KEYCODE_DPAD_LEFT || event.keyCode === KeyCode.KEYCODE_DPAD_RIGHT ||
        event.keyCode === KeyCode.KEYCODE_A || event.keyCode === KeyCode.KEYCODE_D) {
        this.world.paddle.axis = 0;
      }
    }
  }

  private onAxis(event: FocusAxisEvent): void {
    if (this.phase !== GameState.Playing) {
      return;
    }
    // 不同手柄量纲不一致：先夹到 [-1, 1]，真机联调时先打印原始值
    const rawX: number = event.axisMap.get(AxisModel.ABS_X) ?? 0;
    const hatX: number = event.axisMap.get(AxisModel.ABS_HAT0X) ?? 0;
    const axis: number = Math.max(-1, Math.min(1, rawX !== 0 ? rawX : hatX));
    this.world.paddle.axis = axis;
    this.world.paddle.targetX = -1;
  }

  @Builder
  overlayTitle(title: string, subtitle: string) {
    Column({ space: 10 }) {
      Text(title)
        .fontSize(28)
        .fontWeight(FontWeight.Bold)
        .fontColor('#E8F0FF')
      Text(subtitle)
        .fontSize(14)
        .fontColor('#8FB4E8')
        .textAlign(TextAlign.Center)
    }
  }

  @Builder
  primaryButton(label: string) {
    // 只做外观；点击统一由覆盖层根节点处理
    Text(label)
      .fontSize(16)
      .fontWeight(FontWeight.Medium)
      .fontColor('#04121F')
      .textAlign(TextAlign.Center)
      .width(180)
      .height(46)
      .borderRadius(23)
      .backgroundColor('#7CC4FF')
  }

  @Builder
  readyOverlay() {
    Column({ space: 18 }) {
      this.overlayTitle('方块守卫', '触屏 / 键盘 / 手柄都能玩\n守住底线，打光所有砖块')
      this.primaryButton('开始')
    }
    .justifyContent(FlexAlign.Center)
    .width('100%')
    .height('100%')
    .backgroundColor('#CC081020')
    .onClick(() => {
      this.primaryAction();
    })
  }

  @Builder
  pausedOverlay() {
    Column({ space: 18 }) {
      this.overlayTitle('已暂停', '退到后台会自动暂停，回来点一下继续')
      this.primaryButton('继续')
    }
    .justifyContent(FlexAlign.Center)
    .width('100%')
    .height('100%')
    .backgroundColor('#CC081020')
    .onClick(() => {
      this.primaryAction();
    })
  }

  @Builder
  levelClearOverlay() {
    Column({ space: 18 }) {
      this.overlayTitle(`第 ${this.hudLevel} 关完成`, `当前分数 ${this.hudScore}　生命 ${this.hudLives}`)
      this.primaryButton('下一关')
    }
    .justifyContent(FlexAlign.Center)
    .width('100%')
    .height('100%')
    .backgroundColor('#CC081020')
    .onClick(() => {
      this.primaryAction();
    })
  }

  @Builder
  overOverlay() {
    Column({ space: 18 }) {
      this.overlayTitle('游戏结束', `分数 ${this.hudScore}　最佳 ${this.hudBest}`)
      this.primaryButton('再来一局')
    }
    .justifyContent(FlexAlign.Center)
    .width('100%')
    .height('100%')
    .backgroundColor('#CC081020')
    .onClick(() => {
      this.primaryAction();
    })
  }

  @Builder
  winOverlay() {
    Column({ space: 18 }) {
      this.overlayTitle('全部通关', `最终分数 ${this.hudScore}　最佳 ${this.hudBest}`)
      this.primaryButton('再玩一次')
    }
    .justifyContent(FlexAlign.Center)
    .width('100%')
    .height('100%')
    .backgroundColor('#CC081020')
    .onClick(() => {
      this.primaryAction();
    })
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Canvas(this.ctx)
        .width('100%')
        .height('100%')
        .backgroundColor('#081020')
        .onReady(() => {
          this.onCanvasReady();
        })
        .onTouch((event: TouchEvent) => {
          this.onTouchEvent(event);
        })

      if (this.phase === GameState.Playing) {
        Row() {
          Text(`${this.hudLevel}/${this.world.levelCount}　${this.levelName}`)
            .fontSize(12)
            .fontColor('#7E9CC4')
            .padding({ left: 14 })
          Blank()
          Text('暂停')
            .fontSize(12)
            .fontColor('#BBD6F5')
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .borderRadius(14)
            .backgroundColor('#33203355')
            .onClick(() => {
              this.pause();
            })
        }
        .width('100%')
        .padding({ top: 12, right: 12 })
        .hitTestBehavior(HitTestMode.Block)
      }

      if (this.phase === GameState.Ready) {
        this.readyOverlay()
      } else if (this.phase === GameState.Paused) {
        this.pausedOverlay()
      } else if (this.phase === GameState.LevelClear) {
        this.levelClearOverlay()
      } else if (this.phase === GameState.Over) {
        this.overOverlay()
      } else if (this.phase === GameState.Win) {
        this.winOverlay()
      }
    }
    .width('100%')
    .height('100%')
    .focusable(true)
    .defaultFocus(true)
    .focusScopeId('miniGame', true, false)
    .onKeyEvent((event: KeyEvent) => {
      this.onKey(event);
    })
    .onFocusAxisEvent((event: FocusAxisEvent) => {
      this.onAxis(event);
    })
    .onVisibleAreaApproximateChange(this.visibleOptions, (isExpanding: boolean, currentRatio: number) => {
      if (!isExpanding && currentRatio <= 0) {
        this.stopLoop();
      } else if (this.phase === GameState.Playing) {
        this.startLoop();
      }
    })
  }
}
