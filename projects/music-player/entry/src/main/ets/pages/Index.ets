// entry/src/main/ets/pages/Index.ets
import { AppRuntime } from '../common/AppRuntime';
import { Logger } from '../common/Logger';
import { MOCK_SONGS } from '../model/MockSongs';
import { Song } from '../model/Song';
import { PlayerService } from '../player/PlayerService';
import { PlayerStore } from '../player/PlayerStore';
import { MiniPlayerBar } from '../view/MiniPlayerBar';

const TAG = 'Index';

@Entry
@ComponentV2
struct Index {
  @Local store: PlayerStore = PlayerStore.shared;

  aboutToAppear(): void {
    const context = AppRuntime.getContext();
    if (!context) {
      Logger.error(TAG, 'ability context is not ready');
      return;
    }
    void PlayerService.shared.init(context, MOCK_SONGS);
  }

  @Builder
  private queueItem(song: Song, index: number) {
    Row() {
      Text(`${index + 1}`)
        .fontSize(13)
        .fontColor($r('app.color.text_secondary'))
        .width(24)

      Image(song.cover)
        .width(52)
        .height(52)
        .borderRadius(10)
        .objectFit(ImageFit.Cover)

      Column() {
        Text(song.title)
          .fontSize(16)
          .fontWeight(index === this.store.index ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(index === this.store.index ? $r('app.color.accent') : $r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(`${song.artist} · ${song.album}`)
          .fontSize(12)
          .fontColor($r('app.color.text_secondary'))
          .maxLines(1)
          .margin({ top: 3 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .margin({ left: 12 })

      if (index === this.store.index) {
        SymbolGlyph(this.store.isPlaying ? $r('sys.symbol.pause_round_triangle_fill')
          : $r('sys.symbol.play_round_triangle_fill'))
          .fontSize(24)
          .fontColor([$r('app.color.accent')])
      }
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 10, bottom: 10 })
    .borderRadius(14)
    .backgroundColor(index === this.store.index ? '#1E273B' : Color.Transparent)
    .onClick(() => {
      void PlayerService.shared.playAt(index);
    })
  }

  build() {
    Column() {
      Column() {
        Text('播放队列')
          .fontSize(28)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
        Text('AVPlayer · AVSession · 长时任务 · 歌词同步')
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))
          .margin({ top: 6 })
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')
      .padding({ top: 8, bottom: 16 })

      List({ space: 4 }) {
        ForEach(this.store.queue, (song: Song, index: number) => {
          ListItem() {
            this.queueItem(song, index)
          }
        }, (song: Song) => song.id)
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)

      if (this.store.status === 'error') {
        Text(this.store.message)
          .fontSize(12)
          .fontColor('#FF8A80')
          .width('100%')
          .padding({ top: 8, bottom: 8 })
      }

      if (this.store.queue.length > 0) {
        MiniPlayerBar()
          .margin({ top: 10 })
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: 16, right: 16, top: 24, bottom: 16 })
    .linearGradient({
      angle: 165,
      colors: [['#0B0F1A', 0.0], ['#131B2E', 1.0]]
    })
  }
}
