// entry/src/main/ets/edit/Crop.ets
export interface CropRect {
  x: number;
  y: number;
  width: number;
  height: number;
}

/** 按目标宽高比居中裁剪；ratio = width / height。 */
export function centerCrop(width: number, height: number, ratio: number): CropRect {
  const current = width / height;
  if (current > ratio) {
    const cropWidth = Math.floor(height * ratio);
    return { x: Math.floor((width - cropWidth) / 2), y: 0, width: cropWidth, height: height };
  }
  const cropHeight = Math.floor(width / ratio);
  return { x: 0, y: Math.floor((height - cropHeight) / 2), width: width, height: cropHeight };
}

export interface CropRatio {
  xRatio: number;
  yRatio: number;
  widthRatio: number;
  heightRatio: number;
}

/** 把像素裁剪框换成 0~1 比例，导出重放时按当前图尺寸换算。 */
export function toCropRatio(rect: CropRect, imageWidth: number, imageHeight: number): CropRatio {
  return {
    xRatio: rect.x / imageWidth,
    yRatio: rect.y / imageHeight,
    widthRatio: rect.width / imageWidth,
    heightRatio: rect.height / imageHeight
  };
}
