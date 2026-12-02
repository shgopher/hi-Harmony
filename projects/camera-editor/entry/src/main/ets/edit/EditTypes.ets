// entry/src/main/ets/edit/EditTypes.ets
export type FilterId = 'original' | 'gray' | 'bright' | 'invert' | 'blur';

/**
 * 一个编辑操作 = 一组参数；字段按 kind 取用，未用到的保持默认。
 * kind: 'crop' | 'rotate' | 'flip' | 'filter' | 'adjust' | 'watermark' | 'nativeFilter'
 */
export interface EditOp {
  kind: string;
  x?: number;
  y?: number;
  width?: number;
  height?: number;
  angle?: number;
  horizontal?: boolean;
  filter?: FilterId;
  brightness?: number;
  saturation?: number;
  opacity?: number;
  text?: string;
  xRatio?: number;
  yRatio?: number;
  widthRatio?: number;
  heightRatio?: number;
  fontRatio?: number;
  color?: string;
}
