// entry/src/main/ets/export/MarkdownExporter.ets
import { common } from '@kit.AbilityKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { DocRun } from '../model/DocRun';

function sanitizeFileName(title: string): string {
  const cleaned: string = title.replace(/[\\/:*?"<>|]/g, '_').trim();
  return cleaned.length === 0 ? 'note' : cleaned;
}

function inlineWrap(text: string, run: DocRun): string {
  let result: string = text;
  if (run.bold) {
    result = `**${result}**`;
  }
  if (run.italic) {
    result = `*${result}*`;
  }
  if (run.underline) {
    result = `<u>${result}</u>`;
  }
  return result;
}

export function runsToMarkdown(runs: DocRun[]): string {
  const lines: string[] = [];
  for (const run of runs) {
    const segments: string[] = run.text.split('\n');
    for (let index = 0; index < segments.length; index++) {
      if (index > 0) {
        lines.push('');
      }
      const text: string = segments[index];
      if (text.length === 0) {
        continue;
      }
      const prefix: string = run.heading ? '# ' : '';
      lines.push(`${prefix}${inlineWrap(text, run)}`);
    }
  }
  return lines.join('\n').replace(/\n{3,}/g, '\n\n');
}

// 导出为 .md：DocumentViewPicker 选目录与文件名，再直接写 URI。
export async function exportMarkdown(context: common.UIAbilityContext, title: string,
  runs: DocRun[]): Promise<string> {
  const options: picker.DocumentSaveOptions = new picker.DocumentSaveOptions();
  options.newFileNames = [`${sanitizeFileName(title)}.md`];
  const documentPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(context);
  const uris: string[] = await documentPicker.save(options);
  if (uris.length === 0) {
    return '';
  }
  const file = fileIo.openSync(uris[0], fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE);
  try {
    fileIo.writeSync(file.fd, runsToMarkdown(runs));
  } finally {
    fileIo.closeSync(file);
  }
  return uris[0];
}
