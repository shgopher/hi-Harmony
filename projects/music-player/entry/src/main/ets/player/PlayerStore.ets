// entry/src/main/ets/player/PlayerStore.ets
import { AudioQuality, Song } from '../model/Song';
import { PlayMode } from '../model/PlayMode';
import { LyricLine } from './LyricParser';

export type PlayerStatus = 'idle' | 'loading' | 'ready' | 'playing' | 'paused' | 'completed' | 'error';

/**
 * UI 唯一的数据源。
 * 用 @ObservedV2 + @Trace 做属性级观测：任何页面直接读 store.xxx 即可，
 * 不需要 AppStorage、也不需要把状态复制到每个组件里。
 */
@ObservedV2
export class PlayerStore {
  static readonly shared: PlayerStore = new PlayerStore();

  @Trace status: PlayerStatus = 'idle';
  @Trace isPlaying: boolean = false;
  @Trace queue: Song[] = [];
  @Trace index: number = 0;
  @Trace positionMs: number = 0;
  @Trace durationMs: number = 0;
  @Trace mode: PlayMode = PlayMode.ORDER;
  @Trace quality: AudioQuality = AudioQuality.STANDARD;
  @Trace lyricLines: LyricLine[] = [];
  @Trace lyricIndex: number = -1;
  @Trace message: string = '';

  current(): Song | undefined {
    return this.queue[this.index];
  }
}
