// entry/src/main/ets/edit/Orientation.ets
import { image } from '@kit.ImageKit';

const ORIENTATION_NAME: Record<string, number> = {
  'Top-left': 1,
  'Top-right': 2,
  'Bottom-right': 3,
  'Bottom-left': 4,
  'Left-top': 5,
  'Right-top': 6,
  'Right-bottom': 7,
  'Left-bottom': 8
};

/** 读取 EXIF 方向；读不到时按 1（正常）处理。 */
export async function readOrientation(source: image.ImageSource): Promise<number> {
  const raw = await source.getImageProperty(image.PropertyKey.ORIENTATION, { index: 0, defaultValue: 'Top-left' });
  const numeric = Number.parseInt(raw, 10);
  return Number.isNaN(numeric) ? (ORIENTATION_NAME[raw] ?? 1) : numeric;
}

/** 按 EXIF 定义把像素转正；5/7 的顺序是"先镜像再旋转"。 */
export async function normalizeOrientation(pm: image.PixelMap, orientation: number): Promise<void> {
  switch (orientation) {
    case 2:
      pm.flipSync(true, false);
      break;
    case 3:
      await pm.rotate(180);
      break;
    case 4:
      pm.flipSync(false, true);
      break;
    case 5:
      pm.flipSync(true, false);
      await pm.rotate(90);
      break;
    case 6:
      await pm.rotate(270);
      break;
    case 7:
      pm.flipSync(true, false);
      await pm.rotate(270);
      break;
    case 8:
      await pm.rotate(90);
      break;
    default:
      break;
  }
}
