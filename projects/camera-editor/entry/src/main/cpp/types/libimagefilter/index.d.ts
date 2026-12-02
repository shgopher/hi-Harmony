import { image } from '@kit.ImageKit';

export const FILTER_GRAY: number;
export const FILTER_BRIGHT: number;
export const FILTER_INVERT: number;

/** 输入 PixelMap 与滤镜类型，返回处理后的新 PixelMap。 */
export function applyFilter(source: image.PixelMap, type: number): image.PixelMap;
