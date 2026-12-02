// entry/src/main/ets/camera/CameraSession.ets
import { camera } from '@kit.CameraKit';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '../common/Logger';
import { PhotoTaker } from './PhotoTaker';
import { applyFocus, resetFocus as resetSessionFocus, toCameraPoint } from './FocusPoint';

const TAG: string = 'CameraSession';

/**
 * 相机会话层：只负责设备、输入输出、会话与生命周期。
 * 顺序固定为：createCameraInput/open → preview/photo output → beginConfig/add/commit/start。
 */
export class CameraSession {
  private context: common.UIAbilityContext;
  private manager?: camera.CameraManager;
  private input?: camera.CameraInput;
  private preview?: camera.PreviewOutput;
  private photo?: camera.PhotoOutput;
  private session?: camera.PhotoSession;
  private taker?: PhotoTaker;
  private surfaceId: string = '';
  private front: boolean = false;

  constructor(context: common.UIAbilityContext) {
    this.context = context;
  }

  isFront(): boolean {
    return this.front;
  }

  async open(surfaceId: string): Promise<void> {
    this.surfaceId = surfaceId;
    const manager = camera.getCameraManager(this.context);
    this.manager = manager;

    const devices = manager.getSupportedCameras();
    if (devices.length === 0) {
      throw new Error('no camera device');
    }
    const device = this.pickDevice(devices);
    const capability = manager.getSupportedOutputCapability(device, camera.SceneMode.NORMAL_PHOTO);
    if (!capability.previewProfiles.length || !capability.photoProfiles.length) {
      throw new Error('camera output capability missing');
    }
    const previewProfile = this.pickPreviewProfile(capability, surfaceId);
    const photoProfile = capability.photoProfiles[0];

    const input = manager.createCameraInput(device);
    this.input = input;
    await input.open();

    const preview = manager.createPreviewOutput(previewProfile, surfaceId);
    const photo = manager.createPhotoOutput(photoProfile);
    this.preview = preview;
    this.photo = photo;

    const session = manager.createSession(camera.SceneMode.NORMAL_PHOTO) as camera.PhotoSession;
    this.session = session;
    session.beginConfig();
    session.addInput(input);
    session.addOutput(preview);
    session.addOutput(photo);
    await session.commitConfig();
    await session.start();

    this.taker = new PhotoTaker(photo, this.context.filesDir);
    this.resetFocus();
    Logger.info(TAG, `camera started, front=${this.front}`);
  }

  private pickDevice(devices: camera.CameraDevice[]): camera.CameraDevice {
    const position = this.front
      ? camera.CameraPosition.CAMERA_POSITION_FRONT
      : camera.CameraPosition.CAMERA_POSITION_BACK;
    const found = devices.find((device: camera.CameraDevice) => device.cameraPosition === position);
    return found ?? devices[0];
  }

  private pickPreviewProfile(capability: camera.CameraOutputCapability,
    surfaceId: string): camera.Profile {
    // 优先挑与 Surface 比例接近的 profile，避免预览拉伸
    const profiles = capability.previewProfiles;
    let best = profiles[0];
    let bestDelta = Number.MAX_VALUE;
    for (let i = 0; i < profiles.length; i++) {
      const profile = profiles[i];
      const delta = Math.abs(profile.size.width / profile.size.height - 9 / 16);
      if (delta < bestDelta) {
        bestDelta = delta;
        best = profile;
      }
    }
    Logger.info(TAG, `preview profile: ${best.size.width}x${best.size.height}, surface=${surfaceId}`);
    return best;
  }

  async switchCamera(): Promise<void> {
    this.front = !this.front;
    await this.release();
    await this.open(this.surfaceId);
  }

  async takePhoto(): Promise<string> {
    if (!this.taker) {
      throw new Error('camera not ready');
    }
    return this.taker.take();
  }

  hasFlash(): boolean {
    try {
      return this.session?.hasFlash() ?? false;
    } catch (error) {
      return false;
    }
  }

  setFlash(on: boolean): void {
    const session = this.session;
    if (!session) {
      return;
    }
    const mode = on ? camera.FlashMode.FLASH_MODE_OPEN : camera.FlashMode.FLASH_MODE_CLOSE;
    try {
      if (session.isFlashModeSupported(mode)) {
        session.setFlashMode(mode);
      }
    } catch (error) {
      const err = error as BusinessError;
      Logger.error(TAG, `setFlashMode failed: ${err.code}, ${err.message}`);
    }
  }

  getZoomRange(): number[] {
    try {
      return this.session?.getZoomRatioRange() ?? [1, 1];
    } catch (error) {
      return [1, 1];
    }
  }

  zoomTo(ratio: number): void {
    const range = this.getZoomRange();
    if (range.length < 2) {
      return;
    }
    const clamped = Math.min(Math.max(ratio, range[0]), range[1]);
    try {
      this.session?.setZoomRatio(clamped);
    } catch (error) {
      const err = error as BusinessError;
      Logger.error(TAG, `setZoomRatio failed: ${err.code}, ${err.message}`);
    }
  }

  focusAt(x: number, y: number, width: number, height: number): void {
    const session = this.session;
    if (!session || width <= 0 || height <= 0) {
      return;
    }
    applyFocus(session, toCameraPoint(x, y, width, height));
  }

  resetFocus(): void {
    const session = this.session;
    if (session) {
      resetSessionFocus(session);
    }
  }

  async release(): Promise<void> {
    const session = this.session;
    const preview = this.preview;
    const photo = this.photo;
    const input = this.input;
    this.session = undefined;
    this.preview = undefined;
    this.photo = undefined;
    this.input = undefined;
    this.taker = undefined;
    try {
      await session?.stop();
    } catch (error) {
      Logger.warn(TAG, 'session stop failed');
    }
    try {
      await preview?.release();
    } catch (error) {
      Logger.warn(TAG, 'preview release failed');
    }
    try {
      await photo?.release();
    } catch (error) {
      Logger.warn(TAG, 'photo release failed');
    }
    try {
      await session?.release();
    } catch (error) {
      Logger.warn(TAG, 'session release failed');
    }
    try {
      await input?.close();
    } catch (error) {
      Logger.warn(TAG, 'input close failed');
    }
    Logger.info(TAG, 'camera released');
  }
}
