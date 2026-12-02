// entry/src/main/ets/edit/Watermark.ets
import { image } from '@kit.ImageKit';
import { LengthMetricsUnit } from '@kit.ArkUI';

export interface WatermarkOptions {
  text: string;
  x: number;
  y: number;
  fontSize: number;
  color: string;
  opacity: number;
}

/**
 * 用离屏画布合成文字水印。
 * 画布显式指定 PX 单位：宽高、坐标、字号都按物理像素算，导出不会掉分辨率。
 */
export async function drawWatermark(base: image.PixelMap, options: WatermarkOptions): Promise<image.PixelMap> {
  const info = await base.getImageInfo();
  const width = info.size.width;
  const height = info.size.height;

  const canvas = new OffscreenCanvas(width, height, LengthMetricsUnit.PX);
  const ctx = canvas.getContext('2d') as OffscreenCanvasRenderingContext2D;
  ctx.drawImage(base, 0, 0, width, height);
  ctx.font = `${options.fontSize}px sans-serif`;
  ctx.fillStyle = options.color;
  ctx.globalAlpha = options.opacity;
  ctx.fillText(options.text, options.x, options.y + options.fontSize);
  return ctx.getPixelMap(0, 0, width, height);
}
