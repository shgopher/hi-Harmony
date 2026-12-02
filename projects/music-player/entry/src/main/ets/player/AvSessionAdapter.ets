// entry/src/main/ets/player/AvSessionAdapter.ets
import { common, wantAgent } from '@kit.AbilityKit';
import { avSession } from '@kit.AVSessionKit';
import { image } from '@kit.ImageKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '../common/Logger';
import { loadCover } from '../common/MediaAssets';
import { PlayMode } from '../model/PlayMode';
import { Song } from '../model/Song';
import { BackgroundTask } from './BackgroundTask';
import { PlaybackHost } from './PlaybackHost';

const TAG = 'AvSessionAdapter';

/**
 * 把“应用内播放器”翻译成“系统播控中心看得懂的状态”。
 * 负责三件事：元数据、控制命令、播放状态；不持有播放器实例。
 */
export class AvSessionAdapter {
  private context: common.UIAbilityContext;
  private host: PlaybackHost;
  private session: avSession.AVSession | undefined = undefined;
  private background: BackgroundTask = new BackgroundTask();
  private metadata: avSession.AVMetadata | undefined = undefined;
  /** 按歌曲缓存封面 PixelMap：切歌只换引用，不重复解码。演示队列只有 3 首；大歌单应换 LRU。 */
  private coverCache: Map<string, image.PixelMap> = new Map();

  constructor(context: common.UIAbilityContext, host: PlaybackHost) {
    this.context = context;
    this.host = host;
  }

  async init(): Promise<void> {
    try {
      this.session = await avSession.createAVSession(this.context, 'music_player_demo', 'audio');
      await this.setLaunchAbility();
      // 官方要求：先注册应用支持的控制命令，再激活 Session。
      this.registerCommands();
      await this.session.activate();
      Logger.info(TAG, `session activated: ${this.session.sessionId}`);
    } catch (error) {
      const err = error as BusinessError;
      Logger.error(TAG, `createAVSession failed: code=${err.code}, message=${err.message}`);
    }
  }

  private async setLaunchAbility(): Promise<void> {
    if (!this.session) {
      return;
    }
    const info: wantAgent.WantAgentInfo = {
      wants: [
        {
          bundleName: this.context.abilityInfo.bundleName,
          abilityName: this.context.abilityInfo.name
        }
      ],
      actionType: wantAgent.OperationType.START_ABILITIES,
      requestCode: 0,
      actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
    };
    try {
      const agent = await wantAgent.getWantAgent(info);
      await this.session.setLaunchAbility(agent);
    } catch (error) {
      const err = error as BusinessError;
      Logger.error(TAG, `setLaunchAbility failed: code=${err.code}, message=${err.message}`);
    }
  }

  private registerCommands(): void {
    const session = this.session;
    if (!session) {
      return;
    }
    try {
      session.on('play', () => {
        void this.host.play();
      });
      session.on('pause', () => {
        void this.host.pause();
      });
      session.on('stop', () => {
        void this.host.pause();
      });
      session.on('playNext', () => {
        void this.host.playNext();
      });
      session.on('playPrevious', () => {
        void this.host.playPrevious();
      });
      session.on('seek', (time: number) => {
        void this.host.seek(time);
      });
      session.on('setLoopMode', (loopMode: avSession.LoopMode) => {
        this.host.setMode(fromSessionLoopMode(loopMode));
      });
    } catch (error) {
      const err = error as BusinessError;
      Logger.error(TAG, `registerCommands failed: code=${err.code}, message=${err.message}`);
    }
  }

  private async resolveCover(song: Song): Promise<image.PixelMap | undefined> {
    const cached = this.coverCache.get(song.id);
    if (cached) {
      return cached;
    }
    const cover = await loadCover(this.context, song.cover);
    if (cover) {
      this.coverCache.set(song.id, cover);
    }
    return cover;
  }

  /** 切歌时调用：标题、歌手、封面、歌词、时长一起换。 */
  async syncMetadata(song: Song, lyricText: string): Promise<void> {
    const session = this.session;
    if (!session) {
      return;
    }
    try {
      const nextCover = await this.resolveCover(song);
      const metadata: avSession.AVMetadata = {
        assetId: song.id,
        title: song.title,
        artist: song.artist,
        album: song.album,
        duration: this.host.store.durationMs,
        // 歌词上限 40960 字节，按 UTF-8 字节数截断；只支持 LRC。
        lyric: truncateLyric(lyricText)
      };
      if (nextCover) {
        metadata.mediaImage = nextCover;
      }
      this.metadata = metadata;
      await session.setAVMetadata(metadata);
    } catch (error) {
      const err = error as BusinessError;
      Logger.error(TAG, `setAVMetadata failed: code=${err.code}, message=${err.message}`);
    }
  }

  /** prepare 完成后才能拿到真实时长，补一次元数据。 */
  async syncDuration(durationMs: number): Promise<void> {
    const session = this.session;
    const metadata = this.metadata;
    if (!session || !metadata) {
      return;
    }
    metadata.duration = durationMs;
    try {
      await session.setAVMetadata(metadata);
    } catch (error) {
      const err = error as BusinessError;
      Logger.error(TAG, `syncDuration failed: code=${err.code}, message=${err.message}`);
    }
  }

  /** 播放/暂停/完成/错误都要同步，播控中心只认这里上报的状态。 */
  async syncState(): Promise<void> {
    const session = this.session;
    if (!session) {
      return;
    }
    const store = this.host.store;
    const playbackState: avSession.AVPlaybackState = {
      state: toSessionPlaybackState(store.status),
      position: {
        elapsedTime: store.positionMs,
        updateTime: Date.now()
      },
      speed: 1.0,
      duration: store.durationMs,
      loopMode: toSessionLoopMode(store.mode)
    };
    try {
      await session.setAVPlaybackState(playbackState);
    } catch (error) {
      const err = error as BusinessError;
      Logger.error(TAG, `setAVPlaybackState failed: code=${err.code}, message=${err.message}`);
    }
  }

  /** 进度每秒最多同步一次，避免 timeUpdate 把跨进程调用打爆。 */
  async syncPosition(positionMs: number): Promise<void> {
    const session = this.session;
    if (!session) {
      return;
    }
    try {
      await session.setAVPlaybackState({
        duration: this.host.store.durationMs,
        position: {
          elapsedTime: positionMs,
          updateTime: Date.now()
        }
      });
    } catch (error) {
      const err = error as BusinessError;
      Logger.error(TAG, `syncPosition failed: code=${err.code}, message=${err.message}`);
    }
  }

  async startBackground(): Promise<void> {
    await this.background.start(this.context);
  }

  async stopBackground(): Promise<void> {
    await this.background.stop(this.context);
  }

  async release(): Promise<void> {
    await this.stopBackground();
    this.coverCache.forEach((pixelMap: image.PixelMap) => {
      void pixelMap.release();
    });
    this.coverCache.clear();
    const session = this.session;
    this.session = undefined;
    if (!session) {
      return;
    }
    try {
      await session.deactivate();
      await session.destroy();
    } catch (error) {
      const err = error as BusinessError;
      Logger.error(TAG, `release session failed: code=${err.code}, message=${err.message}`);
    }
  }
}

function toSessionLoopMode(mode: PlayMode): avSession.LoopMode {
  switch (mode) {
    case PlayMode.SINGLE:
      return avSession.LoopMode.LOOP_MODE_SINGLE;
    case PlayMode.SHUFFLE:
      return avSession.LoopMode.LOOP_MODE_SHUFFLE;
    case PlayMode.LIST_LOOP:
      return avSession.LoopMode.LOOP_MODE_LIST;
    default:
      return avSession.LoopMode.LOOP_MODE_SEQUENCE;
  }
}

function fromSessionLoopMode(mode: avSession.LoopMode): PlayMode {
  switch (mode) {
    case avSession.LoopMode.LOOP_MODE_SINGLE:
      return PlayMode.SINGLE;
    case avSession.LoopMode.LOOP_MODE_SHUFFLE:
      return PlayMode.SHUFFLE;
    case avSession.LoopMode.LOOP_MODE_LIST:
      return PlayMode.LIST_LOOP;
    default:
      return PlayMode.ORDER;
  }
}

function toSessionPlaybackState(status: string): avSession.PlaybackState {
  switch (status) {
    case 'playing':
      return avSession.PlaybackState.PLAYBACK_STATE_PLAY;
    case 'paused':
    case 'ready':
      return avSession.PlaybackState.PLAYBACK_STATE_PAUSE;
    case 'completed':
      return avSession.PlaybackState.PLAYBACK_STATE_COMPLETED;
    case 'error':
      return avSession.PlaybackState.PLAYBACK_STATE_ERROR;
    case 'loading':
      return avSession.PlaybackState.PLAYBACK_STATE_BUFFERING;
    default:
      return avSession.PlaybackState.PLAYBACK_STATE_IDLE;
  }
}

/** AVSession 的 lyric 字段限 40960 字节，中文一个字 3 字节，不能按字符数截。 */
function truncateLyric(text: string): string {
  const LIMIT = 40000;
  let bytes = 0;
  let end = 0;
  for (let i = 0; i < text.length; i++) {
    const code = text.charCodeAt(i);
    const size = code <= 0x7F ? 1 : (code <= 0x7FF ? 2 : 3);
    if (bytes + size > LIMIT) {
      break;
    }
    bytes += size;
    end = i + 1;
  }
  return text.substring(0, end);
}
