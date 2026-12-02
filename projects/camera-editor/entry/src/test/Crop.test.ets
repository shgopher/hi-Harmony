// entry/src/test/Crop.test.ets
import { describe, expect, it } from '@ohos/hypium';
import { centerCrop, toCropRatio } from '../main/ets/edit/Crop';

export default function cropTest() {
  describe('crop', () => {
    it('cropsLandscapeToSquare', 0, () => {
      const rect = centerCrop(4000, 3000, 1);
      expect(rect.width).assertEqual(3000);
      expect(rect.height).assertEqual(3000);
      expect(rect.x).assertEqual(500);
      expect(rect.y).assertEqual(0);
    });

    it('cropsPortraitToSquare', 0, () => {
      const rect = centerCrop(3000, 4000, 1);
      expect(rect.width).assertEqual(3000);
      expect(rect.height).assertEqual(3000);
      expect(rect.x).assertEqual(0);
      expect(rect.y).assertEqual(500);
    });

    it('keepsFullWidthFor16By9', 0, () => {
      const rect = centerCrop(4000, 3000, 16 / 9);
      expect(rect.width).assertEqual(4000);
      expect(rect.height).assertEqual(2250);
      expect(rect.x).assertEqual(0);
      expect(rect.y).assertEqual(375);
    });

    it('convertsCropRectToRatio', 0, () => {
      const ratio = toCropRatio({ x: 500, y: 0, width: 3000, height: 3000 }, 4000, 3000);
      expect(ratio.xRatio).assertEqual(0.125);
      expect(ratio.yRatio).assertEqual(0);
      expect(ratio.widthRatio).assertEqual(0.75);
      expect(ratio.heightRatio).assertEqual(1);
    });
  });
}
