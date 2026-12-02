// entry/src/main/ets/game/Sfx.ets
import { media } from '@kit.MediaKit';
import { audio } from '@kit.AudioKit';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const TAG: string = 'MiniGameSfx';
const MAX_STREAMS: number = 8;

// 短音走 SoundPool：低延迟、可混音；不要用 AVPlayer 放“叮”的一声
class SfxClip {
  readonly path: string;
  soundId: number = -1;
  loaded: boolean = false;

  constructor(path: string) {
    this.path = path;
  }
}

export class Sfx {
  private pool: media.SoundPool | null = null;
  private clips: SfxClip[] = [
    new SfxClip('sfx/paddle.wav'),
    new SfxClip('sfx/brick.wav'),
    new SfxClip('sfx/lose.wav'),
    new SfxClip('sfx/level.wav'),
    new SfxClip('sfx/win.wav')
  ];
  private enabled: boolean = true;

  async init(context: common.Context): Promise<void> {
    try {
      const info: audio.AudioRendererInfo = {
        // SoundPool 只接受 UNKNOWN / MUSIC / MOVIE / AUDIOBOOK；游戏短音用 MUSIC + 低时延通路
        usage: audio.StreamUsage.STREAM_USAGE_MUSIC,
        rendererFlags: 1
      };
      this.pool = await media.createSoundPool(MAX_STREAMS, info);
      this.pool.on('error', (err: BusinessError) => {
        hilog.error(0x0000, TAG, `soundPool error: ${err.code} ${err.message}`);
      });
      for (let i = 0; i < this.clips.length; i++) {
        const clip: SfxClip = this.clips[i];
        const fd = await context.resourceManager.getRawFd(clip.path);
        clip.soundId = await this.pool.load(fd.fd, fd.offset, fd.length);
        clip.loaded = true;
        context.resourceManager.closeRawFdSync(clip.path);
      }
    } catch (err) {
      const e = err as BusinessError;
      hilog.error(0x0000, TAG, `init failed: ${e.code} ${e.message}`);
      this.pool = null;
    }
  }

  setEnabled(enabled: boolean): void {
    this.enabled = enabled;
  }

  // 每个音效都是“有就播，没有就静默”：音频不可用不能影响玩法
  play(kind: number): void {
    if (!this.enabled || this.pool === null) {
      return;
    }
    const index: number = kind - 1;
    if (index < 0 || index >= this.clips.length) {
      return;
    }
    const clip: SfxClip = this.clips[index];
    if (!clip.loaded || clip.soundId < 0) {
      return;
    }
    this.pool.play(clip.soundId).catch((err: BusinessError) => {
      hilog.warn(0x0000, TAG, `play failed: ${err.code}`);
    });
  }

  async release(): Promise<void> {
    if (this.pool === null) {
      return;
    }
    try {
      for (let i = 0; i < this.clips.length; i++) {
        const clip: SfxClip = this.clips[i];
        if (clip.loaded) {
          await this.pool.unload(clip.soundId);
          clip.loaded = false;
        }
      }
      this.pool.off('error');
      await this.pool.release();
    } catch (err) {
      const e = err as BusinessError;
      hilog.warn(0x0000, TAG, `release failed: ${e.code} ${e.message}`);
    }
    this.pool = null;
  }
}
