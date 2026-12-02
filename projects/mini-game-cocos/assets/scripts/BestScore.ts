// assets/scripts/BestScore.ts
import { sys } from 'cc';

const KEY = 'mini_game_best';

/** 一个整数不值得上数据库：localStorage 足够，读写失败静默 */
export class BestScore {
  static load(): number {
    try {
      const raw = sys.localStorage.getItem(KEY);
      const value = raw === null ? 0 : parseInt(raw, 10);
      return isNaN(value) ? 0 : value;
    } catch (e) {
      return 0;
    }
  }

  static save(score: number): void {
    try {
      sys.localStorage.setItem(KEY, String(score));
    } catch (e) {
      // 存档失败不能打断游戏
    }
  }
}
