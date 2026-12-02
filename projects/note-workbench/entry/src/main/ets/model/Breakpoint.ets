// entry/src/main/ets/model/Breakpoint.ets

export enum Breakpoint {
  SM = 'sm',
  MD = 'md',
  LG = 'lg'
}

// 断点口径与官方「一次开发多端部署」一致：< 600vp 为 sm，[600, 840) 为 md，>= 840 为 lg。
export const SM_MAX_VP: number = 600;
export const MD_MAX_VP: number = 840;

export function classifyBreakpoint(widthVp: number): Breakpoint {
  if (widthVp < SM_MAX_VP) {
    return Breakpoint.SM;
  }
  if (widthVp < MD_MAX_VP) {
    return Breakpoint.MD;
  }
  return Breakpoint.LG;
}

export function isWide(breakpoint: Breakpoint): boolean {
  return breakpoint !== Breakpoint.SM;
}
