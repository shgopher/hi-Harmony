// entry/src/main/ets/player/PlaybackHost.ets
import { common } from '@kit.AbilityKit';
import { PlayMode } from '../model/PlayMode';
import { PlayerStore } from './PlayerStore';

/**
 * AVSession 适配器只依赖这个接口，不直接 import PlayerService，
 * 避免“播放器 ↔ 播控”循环依赖。
 */
export interface PlaybackHost {
  readonly store: PlayerStore;
  readonly context: common.UIAbilityContext | undefined;

  play(): Promise<void>;

  pause(): Promise<void>;

  playNext(): Promise<void>;

  playPrevious(): Promise<void>;

  seek(positionMs: number): Promise<void>;

  setMode(mode: PlayMode): void;
}
