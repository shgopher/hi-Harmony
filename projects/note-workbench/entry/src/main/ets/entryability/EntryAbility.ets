// entry/src/main/ets/entryability/EntryAbility.ets
import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { display, window } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '../common/Logger';
import { ContinuationPayload, workspaceStore } from '../store/WorkspaceStore';
import { WindowBridge } from '../window/WindowBridge';
import { CollaborationBridge } from '../sync/CollaborationBridge';

const CONT_NOTE_ID: string = 'noteId';
const CONT_NOTE_TITLE: string = 'noteTitle';
const CONT_NOTE_CONTENT: string = 'noteContent';
const CONT_NOTE_CARET: string = 'noteCaret';
const SESSION_KEY: string = 'distributedSessionId';

export default class EntryAbility extends UIAbility {
  private pendingContinuation: ContinuationPayload | undefined = undefined;
  private pendingSessionId: string = '';
  private sizeListenerAttached: boolean = false;

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    if (launchParam.launchReason === AbilityConstant.LaunchReason.CONTINUATION && want.parameters !== undefined) {
      const parameters = want.parameters;
      if (parameters[CONT_NOTE_ID] !== undefined && parameters[CONT_NOTE_CONTENT] !== undefined) {
        this.pendingContinuation = {
          noteId: parameters[CONT_NOTE_ID] as string,
          title: parameters[CONT_NOTE_TITLE] === undefined ? '' : parameters[CONT_NOTE_TITLE] as string,
          content: parameters[CONT_NOTE_CONTENT] as string,
          caret: parameters[CONT_NOTE_CARET] === undefined ? 0 : parameters[CONT_NOTE_CARET] as number
        };
      }
    }
    if (want.parameters !== undefined && want.parameters[SESSION_KEY] !== undefined) {
      this.pendingSessionId = want.parameters[SESSION_KEY] as string;
    }
  }

  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    if (launchParam.launchReason === AbilityConstant.LaunchReason.CONTINUATION && want.parameters !== undefined) {
      const parameters = want.parameters;
      if (parameters[CONT_NOTE_ID] !== undefined && parameters[CONT_NOTE_CONTENT] !== undefined) {
        this.pendingContinuation = {
          noteId: parameters[CONT_NOTE_ID] as string,
          title: parameters[CONT_NOTE_TITLE] === undefined ? '' : parameters[CONT_NOTE_TITLE] as string,
          content: parameters[CONT_NOTE_CONTENT] as string,
          caret: parameters[CONT_NOTE_CARET] === undefined ? 0 : parameters[CONT_NOTE_CARET] as number
        };
        if (workspaceStore.ready) {
          this.applyPendingContinuation().catch((error: Error) => {
            Logger.error(`apply continuation failed: ${error.message}`);
          });
        }
      }
    }
    if (want.parameters !== undefined && want.parameters[SESSION_KEY] !== undefined) {
      this.pendingSessionId = want.parameters[SESSION_KEY] as string;
      this.joinSession();
    }
  }

  // 接续发起：先把编辑器中未落盘的内容 flush，再放进 wantParam。
  async onContinue(wantParam: Record<string, Object | undefined>): Promise<AbilityConstant.OnContinueResult> {
    const payload: ContinuationPayload = await workspaceStore.prepareContinuation();
    wantParam[CONT_NOTE_ID] = payload.noteId;
    wantParam[CONT_NOTE_TITLE] = payload.title;
    wantParam[CONT_NOTE_CONTENT] = payload.content;
    wantParam[CONT_NOTE_CARET] = payload.caret;
    return AbilityConstant.OnContinueResult.AGREE;
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    this.prepare(windowStage);
  }

  // 接续迁移启动只触发 onWindowStageRestore，不触发 onWindowStageCreate。
  onWindowStageRestore(windowStage: window.WindowStage): void {
    this.prepare(windowStage);
  }

  private async prepare(windowStage: window.WindowStage): Promise<void> {
    WindowBridge.attach(windowStage);
    await workspaceStore.init(this.context);
    await this.applyPendingContinuation();
    windowStage.loadContent('pages/Index', (err: BusinessError) => {
      if (err.code !== 0) {
        Logger.error(`loadContent failed: ${err.code} ${err.message}`);
        return;
      }
      // 页面存在之后才能弹权限框，否则接收端的协同加入会静默失败。
      this.joinSession();
    });
    this.setupMainWindow(windowStage);
  }

  private async applyPendingContinuation(): Promise<void> {
    if (this.pendingContinuation === undefined) {
      return;
    }
    const payload = this.pendingContinuation;
    this.pendingContinuation = undefined;
    await workspaceStore.applyContinuation(payload);
  }

  private joinSession(): void {
    if (this.pendingSessionId.length === 0) {
      return;
    }
    const sessionId: string = this.pendingSessionId;
    this.pendingSessionId = '';
    CollaborationBridge.accept(this.context, sessionId).catch((error: Error) => {
      Logger.error(`accept collaboration failed: ${error.message}`);
      workspaceStore.setCollabState('error', `加入协同失败：${error.message}`);
    });
  }

  private setupMainWindow(windowStage: window.WindowStage): void {
    try {
      const mainWindow = windowStage.getMainWindowSync();
      const limits: window.WindowLimits = {
        minWidth: 360,
        minHeight: 520,
        pixelUnit: window.PixelUnit.VP
      };
      mainWindow.setWindowLimits(limits);
      const density: number = display.getDefaultDisplaySync().densityPixels;
      const rect = mainWindow.getWindowProperties().windowRect;
      workspaceStore.updateWindowSize(rect.width, density);
      if (!this.sizeListenerAttached) {
        this.sizeListenerAttached = true;
        mainWindow.on('windowSizeChange', (size: window.Size) => {
          workspaceStore.updateWindowSize(size.width, density);
        });
      }
    } catch (error) {
      const err = error as BusinessError;
      Logger.error(`setupMainWindow failed: ${err.code} ${err.message}`);
    }
  }

  onBackground(): void {
    workspaceStore.flushActive();
  }

  onDestroy(): void {
    CollaborationBridge.stop();
  }
}
