// entry/src/main/ets/store/WorkspaceStore.ets
import { common } from '@kit.AbilityKit';
import { Breakpoint, classifyBreakpoint } from '../model/Breakpoint';
import { DocRun, previewFrom, titleFrom, toPlainText } from '../model/DocRun';
import { NoteSummary, NoteVersion } from '../model/Note';
import { NoteRepository } from '../data/NoteRepository';
import { encodeRuns, decodeRuns } from '../editor/DocCodec';
import { snapshotRuns } from '../editor/EditorBridge';
import { WindowBridge } from '../window/WindowBridge';
import { Logger } from '../common/Logger';

export type SaveState = 'idle' | 'dirty' | 'saving' | 'saved' | 'error';
export type CollabState = 'off' | 'starting' | 'on' | 'error';

export interface ContinuationPayload {
  noteId: string;
  title: string;
  content: string;
  caret: number;
}

// 单例：所有窗口（主窗、独立编辑子窗）共享同一份内存状态。
// 每个窗口的尺寸不同，断点由各窗口自己算，其它状态共用。
@ObservedV2
export class WorkspaceStore {
  private repository: NoteRepository = new NoteRepository();
  private context: common.UIAbilityContext | undefined = undefined;

  @Trace notes: NoteSummary[] = [];
  @Trace activeNoteId: string = '';
  @Trace activeTitle: string = '';
  @Trace activeContent: string = '[]';
  @Trace activeCaret: number = 0;
  @Trace activeChars: number = 0;
  @Trace searchKeyword: string = '';
  @Trace saveState: SaveState = 'idle';
  @Trace lastSavedAt: number = 0;
  @Trace breakpoint: Breakpoint = Breakpoint.SM;
  @Trace widthVp: number = 0;
  @Trace ready: boolean = false;
  @Trace errorMessage: string = '';
  @Trace editorVisible: boolean = false;
  // 远端内容落地后自增，编辑器据此重载内容；与用户输入解耦。
  @Trace remoteRevision: number = 0;
  @Trace collabState: CollabState = 'off';
  @Trace collabMessage: string = '';

  async init(context: common.UIAbilityContext): Promise<void> {
    this.context = context;
    try {
      await this.repository.init(context);
      await this.reload();
      if (this.notes.length > 0) {
        await this.selectNote(this.notes[0].id);
      }
      // 手机上首屏给列表；宽屏由布局直接显示双栏，不依赖这个标记。
      this.editorVisible = false;
      this.ready = true;
    } catch (error) {
      const err = error as Error;
      this.errorMessage = `数据库初始化失败：${err.message}`;
      Logger.error(this.errorMessage);
    }
  }

  async reload(): Promise<void> {
    this.notes = await this.repository.list(this.searchKeyword);
  }

  async selectNote(id: string): Promise<void> {
    if (id === this.activeNoteId) {
      this.editorVisible = true;
      return;
    }
    await this.flushActive();
    const note = await this.repository.get(id);
    if (note === undefined) {
      return;
    }
    this.activeNoteId = note.id;
    this.activeTitle = note.title;
    this.activeContent = note.content;
    this.activeCaret = note.caret;
    this.activeChars = toPlainText(decodeRuns(note.content)).length;
    this.saveState = 'idle';
    this.editorVisible = true;
  }

  async createNote(): Promise<void> {
    await this.flushActive();
    const id: string = await this.repository.create();
    await this.reload();
    await this.selectNote(id);
  }

  async search(keyword: string): Promise<void> {
    this.searchKeyword = keyword;
    await this.reload();
  }

  async togglePin(noteId: string): Promise<void> {
    const target = this.notes.find((item: NoteSummary) => item.id === noteId);
    const nextPinned: boolean = target === undefined ? true : !target.pinned;
    await this.repository.setPinned(noteId, nextPinned);
    await this.reload();
  }

  async setPinned(noteId: string, pinned: boolean): Promise<void> {
    await this.repository.setPinned(noteId, pinned);
    await this.reload();
  }

  markDirty(): void {
    this.saveState = 'dirty';
  }

  // 编辑器在防抖或切换笔记时调用；内容已经由视图层序列化成 DocRun[]。
  async persistRuns(noteId: string, runs: DocRun[], caret: number): Promise<void> {
    if (noteId.length === 0) {
      return;
    }
    const content: string = encodeRuns(runs);
    const title: string = titleFrom(runs);
    const preview: string = previewFrom(runs);
    const chars: number = toPlainText(runs).length;
    this.saveState = 'saving';
    try {
      await this.repository.save(noteId, title, preview, content, caret, chars);
      if (noteId === this.activeNoteId) {
        this.activeTitle = title;
        this.activeContent = content;
        this.activeCaret = caret;
        this.activeChars = chars;
        this.lastSavedAt = Date.now();
        this.saveState = 'saved';
      }
      await this.reload();
    } catch (error) {
      const err = error as Error;
      this.saveState = 'error';
      this.errorMessage = `保存失败：${err.message}`;
      Logger.error(this.errorMessage);
    }
  }

  // 切换笔记、退后台、接续发起前都要先 flush，否则最后一次输入只停在编辑器里。
  async flushActive(): Promise<void> {
    if (this.activeNoteId.length === 0) {
      return;
    }
    const runs = snapshotRuns();
    if (runs === undefined) {
      return;
    }
    await this.persistRuns(this.activeNoteId, runs, this.activeCaret);
  }

  async prepareContinuation(): Promise<ContinuationPayload> {
    await this.flushActive();
    return {
      noteId: this.activeNoteId,
      title: this.activeTitle,
      content: this.activeContent,
      caret: this.activeCaret
    };
  }

  // 接续接收端：把发端带来的内容写成一条本地笔记，再打开它。
  async applyContinuation(payload: ContinuationPayload): Promise<void> {
    if (payload.noteId.length === 0) {
      return;
    }
    await this.repository.importNote(payload.noteId, payload.title, payload.content, payload.caret);
    await this.reload();
    this.activeNoteId = payload.noteId;
    this.activeTitle = payload.title;
    this.activeContent = payload.content;
    this.activeCaret = payload.caret;
    this.activeChars = toPlainText(decodeRuns(payload.content)).length;
    this.saveState = 'saved';
    this.editorVisible = true;
    this.remoteRevision += 1;
  }

  async loadVersions(): Promise<NoteVersion[]> {
    return this.repository.listVersions(this.activeNoteId);
  }

  async restoreVersion(versionId: number): Promise<void> {
    const content: string = await this.repository.getVersionContent(versionId);
    this.activeContent = content;
    this.activeChars = toPlainText(decodeRuns(content)).length;
    this.remoteRevision += 1;
    this.saveState = 'dirty';
  }

  updateWindowSize(widthPx: number, densityPx: number): void {
    if (densityPx <= 0) {
      return;
    }
    this.widthVp = widthPx / densityPx;
    this.breakpoint = classifyBreakpoint(this.widthVp);
    if (this.breakpoint !== Breakpoint.SM) {
      this.editorVisible = true;
    }
  }

  closeEditor(): void {
    this.editorVisible = false;
  }

  async openEditorWindow(): Promise<void> {
    try {
      await WindowBridge.openEditorWindow();
    } catch (error) {
      const err = error as Error;
      this.errorMessage = `打开子窗失败：${err.message}`;
      Logger.error(this.errorMessage);
    }
  }

  getContext(): common.UIAbilityContext | undefined {
    return this.context;
  }

  applyRemoteContent(title: string, content: string, caret: number): void {
    // 冲突策略：最后写入者胜（LWW）。本地未保存内容先留一份版本快照，避免直接丢。
    if (this.saveState === 'dirty') {
      this.repository.pushVersion(this.activeNoteId, this.activeTitle, this.activeContent, this.activeChars);
      this.collabMessage = '检测到本地未保存修改，已存入版本历史';
    }
    this.activeTitle = title;
    this.activeContent = content;
    this.activeCaret = caret;
    this.activeChars = toPlainText(decodeRuns(content)).length;
    this.saveState = 'dirty';
    this.remoteRevision += 1;
  }

  setCollabState(state: CollabState, message: string): void {
    this.collabState = state;
    this.collabMessage = message;
  }
}

export const workspaceStore: WorkspaceStore = new WorkspaceStore();
