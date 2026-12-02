// entry/src/main/ets/game/BestScore.ets
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const TAG: string = 'MiniGameBest';
const STORE_NAME: string = 'mini_game_store';
const KEY_BEST: string = 'best_score';

// 只存一个整数，用 Preferences 足够；换成 RDB 反而多一层 I/O
export class BestScoreStore {
  private store: preferences.Preferences | null = null;

  async init(context: common.Context): Promise<number> {
    try {
      this.store = await preferences.getPreferences(context, STORE_NAME);
      const value: preferences.ValueType = await this.store.get(KEY_BEST, 0);
      return value as number;
    } catch (err) {
      const e = err as BusinessError;
      hilog.warn(0x0000, TAG, `init failed: ${e.code} ${e.message}`);
      return 0;
    }
  }

  async save(score: number): Promise<void> {
    if (this.store === null) {
      return;
    }
    try {
      await this.store.put(KEY_BEST, score);
      await this.store.flush();
    } catch (err) {
      const e = err as BusinessError;
      hilog.warn(0x0000, TAG, `save failed: ${e.code} ${e.message}`);
    }
  }
}
