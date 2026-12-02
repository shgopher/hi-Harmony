// entry/src/main/ets/window/WindowBridge.ets
import { window } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '../common/Logger';

const SUB_WINDOW_NAME: string = 'note-editor-window';

export class WindowBridge {
  private static stage: window.WindowStage | undefined = undefined;
  private static editorWindow: window.Window | undefined = undefined;

  static attach(stage: window.WindowStage): void {
    WindowBridge.stage = stage;
  }

  static getMainWindow(): window.Window | undefined {
    if (WindowBridge.stage === undefined) {
      return undefined;
    }
    try {
      return WindowBridge.stage.getMainWindowSync();
    } catch (error) {
      const err = error as BusinessError;
      Logger.error(`getMainWindow failed: ${err.code} ${err.message}`);
      return undefined;
    }
  }

  static isEditorWindowOpen(): boolean {
    return WindowBridge.editorWindow !== undefined;
  }

  // PC/2in1：把当前笔记放到独立子窗，主窗继续浏览列表。
  static async openEditorWindow(): Promise<void> {
    if (WindowBridge.stage === undefined) {
      throw new Error('WindowStage is not attached');
    }
    if (WindowBridge.editorWindow !== undefined) {
      await WindowBridge.editorWindow.showWindow();
      return;
    }
    const options: window.SubWindowOptions = {
      title: 'Note Workbench',
      decorEnabled: true,
      zLevelAboveParentLoosened: true
    };
    const subWindow = await WindowBridge.stage.createSubWindowWithOptions(SUB_WINDOW_NAME, options);
    await subWindow.resize(920, 720);
    await subWindow.moveWindowTo(160, 120);
    await new Promise<void>((resolve: () => void, reject: (reason: Error) => void) => {
      subWindow.setUIContent('pages/EditorWindow', (err: BusinessError) => {
        if (err.code !== 0) {
          reject(new Error(`setUIContent failed: ${err.code} ${err.message}`));
          return;
        }
        resolve();
      });
    });
    await subWindow.showWindow();
    WindowBridge.editorWindow = subWindow;
  }

  static async closeEditorWindow(): Promise<void> {
    if (WindowBridge.editorWindow === undefined) {
      return;
    }
    const target = WindowBridge.editorWindow;
    WindowBridge.editorWindow = undefined;
    await target.destroyWindow();
  }
}
