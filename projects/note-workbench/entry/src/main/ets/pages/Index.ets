// entry/src/main/ets/pages/Index.ets
import { Breakpoint } from '../model/Breakpoint';
import { WorkspaceStore, workspaceStore } from '../store/WorkspaceStore';
import { NoteListPane } from '../view/NoteListPane';
import { EditorPane } from '../view/EditorPane';

@Entry
@ComponentV2
struct Index {
  @Local store: WorkspaceStore = workspaceStore;

  build() {
    Column() {
      if (this.store.errorMessage.length > 0) {
        Row() {
          Text(this.store.errorMessage)
            .fontSize(13)
            .fontColor($r('app.color.danger'))
            .layoutWeight(1)
          Text('知道了')
            .fontSize(13)
            .fontColor($r('app.color.accent'))
            .onClick(() => {
              this.store.errorMessage = '';
            })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 8, bottom: 8 })
        .backgroundColor('#FDECEA')
      }

      if (this.store.breakpoint === Breakpoint.SM) {
        if (this.store.editorVisible && this.store.activeNoteId.length > 0) {
          EditorPane({
            noteId: this.store.activeNoteId,
            showBack: true
          })
            .layoutWeight(1)
        } else {
          NoteListPane()
            .layoutWeight(1)
        }
      } else {
        Row() {
          NoteListPane()
            .width(this.store.breakpoint === Breakpoint.MD ? 320 : 380)
          Divider()
            .vertical(true)
            .strokeWidth(1)
            .color($r('app.color.divider'))
          if (this.store.activeNoteId.length > 0) {
            EditorPane({
              noteId: this.store.activeNoteId,
              showBack: false
            })
              .layoutWeight(1)
          } else {
            Column() {
              Text('选择左侧笔记开始编辑')
                .fontSize(15)
                .fontColor($r('app.color.text_secondary'))
            }
            .layoutWeight(1)
            .justifyContent(FlexAlign.Center)
          }
        }
        .layoutWeight(1)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_background'))
  }
}
