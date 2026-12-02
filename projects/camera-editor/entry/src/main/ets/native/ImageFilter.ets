// entry/src/main/ets/native/ImageFilter.ets
import { image } from '@kit.ImageKit';
import { effectKit } from '@kit.ArkGraphics2D';
import imageFilter from 'libimagefilter.so';
import { Logger } from '../common/Logger';

const TAG: string = 'ImageFilter';

export type NativeFilter = 'gray' | 'bright' | 'invert';

/** ArkTS 只传 PixelMap 句柄；像素处理在 C++ 侧完成；失败时降级到 effectKit。 */
export class ImageFilter {
  static async apply(source: image.PixelMap, filter: NativeFilter): Promise<image.PixelMap> {
    try {
      switch (filter) {
        case 'bright':
          return imageFilter.applyFilter(source, imageFilter.FILTER_BRIGHT);
        case 'invert':
          return imageFilter.applyFilter(source, imageFilter.FILTER_INVERT);
        default:
          return imageFilter.applyFilter(source, imageFilter.FILTER_GRAY);
      }
    } catch (error) {
      Logger.warn(TAG, `native filter failed, fallback to effectKit: ${JSON.stringify(error)}`);
      const effect = effectKit.createEffect(source);
      switch (filter) {
        case 'bright':
          return await effect.brightness(0.7).getEffectPixelMap();
        case 'invert':
          return await effect.invert().getEffectPixelMap();
        default:
          return await effect.grayscale().getEffectPixelMap();
      }
    }
  }
}
