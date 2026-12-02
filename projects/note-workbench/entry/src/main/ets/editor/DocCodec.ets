// entry/src/main/ets/editor/DocCodec.ets
import { DocRun, MAX_DOC_CHARS, MAX_RUNS } from '../model/DocRun';

interface RawRun {
  text?: string;
  bold?: boolean;
  italic?: boolean;
  underline?: boolean;
  heading?: boolean;
}

// 存储格式：DocRun[] 的 JSON 字符串。只存文本与四种样式，不存 Span 下标。
export function encodeRuns(runs: DocRun[]): string {
  return JSON.stringify(runs);
}

export function decodeRuns(raw: string): DocRun[] {
  if (raw.length === 0) {
    return [];
  }
  let parsed: RawRun[] = [];
  try {
    parsed = JSON.parse(raw) as RawRun[];
  } catch (error) {
    return [];
  }
  if (!Array.isArray(parsed)) {
    return [];
  }
  const runs: DocRun[] = [];
  let chars: number = 0;
  for (const item of parsed) {
    if (runs.length >= MAX_RUNS || chars >= MAX_DOC_CHARS) {
      break;
    }
    const text: string = typeof item.text === 'string' ? item.text : '';
    if (text.length === 0) {
      continue;
    }
    const remain: number = MAX_DOC_CHARS - chars;
    const clipped: string = text.length > remain ? text.substring(0, remain) : text;
    chars += clipped.length;
    runs.push({
      text: clipped,
      bold: item.bold === true,
      italic: item.italic === true,
      underline: item.underline === true,
      heading: item.heading === true
    });
  }
  return mergeRuns(runs);
}

// 相邻同样式段落合并，Span 数量与输入次数解耦；长文序列化时明显更省。
export function mergeRuns(runs: DocRun[]): DocRun[] {
  const merged: DocRun[] = [];
  for (const run of runs) {
    if (run.text.length === 0) {
      continue;
    }
    const last: DocRun | undefined = merged.length > 0 ? merged[merged.length - 1] : undefined;
    if (last !== undefined && last.bold === run.bold && last.italic === run.italic &&
      last.underline === run.underline && last.heading === run.heading) {
      last.text += run.text;
    } else {
      merged.push({
        text: run.text,
        bold: run.bold,
        italic: run.italic,
        underline: run.underline,
        heading: run.heading
      });
    }
  }
  return merged;
}
