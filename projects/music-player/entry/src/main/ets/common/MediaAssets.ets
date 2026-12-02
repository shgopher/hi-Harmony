// entry/src/main/ets/common/MediaAssets.ets
import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { image } from '@kit.ImageKit';
import { resourceManager } from '@kit.LocalizationKit';
import { Logger } from './Logger';

const TAG = 'MediaAssets';
const decoder = util.TextDecoder.create('utf-8', { ignoreBOM: true });

/** 读 rawfile 文本（歌词、配置），统一按 UTF-8 解码。 */
export async function readRawText(context: common.UIAbilityContext, path: string): Promise<string> {
  const bytes: Uint8Array = await context.resourceManager.getRawFileContent(path);
  return decoder.decodeToString(bytes, { stream: false });
}

/** 打开 rawfile 的文件描述符，供 AVPlayer.fdSrc 使用。 */
export async function openRawFd(context: common.UIAbilityContext,
  path: string): Promise<resourceManager.RawFileDescriptor> {
  return await context.resourceManager.getRawFd(path);
}

/** 把 $r('app.media.xxx') 解码成 PixelMap，供 AVSession 封面使用。 */
export async function loadCover(context: common.UIAbilityContext,
  cover: Resource): Promise<image.PixelMap | undefined> {
  try {
    const bytes: Uint8Array = await context.resourceManager.getMediaContent(cover.id);
    const source: image.ImageSource = image.createImageSource(bytes.buffer as ArrayBuffer);
    return await source.createPixelMap();
  } catch (error) {
    Logger.warn(TAG, `loadCover failed: ${JSON.stringify(error)}`);
    return undefined;
  }
}
