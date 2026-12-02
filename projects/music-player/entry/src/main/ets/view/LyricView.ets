// entry/src/main/ets/view/LyricView.ets
import { LyricLine } from '../player/LyricParser';
import { PlayerStore } from '../player/PlayerStore';

/** 歌词同步只做两件事：高亮当前行 + 把当前行滚到中间。 */
@ComponentV2
export struct LyricView {
  @Local store: PlayerStore = PlayerStore.shared;
  private scroller: Scroller = new Scroller();

  @Monitor('store.lyricIndex')
  onLyricIndexChange(): void {
    const index = this.store.lyricIndex;
    if (index >= 0) {
      this.scroller.scrollToIndex(index, true, ScrollAlign.CENTER);
    }
  }

  build() {
    Column() {
      if (this.store.lyricLines.length === 0) {
        Text('暂无歌词')
          .fontSize(14)
          .fontColor($r('app.color.text_secondary'))
          .layoutWeight(1)
      } else {
        List({ scroller: this.scroller, space: 18 }) {
          ForEach(this.store.lyricLines, (line: LyricLine, index: number) => {
            ListItem() {
              Text(line.text)
                .width('100%')
                .textAlign(TextAlign.Center)
                .fontSize(index === this.store.lyricIndex ? 20 : 15)
                .fontWeight(index === this.store.lyricIndex ? FontWeight.Medium : FontWeight.Normal)
                .fontColor(index === this.store.lyricIndex ? $r('app.color.accent')
                  : $r('app.color.text_secondary'))
            }
            .width('100%')
          }, (line: LyricLine, index: number) => `${line.timeMs}_${index}`)
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
    }
    .width('100%')
    .layoutWeight(1)
  }
}
