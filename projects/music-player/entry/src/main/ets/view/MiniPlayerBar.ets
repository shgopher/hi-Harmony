// entry/src/main/ets/view/MiniPlayerBar.ets
import { router } from '@kit.ArkUI';
import { PlayerService } from '../player/PlayerService';
import { PlayerStore } from '../player/PlayerStore';

// 演示工程用 router 保持页面简单；生产建议 Navigation + NavPathStack（见 3.7）。

/** 列表页底部的迷你播放条：只读状态 + 发命令，不持有播放器。 */
@ComponentV2
export struct MiniPlayerBar {
  @Local store: PlayerStore = PlayerStore.shared;

  private cover(): Resource {
    return this.store.current()?.cover ?? $r('app.media.cover_01');
  }

  private title(): string {
    return this.store.current()?.title ?? '未选择歌曲';
  }

  private artist(): string {
    return this.store.current()?.artist ?? '';
  }

  build() {
    Column() {
      Progress({
        value: this.store.positionMs,
        total: this.store.durationMs > 0 ? this.store.durationMs : 1,
        type: ProgressType.Linear
      })
        .width('100%')
        .height(2)
        .color($r('app.color.accent'))
        .backgroundColor('#22FFFFFF')

      Row() {
        Row() {
          Image(this.cover())
            .width(44)
            .height(44)
            .borderRadius(10)
            .objectFit(ImageFit.Cover)

          Column() {
            Text(this.title())
              .fontSize(15)
              .fontColor($r('app.color.text_primary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(this.artist())
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
              .maxLines(1)
              .margin({ top: 2 })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          .margin({ left: 10 })
        }
        .layoutWeight(1)
        .onClick(() => {
          void router.pushUrl({ url: 'pages/PlayerPage' });
        })

        SymbolGlyph(this.store.isPlaying ? $r('sys.symbol.pause_round_triangle_fill')
          : $r('sys.symbol.play_round_triangle_fill'))
          .fontSize(36)
          .fontColor([$r('app.color.text_primary')])
          .onClick(() => {
            void PlayerService.shared.toggle();
          })
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 8, bottom: 8 })
    }
    .width('100%')
    .backgroundColor('#CC151B2B')
    .borderRadius(16)
    .clip(true)
  }
}
