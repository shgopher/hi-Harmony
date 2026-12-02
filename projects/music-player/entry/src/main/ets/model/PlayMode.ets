// entry/src/main/ets/model/PlayMode.ets

/** 播放器内部的四种模式，顺序即 UI 上循环切换的顺序。 */
export enum PlayMode {
  ORDER = 'order',
  LIST_LOOP = 'list_loop',
  SINGLE = 'single',
  SHUFFLE = 'shuffle'
}

export function nextPlayMode(mode: PlayMode): PlayMode {
  switch (mode) {
    case PlayMode.ORDER:
      return PlayMode.LIST_LOOP;
    case PlayMode.LIST_LOOP:
      return PlayMode.SINGLE;
    case PlayMode.SINGLE:
      return PlayMode.SHUFFLE;
    default:
      return PlayMode.ORDER;
  }
}

export function playModeLabel(mode: PlayMode): string {
  switch (mode) {
    case PlayMode.ORDER:
      return '顺序播放';
    case PlayMode.LIST_LOOP:
      return '列表循环';
    case PlayMode.SINGLE:
      return '单曲循环';
    default:
      return '随机播放';
  }
}
