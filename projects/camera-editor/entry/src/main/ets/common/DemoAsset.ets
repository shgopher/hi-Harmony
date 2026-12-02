// entry/src/main/ets/common/DemoAsset.ets
import { common } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';
import { Logger } from './Logger';

const TAG: string = 'DemoAsset';
const RAW_NAME: string = 'demo.jpg';
const TARGET_NAME: string = 'demo_4000x3000.jpg';

/** 把 rawfile 里的演示大图复制到沙箱，返回可直接解码的路径。 */
export class DemoAsset {
  static async ensure(context: common.UIAbilityContext): Promise<string> {
    const targetPath = `${context.filesDir}/${TARGET_NAME}`;
    if (fileIo.accessSync(targetPath)) {
      return targetPath;
    }
    const bytes: Uint8Array = await context.resourceManager.getRawFileContent(RAW_NAME);
    const file = fileIo.openSync(targetPath, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE);
    try {
      fileIo.writeSync(file.fd, bytes.buffer as ArrayBuffer);
    } finally {
      fileIo.closeSync(file);
    }
    Logger.info(TAG, `demo asset ready: ${targetPath}`);
    return targetPath;
  }
}
