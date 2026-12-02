// entry/src/main/ets/model/DocRun.ets

// 一段样式相同的文本。编辑器与存储之间只交换这个结构，不交换 RichEditor 的内部 Span。
export interface DocRun {
  text: string;
  bold: boolean;
  italic: boolean;
  underline: boolean;
  heading: boolean;
}

export const MAX_RUNS: number = 2000;
export const MAX_DOC_CHARS: number = 200000;

export function makeRun(text: string): DocRun {
  return {
    text: text,
    bold: false,
    italic: false,
    underline: false,
    heading: false
  };
}

export function toPlainText(runs: DocRun[]): string {
  const parts: string[] = [];
  for (const run of runs) {
    parts.push(run.text);
  }
  return parts.join('');
}

export function titleFrom(runs: DocRun[]): string {
  const lines = toPlainText(runs).split('\n');
  for (const line of lines) {
    const trimmed = line.trim();
    if (trimmed.length > 0) {
      return trimmed.length > 40 ? `${trimmed.substring(0, 40)}…` : trimmed;
    }
  }
  return '未命名笔记';
}

export function previewFrom(runs: DocRun[]): string {
  const text = toPlainText(runs).replace(/\n+/g, ' ').trim();
  return text.length > 80 ? `${text.substring(0, 80)}…` : text;
}
