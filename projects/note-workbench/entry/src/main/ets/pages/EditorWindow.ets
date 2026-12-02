// entry/src/main/ets/pages/EditorWindow.ets
import { WorkspaceStore, workspaceStore } from '../store/WorkspaceStore';
import { EditorPane } from '../view/EditorPane';

// PC/2in1 的独立编辑子窗页面。它和主窗共享同一个 Store，但断点独立计算。
@Entry
@ComponentV2
struct EditorWindow {
  @Local store: WorkspaceStore = workspaceStore;

  build() {
    Column() {
      if (this.store.activeNoteId.length > 0) {
        EditorPane({
          noteId: this.store.activeNoteId,
          showBack: false
        })
          .layoutWeight(1)
      } else {
        Text('没有打开的笔记')
          .fontSize(14)
          .fontColor($r('app.color.text_secondary'))
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.pane_background'))

  }
}
