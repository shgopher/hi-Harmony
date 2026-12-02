// entry/src/main/ets/edit/Adjust.ets
import { image } from '@kit.ImageKit';
import { worker, MessageEvents } from '@kit.ArkTS';

interface AdjustMessage {
  buffer: ArrayBuffer;
  width: number;
  height: number;
  brightness: number;
  saturation: number;
}

const adjustWorker = new worker.ThreadWorker('entry/ets/workers/AdjustWorker.ets');

/**
 * 像素级亮度/饱和度：readPixelsToBuffer → Worker 计算 → 写回。
 * readPixelsToBuffer 的缓冲是紧凑的（不含 stride padding），按 width×height×4 遍历即可。
 */
export async function applyAdjust(
  pm: image.PixelMap, brightness: number, saturation: number, opacity: number
): Promise<image.PixelMap> {
  const info = await pm.getImageInfo();
  const buffer = new ArrayBuffer(pm.getPixelBytesNumber());
  await pm.readPixelsToBuffer(buffer);

  const message: AdjustMessage = {
    buffer: buffer,
    width: info.size.width,
    height: info.size.height,
    brightness: brightness,
    saturation: saturation
  };

  const result = await new Promise<ArrayBuffer>((resolve) => {
    adjustWorker.onmessage = (event: MessageEvents) => resolve(event.data as ArrayBuffer);
    adjustWorker.postMessage(message, [buffer]);
  });

  await pm.writeBufferToPixels(result);
  if (opacity < 1) {
    await pm.opacity(opacity);
  }
  return pm;
}
