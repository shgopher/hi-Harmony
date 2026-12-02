// entry/src/main/ets/camera/PhotoTaker.ets
import { camera } from '@kit.CameraKit';
import { image } from '@kit.ImageKit';
import { fileIo } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '../common/Logger';

const TAG: string = 'PhotoTaker';

/**
 * 拍照落盘：监听只注册一次，每次 take() 复用同一个 photoOutput。
 * 拿到 JPEG 分量后写沙箱，并释放 photo.main。
 */
export class PhotoTaker {
  private photo: camera.PhotoOutput;
  private filesDir: string;
  private pending?: (path: string) => void;

  constructor(photo: camera.PhotoOutput, filesDir: string) {
    this.photo = photo;
    this.filesDir = filesDir;
    this.photo.on('photoAvailable', (err: BusinessError, data: camera.Photo) => {
      this.onPhoto(err, data);
    });
  }

  private onPhoto(err: BusinessError, data: camera.Photo): void {
    const resolve = this.pending;
    this.pending = undefined;
    if (err || !data) {
      Logger.error(TAG, `photoAvailable failed: ${err?.code}`);
      resolve?.('');
      return;
    }
    data.main.getComponent(image.ComponentType.JPEG, (err2: BusinessError, component: image.Component) => {
      if (err2 || !component) {
        Logger.error(TAG, `getComponent failed: ${err2?.code}`);
        data.main.release();
        resolve?.('');
        return;
      }
      const path = `${this.filesDir}/shot_${Date.now()}.jpg`;
      try {
        const file = fileIo.openSync(path, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE);
        try {
          fileIo.writeSync(file.fd, component.byteBuffer);
        } finally {
          fileIo.closeSync(file);
        }
        resolve?.(path);
      } catch (error) {
        const e = error as BusinessError;
        Logger.error(TAG, `write photo failed: ${e.code}, ${e.message}`);
        resolve?.('');
      } finally {
        data.main.release();
      }
    });
  }

  take(): Promise<string> {
    return new Promise<string>((resolve, reject) => {
      this.pending = (path: string) => {
        if (path.length > 0) {
          resolve(path);
        } else {
          reject(new Error('take photo failed'));
        }
      };
      const settings: camera.PhotoCaptureSetting = {
        quality: camera.QualityLevel.QUALITY_LEVEL_HIGH,
        rotation: this.photo.getPhotoRotation(),
        mirror: false
      };
      this.photo.capture(settings, (err: BusinessError) => {
        if (err) {
          this.pending = undefined;
          reject(new Error(`capture failed: ${err.code}`));
        }
      });
    });
  }
}
