// entry/src/main/ets/player/LyricParser.ets

export interface LyricLine {
  timeMs: number;
  text: string;
}

/** 一行里可能挂多个时间标签，例如 [00:10.00][01:20.00]副歌。 */
const TIME_TAG: RegExp = /\[(\d{1,2}):(\d{2})(?:[.:](\d{2,3}))?\]/g;

/**
 * 解析标准 LRC。
 * 只依赖字符串，不碰资源与播放器，所以可以在本地单测里直接跑。
 */
export function parseLrc(raw: string): LyricLine[] {
  const result: LyricLine[] = [];
  if (!raw) {
    return result;
  }
  const rows: string[] = raw.split('\n');
  for (const row of rows) {
    TIME_TAG.lastIndex = 0;
    const stamps: RegExpExecArray[] = [];
    let match: RegExpExecArray | null = TIME_TAG.exec(row);
    while (match !== null) {
      stamps.push(match);
      match = TIME_TAG.exec(row);
    }
    if (stamps.length === 0) {
      continue;
    }
    const text: string = row.replace(TIME_TAG, '').trim();
    if (!text) {
      continue;
    }
    for (const stamp of stamps) {
      const minutes: number = Number.parseInt(stamp[1]);
      const seconds: number = Number.parseInt(stamp[2]);
      const fraction: string = stamp[3] ?? '00';
      const millis: number = fraction.length === 3
        ? Number.parseInt(fraction)
        : Number.parseInt(fraction) * 10;
      result.push({
        timeMs: minutes * 60 * 1000 + seconds * 1000 + millis,
        text
      });
    }
  }
  result.sort((a: LyricLine, b: LyricLine): number => a.timeMs - b.timeMs);
  return result;
}

/** 二分查找“最后一个 timeMs <= positionMs”的行，seek 与首帧定位用。 */
export function findLyricIndex(lines: LyricLine[], positionMs: number): number {
  let low = 0;
  let high = lines.length - 1;
  let answer = -1;
  while (low <= high) {
    const mid = Math.floor((low + high) / 2);
    if (lines[mid].timeMs <= positionMs) {
      answer = mid;
      low = mid + 1;
    } else {
      high = mid - 1;
    }
  }
  return answer;
}
