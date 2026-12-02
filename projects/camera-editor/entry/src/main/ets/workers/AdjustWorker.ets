// entry/src/main/ets/workers/AdjustWorker.ets
import { ThreadWorkerGlobalScope, MessageEvents, worker } from '@kit.ArkTS';

interface AdjustMessage {
  buffer: ArrayBuffer;
  width: number;
  height: number;
  brightness: number;
  saturation: number;
}

const workerPort: ThreadWorkerGlobalScope = worker.workerPort;

function clamp(value: number): number {
  return value < 0 ? 0 : (value > 255 ? 255 : value);
}

workerPort.onmessage = (event: MessageEvents) => {
  const msg = event.data as AdjustMessage;
  const bytes = new Uint8Array(msg.buffer);
  for (let y = 0; y < msg.height; y++) {
    for (let x = 0; x < msg.width; x++) {
      const offset = (y * msg.width + x) * 4;
      const r = bytes[offset] * msg.brightness;
      const g = bytes[offset + 1] * msg.brightness;
      const b = bytes[offset + 2] * msg.brightness;
      const gray = 0.299 * r + 0.587 * g + 0.114 * b;
      bytes[offset] = clamp(gray + (r - gray) * msg.saturation);
      bytes[offset + 1] = clamp(gray + (g - gray) * msg.saturation);
      bytes[offset + 2] = clamp(gray + (b - gray) * msg.saturation);
    }
  }
  workerPort.postMessage(msg.buffer, [msg.buffer]);
};
