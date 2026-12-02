// entry/src/main/ets/common/Logger.ets
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN: number = 0x0000;
const TAG: string = 'NoteWorkbench';
const FORMAT: string = '%{public}s';

export class Logger {
  static info(message: string): void {
    hilog.info(DOMAIN, TAG, FORMAT, message);
  }

  static warn(message: string): void {
    hilog.warn(DOMAIN, TAG, FORMAT, message);
  }

  static error(message: string): void {
    hilog.error(DOMAIN, TAG, FORMAT, message);
  }
}
