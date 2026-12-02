// entry/src/main/ets/data/NoteRepository.ets
import { relationalStore } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '../common/Logger';
import { NoteDetail, NoteSummary, NoteVersion } from '../model/Note';
import { DocRun } from '../model/DocRun';
import { decodeRuns, encodeRuns } from '../editor/DocCodec';
import { previewFrom } from '../model/DocRun';

const DB_NAME: string = 'note_workbench.db';
const VERSION_INTERVAL_MS: number = 60 * 1000;
const VERSION_LIMIT: number = 30;

const SQL_CREATE_NOTES: string = `CREATE TABLE IF NOT EXISTS notes (
  id TEXT PRIMARY KEY,
  title TEXT NOT NULL,
  preview TEXT NOT NULL DEFAULT '',
  content TEXT NOT NULL DEFAULT '[]',
  caret INTEGER NOT NULL DEFAULT 0,
  pinned INTEGER NOT NULL DEFAULT 0,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
)`;

const SQL_CREATE_VERSIONS: string = `CREATE TABLE IF NOT EXISTS note_versions (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  note_id TEXT NOT NULL,
  title TEXT NOT NULL,
  content TEXT NOT NULL,
  chars INTEGER NOT NULL,
  saved_at INTEGER NOT NULL
)`;

const SQL_INDEX_NOTES: string = 'CREATE INDEX IF NOT EXISTS idx_notes_updated ON notes (updated_at DESC)';
const SQL_INDEX_VERSIONS: string = 'CREATE INDEX IF NOT EXISTS idx_versions_note ON note_versions (note_id, saved_at DESC)';

interface VersionSeed {
  title: string;
  body: string;
}

const SEEDS: VersionSeed[] = [
  { title: '周会纪要', body: '## 本周进展\n- 组件库拆到独立 HAR\n- PC 端窗口适配进入联调\n\n## 风险\n- 大文档首屏仍然超过 200ms' },
  { title: '接口字段约定', body: 'id：字符串主键\nupdatedAt：毫秒时间戳\nstatus：draft / published\n冲突以 updatedAt 较大者为准' },
  { title: '多端交互清单', body: '手机：单栏，列表 → 编辑\n平板：双栏，左列表右编辑\nPC：双栏 + 独立编辑窗口 + 键盘全操作' }
];

function seedRuns(seed: VersionSeed): DocRun[] {
  return [{
    text: seed.body,
    bold: false,
    italic: false,
    underline: false,
    heading: false
  }];
}

function escapeLike(keyword: string): string {
  return keyword.replace(/\\/g, '\\\\').replace(/%/g, '\\%').replace(/_/g, '\\_');
}

export class NoteRepository {
  private store: relationalStore.RdbStore | undefined = undefined;

  async init(context: common.UIAbilityContext): Promise<void> {
    const config: relationalStore.StoreConfig = {
      name: DB_NAME,
      securityLevel: relationalStore.SecurityLevel.S1
    };
    this.store = await relationalStore.getRdbStore(context, config);
    await this.store.execute(SQL_CREATE_NOTES);
    await this.store.execute(SQL_CREATE_VERSIONS);
    await this.store.execute(SQL_INDEX_NOTES);
    await this.store.execute(SQL_INDEX_VERSIONS);
    await this.seedIfEmpty();
  }

  private requireStore(): relationalStore.RdbStore {
    if (this.store === undefined) {
      throw new Error('NoteRepository is not initialized');
    }
    return this.store;
  }

  private async seedIfEmpty(): Promise<void> {
    const store = this.requireStore();
    const resultSet = await store.querySql('SELECT COUNT(*) AS total FROM notes');
    let total: number = 0;
    if (resultSet.goToNextRow()) {
      total = resultSet.getLong(resultSet.getColumnIndex('total'));
    }
    resultSet.close();
    if (total > 0) {
      return;
    }
    const now: number = Date.now();
    for (let index = 0; index < SEEDS.length; index++) {
      const seed = SEEDS[index];
      const runs = seedRuns(seed);
      const content = encodeRuns(runs);
      const values: relationalStore.ValuesBucket = {
        id: util.generateRandomUUID(false),
        title: seed.title,
        preview: seed.body.replace(/\n+/g, ' ').substring(0, 80),
        content: content,
        caret: 0,
        pinned: index === 0 ? 1 : 0,
        created_at: now - index * 3600000,
        updated_at: now - index * 3600000
      };
      await store.insert('notes', values);
    }
  }

  async list(keyword: string): Promise<NoteSummary[]> {
    const store = this.requireStore();
    const trimmed: string = keyword.trim();
    let resultSet: relationalStore.ResultSet;
    if (trimmed.length === 0) {
      resultSet = await store.querySql(
        'SELECT id, title, preview, pinned, updated_at FROM notes ORDER BY pinned DESC, updated_at DESC');
    } else {
      const pattern: string = `%${escapeLike(trimmed)}%`;
      resultSet = await store.querySql(
        'SELECT id, title, preview, pinned, updated_at FROM notes ' +
          `WHERE title LIKE ? ESCAPE '\\' OR preview LIKE ? ESCAPE '\\' ` +
          'ORDER BY pinned DESC, updated_at DESC',
        [pattern, pattern]);
    }
    const notes: NoteSummary[] = [];
    while (resultSet.goToNextRow()) {
      notes.push({
        id: resultSet.getString(resultSet.getColumnIndex('id')),
        title: resultSet.getString(resultSet.getColumnIndex('title')),
        preview: resultSet.getString(resultSet.getColumnIndex('preview')),
        pinned: resultSet.getLong(resultSet.getColumnIndex('pinned')) === 1,
        updatedAt: resultSet.getLong(resultSet.getColumnIndex('updated_at'))
      });
    }
    resultSet.close();
    return notes;
  }

  async get(id: string): Promise<NoteDetail | undefined> {
    const store = this.requireStore();
    const resultSet = await store.querySql(
      'SELECT id, title, preview, content, caret, pinned, updated_at FROM notes WHERE id = ?', [id]);
    let note: NoteDetail | undefined = undefined;
    if (resultSet.goToNextRow()) {
      note = {
        id: resultSet.getString(resultSet.getColumnIndex('id')),
        title: resultSet.getString(resultSet.getColumnIndex('title')),
        preview: resultSet.getString(resultSet.getColumnIndex('preview')),
        content: resultSet.getString(resultSet.getColumnIndex('content')),
        caret: resultSet.getLong(resultSet.getColumnIndex('caret')),
        pinned: resultSet.getLong(resultSet.getColumnIndex('pinned')) === 1,
        updatedAt: resultSet.getLong(resultSet.getColumnIndex('updated_at'))
      };
    }
    resultSet.close();
    return note;
  }

  async create(): Promise<string> {
    const store = this.requireStore();
    const id: string = util.generateRandomUUID(false);
    const now: number = Date.now();
    const values: relationalStore.ValuesBucket = {
      id: id,
      title: '未命名笔记',
      preview: '',
      content: '[]',
      caret: 0,
      pinned: 0,
      created_at: now,
      updated_at: now
    };
    await store.insert('notes', values);
    return id;
  }

  async save(id: string, title: string, preview: string, content: string, caret: number,
    chars: number): Promise<void> {
    const store = this.requireStore();
    const now: number = Date.now();
    await store.execute(
      'UPDATE notes SET title = ?, preview = ?, content = ?, caret = ?, updated_at = ? WHERE id = ?',
      [title, preview, content, caret, now, id]);
    await this.maybeSnapshot(id, title, content, chars, now);
  }

  private async maybeSnapshot(id: string, title: string, content: string, chars: number,
    now: number): Promise<void> {
    const store = this.requireStore();
    const resultSet = await store.querySql(
      'SELECT saved_at, content FROM note_versions WHERE note_id = ? ORDER BY saved_at DESC LIMIT 1', [id]);
    let lastSavedAt: number = 0;
    let lastContent: string = '';
    if (resultSet.goToNextRow()) {
      lastSavedAt = resultSet.getLong(resultSet.getColumnIndex('saved_at'));
      lastContent = resultSet.getString(resultSet.getColumnIndex('content'));
    }
    resultSet.close();
    if (lastContent === content || now - lastSavedAt < VERSION_INTERVAL_MS) {
      return;
    }
    const values: relationalStore.ValuesBucket = {
      note_id: id,
      title: title,
      content: content,
      chars: chars,
      saved_at: now
    };
    await store.insert('note_versions', values);
    await store.execute(
      'DELETE FROM note_versions WHERE note_id = ? AND id NOT IN ' +
        '(SELECT id FROM note_versions WHERE note_id = ? ORDER BY saved_at DESC LIMIT ?)',
      [id, id, VERSION_LIMIT]);
  }

  async listVersions(noteId: string): Promise<NoteVersion[]> {
    const store = this.requireStore();
    const resultSet = await store.querySql(
      'SELECT id, title, saved_at, chars FROM note_versions WHERE note_id = ? ORDER BY saved_at DESC LIMIT 30',
      [noteId]);
    const versions: NoteVersion[] = [];
    while (resultSet.goToNextRow()) {
      versions.push({
        id: resultSet.getLong(resultSet.getColumnIndex('id')),
        title: resultSet.getString(resultSet.getColumnIndex('title')),
        savedAt: resultSet.getLong(resultSet.getColumnIndex('saved_at')),
        chars: resultSet.getLong(resultSet.getColumnIndex('chars'))
      });
    }
    resultSet.close();
    return versions;
  }

  async getVersionContent(versionId: number): Promise<string> {
    const store = this.requireStore();
    const resultSet = await store.querySql('SELECT content FROM note_versions WHERE id = ?', [versionId]);
    let content: string = '[]';
    if (resultSet.goToNextRow()) {
      content = resultSet.getString(resultSet.getColumnIndex('content'));
    }
    resultSet.close();
    return content;
  }

  async setPinned(id: string, pinned: boolean): Promise<void> {
    const store = this.requireStore();
    await store.execute('UPDATE notes SET pinned = ? WHERE id = ?', [pinned ? 1 : 0, id]);
  }

  // 接续接收端：把发端笔记写成/覆盖成本地一条记录。
  async importNote(id: string, title: string, content: string, caret: number): Promise<void> {
    const store = this.requireStore();
    const now: number = Date.now();
    const values: relationalStore.ValuesBucket = {
      id: id,
      title: title,
      preview: previewFrom(decodeRuns(content)),
      content: content,
      caret: caret,
      pinned: 0,
      created_at: now,
      updated_at: now
    };
    await store.insert('notes', values, relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
  }

  // 冲突发生时把本地版本留档；与自动快照共用一张表。
  async pushVersion(noteId: string, title: string, content: string, chars: number): Promise<void> {
    if (noteId.length === 0) {
      return;
    }
    const store = this.requireStore();
    const values: relationalStore.ValuesBucket = {
      note_id: noteId,
      title: title,
      content: content,
      chars: chars,
      saved_at: Date.now()
    };
    await store.insert('note_versions', values);
  }

  async saveCaret(id: string, caret: number): Promise<void> {
    try {
      const store = this.requireStore();
      await store.execute('UPDATE notes SET caret = ? WHERE id = ?', [caret, id]);
    } catch (error) {
      const err = error as BusinessError;
      Logger.error(`saveCaret failed: ${err.code} ${err.message}`);
    }
  }
}
