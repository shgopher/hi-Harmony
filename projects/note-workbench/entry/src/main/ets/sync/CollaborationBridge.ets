// entry/src/main/ets/sync/CollaborationBridge.ets
import { abilityAccessCtrl, Caller, common, PermissionRequestResult, Permissions, Want } from '@kit.AbilityKit';
import { distributedDataObject } from '@kit.ArkData';
import { distributedDeviceManager } from '@kit.DistributedServiceKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '../common/Logger';
import { workspaceStore } from '../store/WorkspaceStore';

const BUNDLE_NAME: string = 'com.example.noteworkbench.demo';
const ABILITY_NAME: string = 'EntryAbility';
const SESSION_KEY: string = 'distributedSessionId';
const EDITOR_ID: string = `${Date.now()}`;
const PERMISSION: Permissions = 'ohos.permission.DISTRIBUTED_DATASYNC';

class CollabDoc {
  title: string | undefined = undefined;
  content: string | undefined = undefined;
  caret: number | undefined = undefined;
  stamp: number | undefined = undefined;
  editorId: string | undefined = undefined;
}

// 两台设备通过「跨设备 Call」拉起同一个 UIAbility，双方用同一个 sessionId 加入组网；
// 之后只同步 {title, content, caret, stamp} 四个属性，不整篇覆盖。
export class CollaborationBridge {
  private static object: distributedDataObject.DataObject | undefined = undefined;
  private static remoteCaller: Caller | undefined = undefined;
  private static sessionId: string = '';
  private static lastPushedStamp: number = 0;
  private static lastAppliedStamp: number = 0;
  private static pushingLocal: boolean = false;
  private static observer: distributedDataObject.DataObserver = (sessionId: string, fields: Array<string>) => {
    CollaborationBridge.handleChange(sessionId, fields);
  };

  private static async ensurePermission(context: common.UIAbilityContext): Promise<void> {
    const manager = abilityAccessCtrl.createAtManager();
    const result: PermissionRequestResult =
      await manager.requestPermissionsFromUser(context, [PERMISSION]);
    if (result.authResults.length === 0 || result.authResults[0] !== 0) {
      throw new Error('未授予分布式数据同步权限');
    }
  }

  private static findPeer(): string {
    const manager = distributedDeviceManager.createDeviceManager(BUNDLE_NAME);
    const devices = manager.getAvailableDeviceListSync();
    for (const device of devices) {
      if (device.networkId !== undefined && device.networkId.length > 0) {
        return device.networkId;
      }
    }
    return '';
  }

  // 发起端：选一台可信设备，把 sessionId 通过 Call 参数带过去。
  static async start(context: common.UIAbilityContext, title: string, content: string, caret: number): Promise<void> {
    await CollaborationBridge.ensurePermission(context);
    const deviceId: string = CollaborationBridge.findPeer();
    if (deviceId.length === 0) {
      throw new Error('未发现在线的可信设备：需同一华为账号、同一局域网并开启多设备协同');
    }
    CollaborationBridge.stop();
    const sessionId: string = distributedDataObject.genSessionId();
    const seed = new CollabDoc();
    seed.title = title;
    seed.content = content;
    seed.caret = caret;
    seed.stamp = Date.now();
    seed.editorId = EDITOR_ID;
    CollaborationBridge.object = distributedDataObject.create(context, seed);
    CollaborationBridge.object.on('change', CollaborationBridge.observer);
    await CollaborationBridge.object.setSessionId(sessionId);
    CollaborationBridge.sessionId = sessionId;
    CollaborationBridge.lastPushedStamp = seed.stamp;

    const parameters: Record<string, Object> = {};
    parameters['distributedSessionId'] = sessionId;
    parameters['ohos.aafwk.param.callAbilityToForeground'] = true;
    const want: Want = {
      bundleName: BUNDLE_NAME,
      abilityName: ABILITY_NAME,
      deviceId: deviceId,
      parameters: parameters
    };
    CollaborationBridge.remoteCaller = await context.startAbilityByCall(want);
    workspaceStore.setCollabState('on', '已连接，对端编辑会实时同步');
  }

  // 接收端：被 Call 拉起后加入同一个 session。
  static async accept(context: common.UIAbilityContext, sessionId: string): Promise<void> {
    if (sessionId.length === 0 || CollaborationBridge.sessionId === sessionId) {
      return;
    }
    await CollaborationBridge.ensurePermission(context);
    CollaborationBridge.stop();
    const seed = new CollabDoc();
    CollaborationBridge.object = distributedDataObject.create(context, seed);
    CollaborationBridge.object.on('change', CollaborationBridge.observer);
    await CollaborationBridge.object.setSessionId(sessionId);
    CollaborationBridge.sessionId = sessionId;
    workspaceStore.setCollabState('on', '已加入协同，可继续编辑');
  }

  static publish(title: string, content: string, caret: number): void {
    const object = CollaborationBridge.object;
    if (object === undefined) {
      return;
    }
    CollaborationBridge.pushingLocal = true;
    const stamp: number = Date.now();
    CollaborationBridge.lastPushedStamp = stamp;
    object['title'] = title;
    object['content'] = content;
    object['caret'] = caret;
    object['stamp'] = stamp;
    object['editorId'] = EDITOR_ID;
    CollaborationBridge.pushingLocal = false;
  }

  private static handleChange(sessionId: string, fields: Array<string>): void {
    const object = CollaborationBridge.object;
    if (object === undefined || CollaborationBridge.pushingLocal) {
      return;
    }
    const stamp: number = object['stamp'] === undefined ? 0 : object['stamp'] as number;
    const editorId: string = object['editorId'] === undefined ? '' : object['editorId'] as string;
    if (editorId === EDITOR_ID || stamp <= CollaborationBridge.lastAppliedStamp) {
      return;
    }
    CollaborationBridge.lastAppliedStamp = stamp;
    const title: string = object['title'] === undefined ? workspaceStore.activeTitle : object['title'] as string;
    const content: string = object['content'] === undefined ? workspaceStore.activeContent : object['content'] as string;
    const caret: number = object['caret'] === undefined ? workspaceStore.activeCaret : object['caret'] as number;
    workspaceStore.applyRemoteContent(title, content, caret);
    workspaceStore.setCollabState('on', '已接收对端更新');
  }

  static stop(): void {
    const object = CollaborationBridge.object;
    if (object !== undefined) {
      try {
        object.off('change', CollaborationBridge.observer);
        object.setSessionId(() => {
        });
      } catch (error) {
        const err = error as BusinessError;
        Logger.warn(`stop collaboration failed: ${err.code} ${err.message}`);
      }
    }
    if (CollaborationBridge.remoteCaller !== undefined) {
      try {
        CollaborationBridge.remoteCaller.release();
      } catch (error) {
        const err = error as BusinessError;
        Logger.warn(`release caller failed: ${err.code} ${err.message}`);
      }
    }
    CollaborationBridge.object = undefined;
    CollaborationBridge.remoteCaller = undefined;
    CollaborationBridge.sessionId = '';
    CollaborationBridge.lastPushedStamp = 0;
    CollaborationBridge.lastAppliedStamp = 0;
    workspaceStore.setCollabState('off', '');
  }

  static isActive(): boolean {
    return CollaborationBridge.object !== undefined;
  }
}
