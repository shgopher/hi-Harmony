// entry/src/main/ets/view/EditorPane.ets
import { KeyCode } from '@kit.InputKit';
import { DocRun, toPlainText, titleFrom } from '../model/DocRun';
import { mergeRuns } from '../editor/DocCodec';
import { Breakpoint } from '../model/Breakpoint';
import { NoteVersion } from '../model/Note';
import { decodeRuns, encodeRuns } from '../editor/DocCodec';
import { registerSnapshotProvider, snapshotRuns, unregisterSnapshotProvider } from '../editor/EditorBridge';
import { WorkspaceStore, workspaceStore } from '../store/WorkspaceStore';
import { CollaborationBridge } from '../sync/CollaborationBridge';
import { exportMarkdown } from '../export/MarkdownExporter';
import { formatDateTime } from '../common/Time';

const AUTOSAVE_DELAY_MS: number = 800;
const HEADING_SIZE: number = 22;
const BODY_SIZE: number = 16;

@ComponentV2
export struct EditorPane {
  @Param noteId: string = '';
  @Param showBack: boolean = false;
  @Local store: WorkspaceStore = workspaceStore;
  @Local loadedNoteId: string = '';
  @Local loading: boolean = false;
  @Local showVersions: boolean = false;
  @Local versions: NoteVersion[] = [];
  @Local boldActive: boolean = false;
  @Local italicActive: boolean = false;
  @Local underlineActive: boolean = false;
  @Local headingActive: boolean = false;
  @Local collabBusy: boolean = false;
  private controller: RichEditorController = new RichEditorController();
  private saveTimer: number = -1;
  private ready: boolean = false;
  // 远端内容落地后只做本地持久化，不再回推，否则两端会来回覆盖。
  private skipPublishOnce: boolean = false;
  private provider = (): DocRun[] => this.snapshot();

  aboutToAppear(): void {
    registerSnapshotProvider(this.provider);
  }

  aboutToDisappear(): void {
    this.persistNow();
    unregisterSnapshotProvider(this.provider);
  }

  @Monitor('noteId')
  onNoteIdChanged(): void {
    if (!this.ready || this.noteId === this.loadedNoteId) {
      return;
    }
    this.persistNow();
    this.loadNote(this.noteId);
  }

  @Monitor('store.remoteRevision')
  onRemoteChanged(): void {
    if (!this.ready) {
      return;
    }
    this.skipPublishOnce = true;
    this.loadNote(this.noteId);
    this.persistNow();
  }

  private styleFor(run: DocRun): RichEditorTextStyle {
    return {
      fontSize: run.heading ? HEADING_SIZE : BODY_SIZE,
      fontWeight: run.bold || run.heading ? FontWeight.Bold : FontWeight.Normal,
      fontStyle: run.italic ? FontStyle.Italic : FontStyle.Normal,
      decoration: {
        type: run.underline ? TextDecorationType.Underline : TextDecorationType.None
      }
    };
  }

  private loadNote(noteId: string): void {
    if (!this.ready || noteId.length === 0) {
      return;
    }
    this.loading = true;
    this.loadedNoteId = noteId;
    const runs: DocRun[] = decodeRuns(this.store.activeContent);
    this.controller.deleteSpans();
    for (const run of runs) {
      this.controller.addTextSpan(run.text, {
        style: this.styleFor(run)
      });
    }
    const caret: number = Math.min(this.store.activeCaret, toPlainText(runs).length);
    this.controller.setCaretOffset(caret);
    this.loading = false;
    this.refreshToolbarState();
  }

  // 视图层的 RichEditor Span → 可存储的 DocRun[]；这是唯一的序列化入口。
  private snapshot(): DocRun[] {
    let spans: Array<RichEditorTextSpanResult | RichEditorImageSpanResult> = [];
    try {
      spans = this.controller.getSpans();
    } catch (error) {
      return [];
    }
    if (spans === undefined) {
      return [];
    }
    const runs: DocRun[] = [];
    for (const item of spans) {
      const span = item as RichEditorTextSpanResult;
      if (span.textStyle === undefined || typeof span.value !== 'string' || span.value.length === 0) {
        continue;
      }
      const decoration = span.textStyle.decoration;
      runs.push({
        text: span.value,
        bold: span.textStyle.fontWeight >= 6,
        italic: span.textStyle.fontStyle === FontStyle.Italic,
        underline: decoration !== undefined && decoration.type === TextDecorationType.Underline,
        heading: span.textStyle.fontSize >= HEADING_SIZE
      });
    }
    return mergeRuns(runs);
  }

  private scheduleSave(): void {
    if (this.loading) {
      return;
    }
    this.store.markDirty();
    if (this.saveTimer !== -1) {
      clearTimeout(this.saveTimer);
    }
    this.saveTimer = setTimeout(() => {
      this.saveTimer = -1;
      this.persistNow();
    }, AUTOSAVE_DELAY_MS);
  }

  private persistNow(): void {
    if (!this.ready || this.loading || this.loadedNoteId.length === 0) {
      return;
    }
    const runs: DocRun[] = this.snapshot();
    const caret: number = this.controller.getCaretOffset();
    this.store.persistRuns(this.loadedNoteId, runs, caret);
    const publish: boolean = !this.skipPublishOnce && this.loadedNoteId === this.store.activeNoteId &&
      this.store.collabState === 'on';
    this.skipPublishOnce = false;
    if (publish) {
      CollaborationBridge.publish(titleFrom(runs), encodeRuns(runs), caret);
    }
  }

  private currentRange(): RichEditorRange {
    const selection = this.controller.getSelection();
    const start: number = selection.selection[0];
    const end: number = selection.selection[1];
    if (start === -1 || end === -1 || start === end) {
      const caret: number = this.controller.getCaretOffset();
      return { start: caret, end: caret };
    }
    return { start: start, end: end };
  }

  private applyStyle(bold: boolean, italic: boolean, underline: boolean, heading: boolean): void {
    const range: RichEditorRange = this.currentRange();
    if (range.start === range.end) {
      // 没有选区时改「接下来输入的样式」，而不是给全文刷样式。
      this.controller.setTypingStyle({
        fontSize: heading ? HEADING_SIZE : BODY_SIZE,
        fontWeight: bold || heading ? FontWeight.Bold : FontWeight.Normal,
        fontStyle: italic ? FontStyle.Italic : FontStyle.Normal,
        decoration: {
          type: underline ? TextDecorationType.Underline : TextDecorationType.None
        }
      });
      this.boldActive = bold;
      this.italicActive = italic;
      this.underlineActive = underline;
      this.headingActive = heading;
      return;
    }
    this.controller.updateSpanStyle({
      start: range.start,
      end: range.end,
      textStyle: {
        fontSize: heading ? HEADING_SIZE : BODY_SIZE,
        fontWeight: bold || heading ? FontWeight.Bold : FontWeight.Normal,
        fontStyle: italic ? FontStyle.Italic : FontStyle.Normal,
        decoration: {
          type: underline ? TextDecorationType.Underline : TextDecorationType.None
        }
      }
    });
    this.scheduleSave();
  }

  private toggleBold(): void {
    this.applyStyle(!this.boldActive, this.italicActive, this.underlineActive, this.headingActive);
  }

  private toggleItalic(): void {
    this.applyStyle(this.boldActive, !this.italicActive, this.underlineActive, this.headingActive);
  }

  private toggleUnderline(): void {
    this.applyStyle(this.boldActive, this.italicActive, !this.underlineActive, this.headingActive);
  }

  private toggleHeading(): void {
    const next: boolean = !this.headingActive;
    this.applyStyle(next, this.italicActive, this.underlineActive, next);
  }

  private refreshToolbarState(): void {
    const range: RichEditorRange = this.currentRange();
    if (range.start === range.end) {
      return;
    }
    const spans = this.controller.getSpans({ start: range.start, end: range.end });
    for (const item of spans) {
      const span = item as RichEditorTextSpanResult;
      if (span.textStyle === undefined) {
        continue;
      }
      this.boldActive = span.textStyle.fontWeight >= 6;
      this.italicActive = span.textStyle.fontStyle === FontStyle.Italic;
      this.underlineActive = span.textStyle.decoration !== undefined &&
        span.textStyle.decoration.type === TextDecorationType.Underline;
      this.headingActive = span.textStyle.fontSize >= HEADING_SIZE;
      return;
    }
  }

  private async openVersions(): Promise<void> {
    this.persistNow();
    this.versions = await this.store.loadVersions();
    this.showVersions = true;
  }

  private async restoreVersion(versionId: number): Promise<void> {
    await this.store.restoreVersion(versionId);
    this.showVersions = false;
  }

  private async doExport(): Promise<void> {
    const context = this.store.getContext();
    if (context === undefined) {
      return;
    }
    try {
      const runs: DocRun[] = this.snapshot();
      await exportMarkdown(context, titleFrom(runs), runs);
      this.getUIContext().getPromptAction().showToast({ message: '已导出 Markdown', duration: 2000 });
    } catch (error) {
      const err = error as Error;
      this.getUIContext().getPromptAction().showToast({ message: `导出失败：${err.message}`, duration: 2500 });
    }
  }

  private async toggleCollaboration(): Promise<void> {
    if (this.store.collabState === 'on') {
      CollaborationBridge.stop();
      return;
    }
    const context = this.store.getContext();
    if (context === undefined || this.collabBusy) {
      return;
    }
    this.collabBusy = true;
    this.store.setCollabState('starting', '正在查找可信设备…');
    try {
      const runs: DocRun[] = this.snapshot();
      await CollaborationBridge.start(context, titleFrom(runs), encodeRuns(runs), this.controller.getCaretOffset());
    } catch (error) {
      const err = error as Error;
      this.store.setCollabState('error', err.message);
    } finally {
      this.collabBusy = false;
    }
  }

  private saveStateText(): string {
    if (this.store.saveState === 'saving') {
      return '保存中…';
    }
    if (this.store.saveState === 'dirty') {
      return '未保存';
    }
    if (this.store.saveState === 'error') {
      return '保存失败';
    }
    if (this.store.lastSavedAt > 0) {
      return `已保存 ${formatDateTime(this.store.lastSavedAt).substring(11)}`;
    }
    return '已保存';
  }

  private handleKey(event: KeyEvent): void {
    if (event.type !== KeyType.Down) {
      return;
    }
    if (event.keyCode === KeyCode.KEYCODE_ESCAPE && this.showBack) {
      this.store.closeEditor();
      event.stopPropagation();
    }
  }

  @Builder
  toolButton(label: string, active: boolean, action: () => void) {
    Text(label)
      .fontSize(label.length > 1 ? 12 : 14)
      .fontWeight(label === 'B' || active ? FontWeight.Bold : FontWeight.Normal)
      .fontStyle(label === 'I' ? FontStyle.Italic : FontStyle.Normal)
      .fontColor(active ? $r('app.color.accent') : $r('app.color.text_primary'))
      .backgroundColor(active ? $r('app.color.accent_soft') : Color.Transparent)
      .borderRadius(6)
      .padding({ left: 10, right: 10, top: 5, bottom: 5 })
      .margin({ right: 4 })
      .onClick(action)
  }

  @Builder
  versionSheet() {
    Column() {
      if (this.versions.length === 0) {
        Text('还没有版本快照。自动保存满 1 分钟或手动保存后会出现。')
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))
          .padding(20)
      } else {
        List({ space: 6 }) {
          ForEach(this.versions, (item: NoteVersion) => {
            ListItem() {
              Row() {
                Column() {
                  Text(item.title)
                    .fontSize(14)
                    .fontColor($r('app.color.text_primary'))
                    .maxLines(1)
                  Text(`${formatDateTime(item.savedAt)} · ${item.chars} 字`)
                    .fontSize(12)
                    .fontColor($r('app.color.text_secondary'))
                    .margin({ top: 2 })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Button('恢复')
                  .fontSize(12)
                  .height(30)
                  .backgroundColor($r('app.color.accent_soft'))
                  .fontColor($r('app.color.accent'))
                  .onClick(() => {
                    this.restoreVersion(item.id);
                  })
              }
              .width('100%')
              .padding(10)
            }
          }, (item: NoteVersion) => `${item.id}`)
        }
        .padding({ left: 12, right: 12, bottom: 20 })
      }
    }
    .width('100%')
  }

  build() {
    Column() {
      Row() {
        if (this.showBack) {
          Text('‹ 返回')
            .fontSize(14)
            .fontColor($r('app.color.accent'))
            .margin({ right: 8 })
            .onClick(() => {
              this.store.closeEditor();
            })
        }
        Column() {
          Text(this.store.activeTitle)
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(`${this.saveStateText()} · ${this.store.activeChars} 字`)
            .fontSize(11)
            .fontColor($r('app.color.text_secondary'))
            .margin({ top: 2 })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        if (this.store.breakpoint === Breakpoint.LG) {
          Button('子窗')
            .fontSize(12)
            .height(30)
            .backgroundColor($r('app.color.page_background'))
            .fontColor($r('app.color.text_primary'))
            .margin({ right: 6 })
            .onClick(() => {
              this.persistNow();
              this.store.openEditorWindow();
            })
        }
        Button(this.store.collabState === 'on' ? '结束协同' : '协同')
          .fontSize(12)
          .height(30)
          .backgroundColor(this.store.collabState === 'on' ? $r('app.color.accent_soft') : $r('app.color.page_background'))
          .fontColor(this.store.collabState === 'on' ? $r('app.color.accent') : $r('app.color.text_primary'))
          .margin({ right: 6 })
          .onClick(() => {
            this.toggleCollaboration();
          })
        Button('版本')
          .fontSize(12)
          .height(30)
          .backgroundColor($r('app.color.page_background'))
          .fontColor($r('app.color.text_primary'))
          .margin({ right: 6 })
          .onClick(() => {
            this.openVersions();
          })
        Button('导出')
          .fontSize(12)
          .height(30)
          .backgroundColor($r('app.color.page_background'))
          .fontColor($r('app.color.text_primary'))
          .onClick(() => {
            this.doExport();
          })
      }
      .width('100%')
      .padding({ left: 16, right: 12, top: 12, bottom: 8 })

      if (this.store.collabState === 'on' || this.store.collabState === 'error' ||
        this.store.collabState === 'starting') {
        Row() {
          Text(`协同：${this.store.collabMessage}`)
            .fontSize(11)
            .fontColor(this.store.collabState === 'error' ? $r('app.color.danger') : $r('app.color.accent'))
            .layoutWeight(1)
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 6 })
      }

      Row() {
        this.toolButton('B', this.boldActive, () => {
          this.toggleBold();
        })
        this.toolButton('I', this.italicActive, () => {
          this.toggleItalic();
        })
        this.toolButton('U', this.underlineActive, () => {
          this.toggleUnderline();
        })
        this.toolButton('H1', this.headingActive, () => {
          this.toggleHeading();
        })
        Blank()
        Button('保存')
          .fontSize(12)
          .height(28)
          .backgroundColor($r('app.color.accent'))
          .keyboardShortcut('s', [ModifierKey.CTRL], () => {
            this.persistNow();
          })
          .onClick(() => {
            this.persistNow();
          })
      }
      .width('100%')
      .padding({ left: 14, right: 14, bottom: 8 })

      Divider()
        .strokeWidth(1)
        .color($r('app.color.divider'))

      RichEditor({ controller: this.controller })
        .width('100%')
        .layoutWeight(1)
        .padding({ left: 16, right: 16, top: 12, bottom: 12 })
        .backgroundColor($r('app.color.pane_background'))
        .onReady(() => {
          this.ready = true;
          this.controller.setTypingStyle({
            fontSize: BODY_SIZE,
            fontWeight: FontWeight.Normal
          });
          this.loadNote(this.noteId);
        })
        .onDidChange(() => {
          this.scheduleSave();
        })
        .onSelectionChange((range: RichEditorRange) => {
          this.refreshToolbarState();
        })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.pane_background'))
    .onKeyEvent((event: KeyEvent) => {
      this.handleKey(event);
    })
    .bindSheet(this.showVersions, this.versionSheet(), {
      title: { title: '版本历史' },
      height: SheetSize.MEDIUM,
      onDisappear: () => {
        this.showVersions = false;
      }
    })
  }
}
