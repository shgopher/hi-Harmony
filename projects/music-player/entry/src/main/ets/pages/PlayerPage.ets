// entry/src/main/ets/pages/PlayerPage.ets
import { router } from '@kit.ArkUI';
import { formatTime } from '../common/Formatters';
import { AudioQuality } from '../model/Song';
import { playModeLabel, PlayMode } from '../model/PlayMode';
import { PlayerService } from '../player/PlayerService';
import { PlayerStore } from '../player/PlayerStore';
import { LyricView } from '../view/LyricView';

// 演示工程用 router；生产建议 Navigation + NavPathStack（见 3.7）。

@Entry
@ComponentV2
struct PlayerPage {
  @Local store: PlayerStore = PlayerStore.shared;
  @Local dragging: boolean = false;
  @Local dragPositionMs: number = 0;

  private cover(): Resource {
    return this.store.current()?.cover ?? $r('app.media.cover_01');
  }

  private sliderMax(): number {
    return this.store.durationMs > 0 ? this.store.durationMs : 1;
  }

  private modeSymbol(): Resource {
    switch (this.store.mode) {
      case PlayMode.SINGLE:
        return $r('sys.symbol.repeat_1');
      case PlayMode.SHUFFLE:
        return $r('sys.symbol.shuffle');
      default:
        return $r('sys.symbol.repeat');
    }
  }

  build() {
    Column() {
      Row() {
        SymbolGlyph($r('sys.symbol.chevron_left'))
          .fontSize(26)
          .fontColor([$r('app.color.text_primary')])
          .onClick(() => {
            router.back();
          })

        Column() {
          Text('正在播放')
            .fontSize(12)
            .fontColor($r('app.color.text_secondary'))
          Text(this.store.current()?.album ?? 'Deep Water')
            .fontSize(14)
            .fontColor($r('app.color.text_primary'))
            .margin({ top: 2 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Center)

        Text(this.store.quality === AudioQuality.HD ? '高清 128k' : '标准 64k')
          .fontSize(12)
          .fontColor($r('app.color.accent'))
          .padding({ left: 10, right: 10, top: 6, bottom: 6 })
          .borderRadius(12)
          .backgroundColor('#1F5BC0BE')
          .onClick(() => {
            const next = this.store.quality === AudioQuality.HD ? AudioQuality.STANDARD : AudioQuality.HD;
            void PlayerService.shared.setQuality(next);
          })
      }
      .width('100%')
      .padding({ top: 8 })

      Image(this.cover())
        .width(250)
        .height(250)
        .borderRadius(22)
        .objectFit(ImageFit.Cover)
        .margin({ top: 24 })
        .shadow({ radius: 30, color: '#66000000', offsetY: 18 })

      Text(this.store.current()?.title ?? '未选择歌曲')
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))
        .margin({ top: 20 })
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })

      Text(this.store.current()?.artist ?? '')
        .fontSize(13)
        .fontColor($r('app.color.text_secondary'))
        .margin({ top: 6 })

      LyricView()
        .margin({ top: 12, bottom: 4 })

      Row() {
        Text(formatTime(this.dragging ? this.dragPositionMs : this.store.positionMs))
          .fontSize(11)
          .fontColor($r('app.color.text_secondary'))
        Slider({
          value: this.dragging ? this.dragPositionMs : Math.min(this.store.positionMs, this.sliderMax()),
          min: 0,
          max: this.sliderMax(),
          step: 1
        })
          .trackThickness(3)
          .blockSize({ width: 14, height: 14 })
          .selectedColor($r('app.color.accent'))
          .trackColor('#33FFFFFF')
          .blockColor($r('app.color.text_primary'))
          .layoutWeight(1)
          .margin({ left: 8, right: 8 })
          .onChange((value: number, mode: SliderChangeMode) => {
            if (mode === SliderChangeMode.Begin || mode === SliderChangeMode.Moving) {
              this.dragging = true;
              this.dragPositionMs = value;
            } else if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
              this.dragging = false;
              this.dragPositionMs = value;
              void PlayerService.shared.seek(value);
            }
          })
        Text(formatTime(this.store.durationMs))
          .fontSize(11)
          .fontColor($r('app.color.text_secondary'))
      }
      .width('100%')

      Row() {
        Row() {
          SymbolGlyph(this.modeSymbol())
            .fontSize(18)
            .fontColor([$r('app.color.text_secondary')])
          Text(playModeLabel(this.store.mode))
            .fontSize(11)
            .fontColor($r('app.color.text_secondary'))
            .margin({ left: 4 })
        }
        .onClick(() => {
          PlayerService.shared.cycleMode();
        })

        Blank()

        SymbolGlyph($r('sys.symbol.backward_end_fill'))
          .fontSize(34)
          .fontColor([$r('app.color.text_primary')])
          .onClick(() => {
            void PlayerService.shared.playPrevious();
          })

        SymbolGlyph(this.store.isPlaying ? $r('sys.symbol.pause_round_triangle_fill')
          : $r('sys.symbol.play_round_triangle_fill'))
          .fontSize(56)
          .fontColor([$r('app.color.text_primary')])
          .margin({ left: 22, right: 22 })
          .onClick(() => {
            void PlayerService.shared.toggle();
          })

        SymbolGlyph($r('sys.symbol.forward_end_fill'))
          .fontSize(34)
          .fontColor([$r('app.color.text_primary')])
          .onClick(() => {
            void PlayerService.shared.playNext();
          })

        Blank()

        Text('歌词')
          .fontSize(11)
          .fontColor($r('app.color.text_secondary'))
      }
      .width('100%')
      .padding({ top: 10, bottom: 8 })

      if (this.store.status === 'error') {
        Text(this.store.message)
          .fontSize(12)
          .fontColor('#FF8A80')
          .maxLines(2)
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20, top: 16, bottom: 18 })
    .linearGradient({
      angle: 160,
      colors: [['#101625', 0.0], ['#0B0F1A', 0.55], ['#0B0F1A', 1.0]]
    })
  }
}
