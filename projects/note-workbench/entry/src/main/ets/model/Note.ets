// entry/src/main/ets/model/Note.ets

export interface NoteSummary {
  id: string;
  title: string;
  preview: string;
  pinned: boolean;
  updatedAt: number;
}

export interface NoteDetail extends NoteSummary {
  content: string;
  caret: number;
}

export interface NoteVersion {
  id: number;
  title: string;
  savedAt: number;
  chars: number;
}
