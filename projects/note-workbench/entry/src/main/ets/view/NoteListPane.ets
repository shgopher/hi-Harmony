// entry/src/main/ets/view/NoteListPane.ets
import { unifiedDataChannel } from '@kit.ArkData';
import { KeyCode } from '@kit.InputKit';
import { NoteSummary } from '../model/Note';
import { formatRelative } from '../common/Time';
import { WorkspaceStore, workspaceStore } from '../store/WorkspaceStore';

const SEARCH_ID: string = 'noteSearchField';
const DRAG_TYPE_NOTE: string = 'note:';

@ComponentV2
export struct NoteListPane {
  @Local store: WorkspaceStore = workspaceStore;
  @Local keyword: string = '';
  @Local dropActive: boolean = false;
  private searchTimer: number = -1;

  aboutToAppear(): void {
    this.keyword = this.store.searchKeyword;
  }

  private moveSelection(step: number): void {
    if (this.store.notes.length === 0) {
      return;
    }
    const current: number = this.store.notes.findIndex((item: NoteSummary) => item.id === this.store.activeNoteId);
    let next: number = current + step;
    if (next < 0) {
      next = 0;
    }
    if (next > this.store.notes.length - 1) {
      next = this.store.notes.length - 1;
    }
    this.store.selectNote(this.store.notes[next].id);
  }

  private handleKey(event: KeyEvent): void {
    if (event.type !== KeyType.Down) {
      return;
    }
    if (event.keyCode === KeyCode.KEYCODE_DPAD_DOWN) {
      this.moveSelection(1);
      event.stopPropagation();
    } else if (event.keyCode === KeyCode.KEYCODE_DPAD_UP) {
      this.moveSelection(-1);
      event.stopPropagation();
    } else if (event.keyCode === KeyCode.KEYCODE_ENTER) {
      if (this.store.activeNoteId.length > 0) {
        this.store.editorVisible = true;
      }
      event.stopPropagation();
    }
  }

  private onSearchChange(value: string): void {
    this.keyword = value;
    if (this.searchTimer !== -1) {
      clearTimeout(this.searchTimer);
    }
    // 200ms 防抖：每敲一个字都查一次会把 RDB 读连接打满。
    this.searchTimer = setTimeout(() => {
      this.store.search(this.keyword);
    }, 200);
  }

  private readDraggedNoteId(event: DragEvent): string {
    try {
      const data: UnifiedData = event.getData();
      const records: unifiedDataChannel.UnifiedRecord[] = data.getRecords();
      if (records.length === 0) {
        return '';
      }
      const plain = records[0] as unifiedDataChannel.PlainText;
      if (plain.textContent === undefined || !plain.textContent.startsWith(DRAG_TYPE_NOTE)) {
        return '';
      }
      return plain.textContent.substring(DRAG_TYPE_NOTE.length);
    } catch (error) {
      return '';
    }
  }

  @Builder
  noteItem(item: NoteSummary) {
    Row() {
      Column() {
        Row() {
          if (item.pinned) {
            Text('置顶')
              .fontSize(10)
              .fontColor($r('app.color.accent'))
              .backgroundColor($r('app.color.accent_soft'))
              .borderRadius(4)
              .padding({ left: 5, right: 5, top: 1, bottom: 1 })
              .margin({ right: 6 })
          }
          Text(item.title)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .width('100%')

        Text(item.preview.length > 0 ? item.preview : '空白笔记')
          .fontSize(12)
          .fontColor($r('app.color.text_secondary'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .margin({ top: 4 })

        Text(formatRelative(item.updatedAt, Date.now()))
          .fontSize(11)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
          .margin({ top: 6 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding(12)
    .borderRadius(10)
    .backgroundColor(item.id === this.store.activeNoteId ? $r('app.color.accent_soft') : Color.Transparent)
    .onClick(() => {
      this.store.selectNote(item.id);
    })
    .onKeyEvent((event: KeyEvent) => {
      this.handleKey(event);
    })
    .focusable(true)
    .focusOnTouch(true)
    .draggable(true)
    .onDragStart((event: DragEvent) => {
      const plain = new unifiedDataChannel.PlainText();
      plain.textContent = `${DRAG_TYPE_NOTE}${item.id}`;
      plain.abstract = item.title;
      event.setData(new unifiedDataChannel.UnifiedData(plain));
    })
  }

  build() {
    Column() {
      Row() {
        Text('笔记')
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)
        Button('+ 新建')
          .fontSize(13)
          .height(32)
          .backgroundColor($r('app.color.accent'))
          .keyboardShortcut('n', [ModifierKey.CTRL], () => {
            this.store.createNote();
          })
          .onClick(() => {
            this.store.createNote();
          })
      }
      .width('100%')
      .padding({ left: 16, right: 12, top: 14, bottom: 8 })

      TextInput({ text: this.keyword, placeholder: '搜索标题或正文（Ctrl+F）' })
        .id(SEARCH_ID)
        .height(38)
        .fontSize(13)
        .backgroundColor(Color.White)
        .borderRadius(8)
        .padding({ left: 12 })
        .margin({ left: 12, right: 12, bottom: 8 })
        .keyboardShortcut('f', [ModifierKey.CTRL], () => {
          focusControl.requestFocus(SEARCH_ID);
        })
        .onChange((value: string) => {
          this.onSearchChange(value);
        })

      Row() {
        Text(this.dropActive ? '松手置顶这篇笔记' : '把笔记拖到这里置顶')
          .fontSize(12)
          .fontColor(this.dropActive ? $r('app.color.accent') : $r('app.color.text_secondary'))
      }
      .width('100%')
      .height(36)
      .justifyContent(FlexAlign.Center)
      .margin({ left: 12, right: 12, bottom: 6 })
      .borderRadius(8)
      .borderWidth(1)
      .borderStyle(BorderStyle.Dashed)
      .borderColor(this.dropActive ? $r('app.color.accent') : $r('app.color.divider'))
      .onDragEnter(() => {
        this.dropActive = true;
      })
      .onDragLeave(() => {
        this.dropActive = false;
      })
      .onDrop((event: DragEvent) => {
        this.dropActive = false;
        const noteId: string = this.readDraggedNoteId(event);
        if (noteId.length > 0) {
          this.store.setPinned(noteId, true);
          event.setResult(DragResult.DRAG_SUCCESSFUL);
        } else {
          event.setResult(DragResult.DRAG_FAILED);
        }
      })

      List({ space: 4 }) {
        ForEach(this.store.notes, (item: NoteSummary) => {
          ListItem() {
            this.noteItem(item)
          }
        }, (item: NoteSummary) => `${item.id}-${item.updatedAt}-${item.pinned}`)
      }
      .layoutWeight(1)
      .width('100%')
      .padding({ left: 8, right: 8 })
      .onKeyEvent((event: KeyEvent) => {
        this.handleKey(event);
      })

      if (this.store.notes.length === 0) {
        Text('没有匹配的笔记')
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))
          .margin({ bottom: 12 })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.pane_background'))
  }
}
