// entry/src/main/ets/editor/EditorBridge.ets
import { DocRun } from '../model/DocRun';

// 编辑器在视图层，接续/切换笔记发生在 Ability 或 Store 层。
// 用一个小注册表把「当前编辑器内容」暴露出去，避免把 RichEditorController 传出视图层。
// 主窗与独立子窗会各注册一次，取最后注册的那个（即用户正在操作的那个窗）。
export type SnapshotProvider = () => DocRun[];

const providers: SnapshotProvider[] = [];

export function registerSnapshotProvider(fn: SnapshotProvider): void {
  const index: number = providers.indexOf(fn);
  if (index >= 0) {
    providers.splice(index, 1);
  }
  providers.push(fn);
}

export function unregisterSnapshotProvider(fn: SnapshotProvider): void {
  const index: number = providers.indexOf(fn);
  if (index >= 0) {
    providers.splice(index, 1);
  }
}

export function snapshotRuns(): DocRun[] | undefined {
  if (providers.length === 0) {
    return undefined;
  }
  return providers[providers.length - 1]();
}
