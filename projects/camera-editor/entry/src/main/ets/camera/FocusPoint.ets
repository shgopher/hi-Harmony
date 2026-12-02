// entry/src/main/ets/camera/FocusPoint.ets
import { camera } from '@kit.CameraKit';
import { display } from '@kit.ArkUI';

/**
 * 把预览区域的触摸点（vp）转换成相机坐标（0~1，以"充电口在右侧"的横向为基准）。
 */
export function toCameraPoint(x: number, y: number, width: number, height: number): camera.Point {
  const rotation = (display.getDefaultDisplaySync().rotation ?? 0) * 90;
  if (rotation === 0) {
    return { x: y / height, y: 1 - x / width };
  }
  if (rotation === 90) {
    return { x: 1 - x / width, y: 1 - y / height };
  }
  if (rotation === 180) {
    return { x: 1 - y / height, y: x / width };
  }
  return { x: x / width, y: y / height };
}

/** 手动对焦 + 测光；调用方在 3s 后调 resetFocus() 回到连续自动。 */
export function applyFocus(session: camera.PhotoSession, point: camera.Point): void {
  if (!session.isFocusModeSupported(camera.FocusMode.FOCUS_MODE_AUTO)) {
    return;
  }
  if (session.isExposureModeSupported(camera.ExposureMode.EXPOSURE_MODE_AUTO)) {
    session.setExposureMode(camera.ExposureMode.EXPOSURE_MODE_AUTO);
  }
  session.setFocusMode(camera.FocusMode.FOCUS_MODE_AUTO);
  session.setFocusPoint(point);
  session.setMeteringPoint(point);
}

/** 回到连续自动对焦/曝光。 */
export function resetFocus(session: camera.PhotoSession): void {
  if (session.isFocusModeSupported(camera.FocusMode.FOCUS_MODE_CONTINUOUS_AUTO)) {
    session.setFocusMode(camera.FocusMode.FOCUS_MODE_CONTINUOUS_AUTO);
  }
  if (session.isExposureModeSupported(camera.ExposureMode.EXPOSURE_MODE_CONTINUOUS_AUTO)) {
    session.setExposureMode(camera.ExposureMode.EXPOSURE_MODE_CONTINUOUS_AUTO);
  }
}
