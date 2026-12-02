// entry/src/main/ets/edit/EditSession.ets
import { image } from '@kit.ImageKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { EditOp, FilterId } from './EditTypes';
import { applyOp } from './EditOps';
import { encodeToJpeg } from './Encoder';
import { normalizeOrientation, readOrientation } from './Orientation';
import { Logger } from '../common/Logger';

const TAG: string = 'EditSession';
const PROXY_WIDTH: number = 1600;

/**
 * 编辑会话：预览只操作 1600px 代理图，导出时解码原图、按操作清单重放。
 * 五个 PixelMap 的设计被收敛成两个（baseline/proxy），内存与撤销都更可控。
 */
export class EditSession {
  private sourcePath: string = '';
  private orientation: number = 1;
  private baseline?: image.PixelMap;
  private proxy?: image.PixelMap;
  private proxyWidth: number = 0;
  private ops: EditOp[] = [];

  get preview(): image.PixelMap | undefined {
    return this.proxy;
  }

  get opCount(): number {
    return this.ops.length;
  }

  async load(path: string): Promise<void> {
    this.release();
    this.sourcePath = path;
    const source = image.createImageSource(path);
    try {
      const info = await source.getImageInfo();
      const target = Math.min(PROXY_WIDTH, info.size.width);
      const ratio = info.size.height / info.size.width;
      const baseline = await source.createPixelMap({
        editable: true,
        desiredSize: { width: target, height: Math.round(target * ratio) },
        desiredPixelFormat: image.PixelMapFormat.RGBA_8888
      });
      this.orientation = await readOrientation(source);
      if (this.orientation !== 1) {
        await normalizeOrientation(baseline, this.orientation);
      }
      const actual = await baseline.getImageInfo();
      this.proxyWidth = actual.size.width;
      this.baseline = baseline;
      this.proxy = baseline.cloneSync();
      Logger.info(TAG, `loaded ${path}, proxy=${this.proxyWidth}px, orientation=${this.orientation}`);
    } finally {
      await source.release();
    }
  }

  async commit(op: EditOp): Promise<image.PixelMap | undefined> {
    if (!this.proxy) {
      return undefined;
    }
    const next = await applyOp(this.proxy, op);
    if (next !== this.proxy) {
      this.proxy.release();
    }
    this.proxy = next;
    this.ops.push(op);
    return next;
  }

  async undo(): Promise<image.PixelMap | undefined> {
    if (this.ops.length === 0) {
      return this.proxy;
    }
    this.ops.pop();
    return this.render(this.ops);
  }

  async resetAll(): Promise<image.PixelMap | undefined> {
    this.ops = [];
    return this.render(this.ops);
  }

  /** 滤镜是"替换"而不是"叠加"：切滤镜要回到未滤镜状态重算。 */
  async setFilter(id: FilterId): Promise<image.PixelMap | undefined> {
    this.ops = this.ops.filter((op: EditOp) => op.kind !== 'filter');
    if (id !== 'original') {
      this.ops.push({ kind: 'filter', filter: id });
    }
    return this.render(this.ops);
  }

  async addBrightness(factor: number): Promise<image.PixelMap | undefined> {
    return this.commit({ kind: 'adjust', brightness: factor, saturation: 1, opacity: 1 });
  }

  async addWatermark(text: string): Promise<image.PixelMap | undefined> {
    return this.commit({
      kind: 'watermark',
      text: text,
      xRatio: 0.05,
      yRatio: 0.9,
      fontRatio: 0.035,
      color: '#FFFFFF',
      opacity: 0.9
    });
  }

  /** 导出：解原图 → 按清单重放 → JPEG。返回写好的文件路径。 */
  async export(targetPath: string, quality: number): Promise<string> {
    if (this.sourcePath.length === 0 || this.proxyWidth === 0) {
      throw new Error('session not loaded');
    }
    const source = image.createImageSource(this.sourcePath);
    let full: image.PixelMap | undefined = undefined;
    try {
      const info = await source.getImageInfo();
      full = await source.createPixelMap({
        editable: true,
        desiredSize: { width: info.size.width, height: info.size.height },
        desiredPixelFormat: image.PixelMapFormat.RGBA_8888
      });
    } finally {
      await source.release();
    }
    if (!full) {
      throw new Error('decode original failed');
    }

    let pm = full;
    try {
      if (this.orientation !== 1) {
        await normalizeOrientation(pm, this.orientation);
      }
      for (let i = 0; i < this.ops.length; i++) {
        const next = await applyOp(pm, this.ops[i]);
        if (next !== pm) {
          pm.release();
          pm = next;
        }
      }
      await encodeToJpeg(pm, targetPath, quality);
    } finally {
      pm.release();
    }
    Logger.info(TAG, `exported to ${targetPath}`);
    return targetPath;
  }

  private async render(ops: EditOp[]): Promise<image.PixelMap | undefined> {
    if (!this.baseline) {
      return undefined;
    }
    let pm = this.baseline.cloneSync();
    for (let i = 0; i < ops.length; i++) {
      const next = await applyOp(pm, ops[i]);
      if (next !== pm) {
        pm.release();
        pm = next;
      }
    }
    this.proxy?.release();
    this.proxy = pm;
    return pm;
  }

  release(): void {
    try {
      this.proxy?.release();
    } catch (error) {
      const err = error as BusinessError;
      Logger.warn(TAG, `release proxy failed: ${err.code}`);
    }
    try {
      this.baseline?.release();
    } catch (error) {
      const err = error as BusinessError;
      Logger.warn(TAG, `release baseline failed: ${err.code}`);
    }
    this.proxy = undefined;
    this.baseline = undefined;
    this.proxyWidth = 0;
    this.ops = [];
  }
}
