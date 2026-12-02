// entry/src/main/ets/camera/CameraPermission.ets
import { abilityAccessCtrl, common, Permissions } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '../common/Logger';

const TAG: string = 'CameraPermission';
const PERMISSIONS: Permissions[] = ['ohos.permission.CAMERA'];

export class CameraPermission {
  static async request(context: common.UIAbilityContext): Promise<boolean> {
    const manager = abilityAccessCtrl.createAtManager();
    try {
      const result = await manager.requestPermissionsFromUser(context, PERMISSIONS);
      for (let i = 0; i < result.authResults.length; i++) {
        if (result.authResults[i] !== 0) {
          Logger.warn(TAG, `permission denied: ${PERMISSIONS[i]}`);
          return false;
        }
      }
      return true;
    } catch (error) {
      const err = error as BusinessError;
      Logger.error(TAG, `requestPermissionsFromUser failed: ${err.code}, ${err.message}`);
      return false;
    }
  }
}
