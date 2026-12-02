// entry/src/test/DocCodec.test.ets
import { describe, expect, it } from '@ohos/hypium';
import { decodeRuns, encodeRuns, mergeRuns } from '../main/ets/editor/DocCodec';
import { DocRun, previewFrom, titleFrom, toPlainText } from '../main/ets/model/DocRun';

function run(text: string, bold: boolean, italic: boolean, underline: boolean, heading: boolean): DocRun {
  return { text: text, bold: bold, italic: italic, underline: underline, heading: heading };
}

export default function docCodecTest() {
  describe('docCodec', () => {
    it('roundTripsRunsAndStyles', 0, () => {
      const runs: DocRun[] = [run('标题', true, false, false, true), run('\n正文', false, true, true, false)];
      const decoded: DocRun[] = decodeRuns(encodeRuns(runs));
      expect(decoded.length).assertEqual(2);
      expect(decoded[0].text).assertEqual('标题');
      expect(decoded[0].heading).assertTrue();
      expect(decoded[1].italic).assertTrue();
      expect(decoded[1].underline).assertTrue();
    });

    it('rejectsBrokenJson', 0, () => {
      expect(decodeRuns('not-json').length).assertEqual(0);
      expect(decodeRuns('{"a":1}').length).assertEqual(0);
      expect(decodeRuns('').length).assertEqual(0);
    });

    it('dropsEmptyAndUnknownFields', 0, () => {
      const decoded: DocRun[] = decodeRuns('[{"text":""},{"text":"a","bold":"yes"}]');
      expect(decoded.length).assertEqual(1);
      expect(decoded[0].text).assertEqual('a');
      expect(decoded[0].bold).assertFalse();
    });

    it('mergesAdjacentRunsWithSameStyle', 0, () => {
      const merged: DocRun[] = mergeRuns([run('a', false, false, false, false),
        run('b', false, false, false, false), run('c', true, false, false, false)]);
      expect(merged.length).assertEqual(2);
      expect(merged[0].text).assertEqual('ab');
      expect(merged[1].text).assertEqual('c');
    });

    it('derivesTitleAndPreview', 0, () => {
      const runs: DocRun[] = [run('\n\n第一行标题\n第二行正文', false, false, false, false)];
      expect(titleFrom(runs)).assertEqual('第一行标题');
      expect(toPlainText(runs)).assertEqual('\n\n第一行标题\n第二行正文');
      expect(previewFrom(runs)).assertEqual('第一行标题 第二行正文');
    });
  });
}
