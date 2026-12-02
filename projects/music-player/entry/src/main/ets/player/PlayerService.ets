// entry/src/main/ets/player/PlayerService.ets
import { common } from '@kit.AbilityKit';
import { audio } from '@kit.AudioKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { media } from '@kit.MediaKit';
import { Logger } from '../common/Logger';
import { openRawFd, readRawText } from '../common/MediaAssets';
import { nextPlayMode, PlayMode } from '../model/PlayMode';
import { AudioQuality, AudioSource, Song } from '../model/Song';
import { AvSessionAdapter } from './AvSessionAdapter';
import { findLyricIndex, LyricLine, parseLrc } from './LyricParser';
import { PlaybackHost } from './PlaybackHost';
import { PlayerStore } from './PlayerStore';

const TAG = 'PlayerService';

/**
 * 应用内唯一的播放编排层。
 * 页面只调这里；AVPlayer、队列、模式、焦点、后台任务都由它管。
 */
export class PlayerService implements PlaybackHost {
  static readonly shared: PlayerService = new PlayerService();

  readonly store: PlayerStore = PlayerStore.shared;
  context: common.UIAbilityContext | undefined = undefined;

  private player: media.AVPlayer | undefined = undefined;
  private session: AvSessionAdapter | undefined = undefined;
  private state: media.AVPlayerState = 'idle';
  private pendingPlay: boolean = false;
  private pendingSeekMs: number = -1;
  private playAfterSeek: boolean = false;
  private resumeAfterInterrupt: boolean = false;
  /** 只由用户操作改写：用来区分「系统打断」与「用户主动暂停」。 */
  private userPaused: boolean = true;
  private lyricCursor: number = 0;
  private lyricText: string = '';
  private initializing: boolean = false;
  private sessionSyncAt: number = 0;
  private seekingUntil: number = 0;

  private constructor() {
  }

  async init(context: common.UIAbilityContext, songs: Song[]): Promise<void> {
    if (this.initializing || this.player !== undefined) {
      return;
    }
    this.initializing = true;
    this.context = context;
    if (songs.length > 0) {
      this.store.queue = songs;
    }
    try {
      const player = await media.createAVPlayer();
      this.player = player;
      this.bindPlayerEvents(player);
      player.audioInterruptMode = audio.InterruptMode.SHARE_MODE;
      this.session = new AvSessionAdapter(context, this);
      await this.session.init();
      await this.open(0, false);
    } catch (error) {
      this.fail('初始化播放器失败', error as BusinessError);
    } finally {
      this.initializing = false;
    }
  }

  // --------------------------------------------------------------------------
  // 功能入口：页面与 AVSession 都从这里进来
  // --------------------------------------------------------------------------

  async toggle(): Promise<void> {
    if (this.store.isPlaying) {
      await this.pause();
    } else {
      await this.play();
    }
  }

  async play(): Promise<void> {
    const player = this.player;
    if (!player) {
      return;
    }
    if (this.state === 'idle' || this.state === 'error') {
      await this.open(this.store.index, true);
      return;
    }
    if (this.state === 'playing') {
      return;
    }
    if (this.state !== 'prepared' && this.state !== 'paused' && this.state !== 'completed') {
      // 用户点得比状态快：先记下意图，等 prepared 再补一次 play。
      this.pendingPlay = true;
      return;
    }
    try {
      if (this.state === 'completed') {
        await player.seek(0);
      }
      await player.play();
      this.userPaused = false;
      this.resumeAfterInterrupt = false;
    } catch (error) {
      this.fail('播放失败', error as BusinessError);
    }
  }

  async pause(): Promise<void> {
    this.pendingPlay = false;
    this.userPaused = true;
    const player = this.player;
    if (!player) {
      return;
    }
    if (this.state !== 'playing' && this.state !== 'prepared') {
      return;
    }
    try {
      await player.pause();
    } catch (error) {
      this.fail('暂停失败', error as BusinessError);
    }
  }

  async playAt(index: number): Promise<void> {
    if (index === this.store.index && this.state !== 'idle' && this.state !== 'error') {
      await this.play();
      return;
    }
    await this.open(index, true);
  }

  async playNext(): Promise<void> {
    await this.moveNext(false);
  }

  async playPrevious(): Promise<void> {
    const queue = this.store.queue;
    if (queue.length === 0) {
      return;
    }
    // 行业惯例：播放超过 3 秒，先回到本曲开头。
    if (this.store.positionMs > 3000) {
      await this.seek(0);
      return;
    }
    let previous = this.store.index - 1;
    if (previous < 0) {
      previous = queue.length - 1;
    }
    await this.open(previous, true);
  }

  async seek(positionMs: number): Promise<void> {
    const player = this.player;
    if (!player) {
      return;
    }
    const upperBound = this.store.durationMs > 0 ? this.store.durationMs : positionMs;
    const target = Math.max(0, Math.min(positionMs, upperBound));
    try {
      this.seekingUntil = Date.now() + 600;
      await player.seek(target);
      this.store.positionMs = target;
      this.lyricCursor = findLyricIndex(this.store.lyricLines, target);
      this.store.lyricIndex = this.lyricCursor;
      await this.session?.syncPosition(target);
    } catch (error) {
      this.fail('跳转失败', error as BusinessError);
    }
  }

  setMode(mode: PlayMode): void {
    this.store.mode = mode;
    void this.session?.syncState();
  }

  cycleMode(): PlayMode {
    const next = nextPlayMode(this.store.mode);
    this.setMode(next);
    return next;
  }

  /** 切音质：同一首歌换一个 rawfile，回到原位置后继续播。 */
  async setQuality(quality: AudioQuality): Promise<void> {
    if (quality === this.store.quality) {
      return;
    }
    const position = this.store.positionMs;
    const wasPlaying = this.store.isPlaying;
    this.store.quality = quality;
    await this.open(this.store.index, wasPlaying, position);
  }

  async release(): Promise<void> {
    await this.session?.release();
    this.session = undefined;
    const player = this.player;
    this.player = undefined;
    if (player) {
      try {
        player.off('stateChange');
        player.off('timeUpdate');
        player.off('seekDone');
        player.off('audioInterrupt');
        player.off('error');
        await player.release();
      } catch (error) {
        Logger.warn(TAG, `release player failed: ${JSON.stringify(error)}`);
      }
    }
    this.store.isPlaying = false;
    this.store.status = 'idle';
    this.userPaused = true;
    this.resumeAfterInterrupt = false;
  }

  // --------------------------------------------------------------------------
  // 资源加载与状态机
  // --------------------------------------------------------------------------

  private async open(index: number, autoPlay: boolean, seekMs: number = -1): Promise<void> {
    const song = this.store.queue[index];
    if (!song) {
      return;
    }
    this.store.status = 'loading';
    this.store.index = index;
    this.store.positionMs = seekMs > 0 ? seekMs : 0;
    this.store.durationMs = 0;
    this.store.lyricLines = [];
    this.store.lyricIndex = -1;
    this.lyricCursor = 0;
    this.pendingPlay = autoPlay;
    this.pendingSeekMs = seekMs;
    this.playAfterSeek = false;
    void this.session?.syncState(); // 切歌瞬间让播控进入 BUFFERING，而不是停在旧状态

    try {
      const player = await this.ensureIdlePlayer();
      if (!player) {
        this.fail('播放器未初始化', undefined);
        return;
      }
      const context = this.context;
      if (!context) {
        this.fail('缺少 UIAbilityContext', undefined);
        return;
      }
      const source: AudioSource = this.pickSource(song);
      const fd = await openRawFd(context, source.rawFile);
      player.fdSrc = { fd: fd.fd, offset: fd.offset, length: fd.length };

      // 歌词是可选能力：缺文件、编码错都不该阻断音频。
      try {
        this.lyricText = await readRawText(context, song.lyricFile);
        this.store.lyricLines = parseLrc(this.lyricText);
      } catch (lyricError) {
        this.lyricText = '';
        this.store.lyricLines = [];
        Logger.warn(TAG, `lyric load failed: ${JSON.stringify(lyricError)}`);
      }
      await this.session?.syncMetadata(song, this.lyricText);
      Logger.info(TAG, `load ${song.title} @${source.bitrateKbps}kbps`);
    } catch (error) {
      this.fail('加载音频失败', error as BusinessError);
    }
  }

  /** 播放器复用：能 reset 就 reset，状态不允许时重建实例。 */
  private async ensureIdlePlayer(): Promise<media.AVPlayer | undefined> {
    let player = this.player;
    if (!player) {
      return undefined;
    }
    if (player.state === 'idle') {
      return player;
    }
    try {
      if (player.state === 'playing' || player.state === 'paused' || player.state === 'prepared') {
        await player.stop();
      }
      await player.reset();
      return player;
    } catch (error) {
      Logger.warn(TAG, `reset failed, recreate player: ${JSON.stringify(error)}`);
      try {
        await player.release();
      } catch (releaseError) {
        Logger.warn(TAG, `release old player failed: ${JSON.stringify(releaseError)}`);
      }
      player = await media.createAVPlayer();
      this.bindPlayerEvents(player);
      player.audioInterruptMode = audio.InterruptMode.SHARE_MODE;
      this.player = player;
      return player;
    }
  }

  private bindPlayerEvents(player: media.AVPlayer): void {
    player.on('stateChange', (state: media.AVPlayerState) => {
      void this.onStateChange(state);
    });
    player.on('error', (error: BusinessError) => {
      this.fail('播放器错误', error);
    });
    player.on('timeUpdate', (time: number) => {
      this.onTimeUpdate(time);
    });
    player.on('seekDone', (time: number) => {
      this.onSeekDone(time);
    });
    player.on('audioInterrupt', (event: audio.InterruptEvent) => {
      this.onAudioInterrupt(event);
    });
    player.on('audioOutputDeviceChangeWithInfo', (info: audio.AudioStreamDeviceChangeInfo) => {
      if (info.changeReason === audio.AudioStreamDeviceChangeReason.REASON_OLD_DEVICE_UNAVAILABLE) {
        void this.pause();
      }
    });
  }

  private async onStateChange(state: media.AVPlayerState): Promise<void> {
    this.state = state;
    try {
      switch (state) {
        case 'initialized':
          await this.applyAudioRendererInfo();
          await this.player?.prepare();
          break;
        case 'prepared':
          this.store.durationMs = this.player?.duration ?? 0;
          this.store.status = 'ready';
          await this.session?.syncDuration(this.store.durationMs);
          await this.session?.syncState();
          await this.afterPrepared();
          break;
        case 'playing':
          this.store.isPlaying = true;
          this.store.status = 'playing';
          this.resumeAfterInterrupt = false;
          await this.session?.startBackground();
          await this.session?.syncState();
          break;
        case 'paused':
          this.store.isPlaying = false;
          this.store.status = 'paused';
          await this.session?.stopBackground();
          await this.session?.syncState();
          break;
        case 'completed':
          this.store.isPlaying = false;
          this.store.status = 'completed';
          this.store.positionMs = this.store.durationMs;
          await this.session?.stopBackground();
          await this.session?.syncState();
          await this.handleCompleted();
          break;
        case 'error':
          this.fail('播放器进入 error 状态', undefined);
          break;
        case 'released':
          this.store.status = 'idle';
          break;
        default:
          break;
      }
    } catch (error) {
      this.fail(`处理状态 ${state} 失败`, error as BusinessError);
    }
  }

  private async applyAudioRendererInfo(): Promise<void> {
    const player = this.player;
    if (!player) {
      return;
    }
    player.audioRendererInfo = {
      usage: audio.StreamUsage.STREAM_USAGE_MUSIC,
      rendererFlags: 0
    };
  }

  private async afterPrepared(): Promise<void> {
    const player = this.player;
    if (!player) {
      return;
    }
    if (this.pendingSeekMs >= 0) {
      const target = this.pendingSeekMs;
      this.pendingSeekMs = -1;
      this.playAfterSeek = this.pendingPlay;
      this.pendingPlay = false;
      await player.seek(target);
      return;
    }
    if (this.pendingPlay) {
      this.pendingPlay = false;
      this.userPaused = false;
      this.resumeAfterInterrupt = false;
      await player.play();
    }
  }

  private onSeekDone(time: number): void {
    this.store.positionMs = time;
    this.lyricCursor = findLyricIndex(this.store.lyricLines, time);
    this.store.lyricIndex = this.lyricCursor;
    void this.session?.syncPosition(time);
    if (this.playAfterSeek) {
      this.playAfterSeek = false;
      void this.play();
    }
  }

  private onTimeUpdate(time: number): void {
    if (Date.now() < this.seekingUntil) {
      return;
    }
    this.store.positionMs = time;
    this.updateLyricCursor(time);
    const now = Date.now();
    if (now - this.sessionSyncAt >= 1000) {
      this.sessionSyncAt = now;
      void this.session?.syncPosition(time);
    }
  }

  // --------------------------------------------------------------------------
  // 队列、模式、完成事件
  // --------------------------------------------------------------------------

  private async moveNext(auto: boolean): Promise<void> {
    const queue = this.store.queue;
    if (queue.length === 0) {
      return;
    }
    if (this.store.mode === PlayMode.SINGLE && auto) {
      await this.seek(0);
      await this.play();
      return;
    }
    let next = this.store.index + 1;
    if (this.store.mode === PlayMode.SHUFFLE) {
      next = this.randomIndex();
    } else if (next >= queue.length) {
      if (this.store.mode === PlayMode.LIST_LOOP) {
        next = 0;
      } else if (this.store.mode === PlayMode.ORDER && auto) {
        this.store.status = 'completed';
        await this.session?.syncState();
        return;
      } else {
        next = 0;
      }
    }
    await this.open(next, true);
  }

  private async handleCompleted(): Promise<void> {
    if (this.store.mode === PlayMode.SINGLE) {
      await this.seek(0);
      await this.play();
      return;
    }
    await this.moveNext(true);
  }

  private randomIndex(): number {
    const length = this.store.queue.length;
    if (length <= 1) {
      return 0;
    }
    let next = this.store.index;
    while (next === this.store.index) {
      next = Math.floor(Math.random() * length);
    }
    return next;
  }

  private pickSource(song: Song): AudioSource {
    let picked = song.sources[0];
    for (const source of song.sources) {
      if (source.quality === this.store.quality) {
        picked = source;
      }
    }
    return picked;
  }

  private updateLyricCursor(timeMs: number): void {
    const lines: LyricLine[] = this.store.lyricLines;
    if (lines.length === 0) {
      return;
    }
    let cursor = this.lyricCursor;
    if (cursor < 0) {
      cursor = 0;
    }
    while (cursor + 1 < lines.length && lines[cursor + 1].timeMs <= timeMs) {
      cursor++;
    }
    while (cursor > 0 && lines[cursor].timeMs > timeMs) {
      cursor--;
    }
    this.lyricCursor = cursor;
    if (this.store.lyricIndex !== cursor) {
      this.store.lyricIndex = cursor;
    }
  }

  // --------------------------------------------------------------------------
  // 音频焦点
  // --------------------------------------------------------------------------

  private onAudioInterrupt(event: audio.InterruptEvent): void {
    if (event.forceType === audio.InterruptForceType.INTERRUPT_FORCE) {
      switch (event.hintType) {
        case audio.InterruptHint.INTERRUPT_HINT_PAUSE:
          this.resumeAfterInterrupt = !this.userPaused;
          void this.pauseForInterrupt();
          break;
        case audio.InterruptHint.INTERRUPT_HINT_STOP:
          // STOP 是彻底失去焦点，不会有 RESUME，不要留下自动恢复的标记。
          this.resumeAfterInterrupt = false;
          void this.pauseForInterrupt();
          break;
        default:
          // DUCK / UNDUCK 由系统直接调音量，应用不抢着改状态。
          break;
      }
      return;
    }
    if (event.forceType === audio.InterruptForceType.INTERRUPT_SHARE &&
      event.hintType === audio.InterruptHint.INTERRUPT_HINT_RESUME &&
      this.resumeAfterInterrupt && !this.userPaused) {
      this.resumeAfterInterrupt = false;
      void this.play();
    }
  }

  private async pauseForInterrupt(): Promise<void> {
    try {
      await this.player?.pause();
    } catch (error) {
      Logger.warn(TAG, `pause on interrupt failed: ${JSON.stringify(error)}`);
    }
    // 系统可能已经替我们暂停，收尾状态仍要手动对齐一次。
    this.store.isPlaying = false;
    this.store.status = 'paused';
    await this.session?.stopBackground();
    await this.session?.syncState();
  }

  private fail(message: string, error: BusinessError | undefined): void {
    const detail = error ? `code=${error.code}, message=${error.message}` : '';
    Logger.error(TAG, detail ? `${message}: ${detail}` : message);
    this.store.message = detail ? `${message}（${detail}）` : message;
    this.store.status = 'error';
    this.store.isPlaying = false;
    void this.session?.stopBackground();
    void this.session?.syncState();
  }
}
