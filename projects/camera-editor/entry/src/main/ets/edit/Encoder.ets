// entry/src/main/ets/edit/Encoder.ets
import { image } from '@kit.ImageKit';
import { fileIo } from '@kit.CoreFileKit';

/** 把 PixelMap 编码成 JPEG 文件；直接写 fd，避免整图 ArrayBuffer 往返。 */
export async function encodeToJpeg(pm: image.PixelMap, path: string, quality: number): Promise<void> {
  const packer = image.createImagePacker();
  const options: image.PackingOption = { format: 'image/jpeg', quality: quality };
  const file = fileIo.openSync(path, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE);
  try {
    await packer.packToFile(pm, file.fd, options);
  } finally {
    fileIo.closeSync(file);
    await packer.release();
  }
}
