// entry/src/main/ets/entryability/EntryAbility.ets
import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { AppRuntime } from '../common/AppRuntime';
import { Logger } from '../common/Logger';
import { PlayerService } from '../player/PlayerService';

const TAG = 'EntryAbility';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    AppRuntime.setContext(this.context);
    Logger.info(TAG, 'onCreate');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index', (error: BusinessError) => {
      if (error.code) {
        Logger.error(TAG, `loadContent failed: code=${error.code}, message=${error.message}`);
        return;
      }
      Logger.info(TAG, 'loadContent succeeded');
    });
  }

  onDestroy(): void {
    void PlayerService.shared.release();
    AppRuntime.clear();
  }
}
