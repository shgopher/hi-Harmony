// entry/src/main/ets/common/AppRuntime.ets
import { common } from '@kit.AbilityKit';

/** 进程级上下文。播放器与 AVSession 都需要 UIAbilityContext。 */
export class AppRuntime {
  private static abilityContext: common.UIAbilityContext | undefined = undefined;

  static setContext(context: common.UIAbilityContext): void {
    AppRuntime.abilityContext = context;
  }

  static getContext(): common.UIAbilityContext | undefined {
    return AppRuntime.abilityContext;
  }

  static clear(): void {
    AppRuntime.abilityContext = undefined;
  }
}
