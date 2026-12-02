// assets/scripts/SfxPlayer.ts
import { _decorator, AudioClip, AudioSource, Component } from 'cc';
import { SfxFlag } from './core/GameConfig';

const { ccclass, property } = _decorator;

/** 与 ArkTS 版 SoundPool 对应：短音、可叠、失败静默 */
@ccclass('SfxPlayer')
export class SfxPlayer extends Component {
  @property([AudioClip])
  clips: AudioClip[] = [];

  private source: AudioSource | null = null;

  onLoad(): void {
    this.source = this.getComponent(AudioSource) ?? this.addComponent(AudioSource);
    if (this.source) {
      this.source.playOnAwake = false;
    }
  }

  play(kind: SfxFlag): void {
    if (!this.source) {
      return;
    }
    const index = kind - 1;
    if (index < 0 || index >= this.clips.length) {
      return;
    }
    const clip = this.clips[index];
    if (!clip) {
      return;
    }
    this.source.playOneShot(clip, 1);
  }
}
