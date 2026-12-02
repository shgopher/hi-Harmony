// entry/src/main/ets/edit/EditOps.ets
import { image } from '@kit.ImageKit';
import { effectKit } from '@kit.ArkGraphics2D';
import { EditOp, FilterId } from './EditTypes';
import { applyAdjust } from './Adjust';
import { drawWatermark } from './Watermark';
import { ImageFilter } from '../native/ImageFilter';

/**
 * 所有编辑操作的唯一入口：预览与导出都走这里，
 * 保证"预览看到的顺序"和"导出重放的顺序"是同一份代码。
 */
export async function applyOp(pm: image.PixelMap, op: EditOp): Promise<image.PixelMap> {
  switch (op.kind) {
    case 'crop': {
      const info = await pm.getImageInfo();
      const imageWidth = info.size.width;
      const imageHeight = info.size.height;
      const width = op.widthRatio !== undefined
        ? Math.round(imageWidth * op.widthRatio) : (op.width ?? 0);
      const height = op.heightRatio !== undefined
        ? Math.round(imageHeight * op.heightRatio) : (op.height ?? 0);
      const x = op.xRatio !== undefined ? Math.round(imageWidth * op.xRatio) : (op.x ?? 0);
      const y = op.yRatio !== undefined ? Math.round(imageHeight * op.yRatio) : (op.y ?? 0);
      if (width <= 0 || height <= 0) {
        return pm;
      }
      const safeWidth = Math.min(width, imageWidth - x);
      const safeHeight = Math.min(height, imageHeight - y);
      await pm.crop({ size: { width: safeWidth, height: safeHeight }, x: x, y: y });
      return pm;
    }
    case 'rotate': {
      const angle = op.angle ?? 0;
      if (angle !== 0) {
        await pm.rotate(angle);
      }
      return pm;
    }
    case 'flip': {
      pm.flipSync(op.horizontal ?? false, false);
      return pm;
    }
    case 'filter': {
      return await applyFilter(pm, op.filter ?? 'original');
    }
    case 'adjust': {
      return await applyAdjust(pm, op.brightness ?? 1, op.saturation ?? 1, op.opacity ?? 1);
    }
    case 'watermark': {
      return await applyWatermark(pm, op);
    }
    case 'nativeFilter': {
      return await ImageFilter.apply(pm, 'gray');
    }
    default:
      return pm;
  }
}

async function applyFilter(pm: image.PixelMap, id: FilterId): Promise<image.PixelMap> {
  if (id === 'original') {
    return pm.cloneSync();
  }
  const effect = effectKit.createEffect(pm);
  switch (id) {
    case 'gray':
      return await effect.grayscale().getEffectPixelMap();
    case 'bright':
      return await effect.brightness(0.7).getEffectPixelMap();
    case 'invert':
      return await effect.invert().getEffectPixelMap();
    case 'blur':
      return await effect.blur(5).getEffectPixelMap();
    default:
      return pm.cloneSync();
  }
}

async function applyWatermark(pm: image.PixelMap, op: EditOp): Promise<image.PixelMap> {
  const info = await pm.getImageInfo();
  const width = info.size.width;
  const height = info.size.height;
  const xRatio = op.xRatio ?? 0.05;
  const yRatio = op.yRatio ?? 0.9;
  const fontRatio = op.fontRatio ?? 0.035;
  return await drawWatermark(pm, {
    text: op.text ?? 'Camera Editor',
    x: Math.round(width * xRatio),
    y: Math.round(height * yRatio),
    fontSize: Math.max(12, Math.round(width * fontRatio)),
    color: op.color ?? '#FFFFFF',
    opacity: op.opacity ?? 0.9
  });
}
