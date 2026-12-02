// entry/src/main/ets/player/BackgroundTask.ets
import { common, wantAgent } from '@kit.AbilityKit';
import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '../common/Logger';

const TAG = 'BackgroundTask';

/**
 * 长时任务的唯一入口。
 * 规则：播放/恢复时申请，暂停/停止/播放完成时取消；重复调用必须幂等。
 */
export class BackgroundTask {
  private running: boolean = false;

  get isRunning(): boolean {
    return this.running;
  }

  async start(context: common.UIAbilityContext): Promise<void> {
    if (this.running) {
      return;
    }
    const info: wantAgent.WantAgentInfo = {
      wants: [
        {
          bundleName: context.abilityInfo.bundleName,
          abilityName: context.abilityInfo.name
        }
      ],
      actionType: wantAgent.OperationType.START_ABILITIES,
      requestCode: 0,
      actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
    };
    try {
      const agent = await wantAgent.getWantAgent(info);
      await backgroundTaskManager.startBackgroundRunning(context,
        backgroundTaskManager.BackgroundMode.AUDIO_PLAYBACK, agent);
      this.running = true;
      Logger.info(TAG, 'AUDIO_PLAYBACK task started');
    } catch (error) {
      const err = error as BusinessError;
      Logger.error(TAG, `startBackgroundRunning failed: code=${err.code}, message=${err.message}`);
    }
  }

  async stop(context: common.UIAbilityContext): Promise<void> {
    if (!this.running) {
      return;
    }
    try {
      await backgroundTaskManager.stopBackgroundRunning(context);
      this.running = false;
      Logger.info(TAG, 'AUDIO_PLAYBACK task stopped');
    } catch (error) {
      const err = error as BusinessError;
      Logger.error(TAG, `stopBackgroundRunning failed: code=${err.code}, message=${err.message}`);
    }
  }
}
