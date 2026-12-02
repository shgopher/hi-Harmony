// entry/src/test/LyricParser.test.ets
import { describe, expect, it } from '@ohos/hypium';
import { findLyricIndex, LyricLine, parseLrc } from '../main/ets/player/LyricParser';

export default function lyricParserTest() {
  describe('lyricParser', () => {
    it('parsesLrcLines', 0, () => {
      const lines: LyricLine[] = parseLrc('[00:01.00]第一行\n[00:03.50]第二行\n[00:10.20]第三行');
      expect(lines.length).assertEqual(3);
      expect(lines[0].timeMs).assertEqual(1000);
      expect(lines[1].timeMs).assertEqual(3500);
      expect(lines[2].timeMs).assertEqual(10200);
      expect(lines[1].text).assertEqual('第二行');
    });

    it('parsesMultiTimestampLine', 0, () => {
      const lines: LyricLine[] = parseLrc('[00:05.00][00:15.00]副歌');
      expect(lines.length).assertEqual(2);
      expect(lines[0].timeMs).assertEqual(5000);
      expect(lines[1].timeMs).assertEqual(15000);
      expect(lines[0].text).assertEqual('副歌');
    });

    it('ignoresMetadataAndEmptyRows', 0, () => {
      const lines: LyricLine[] = parseLrc('[ar:Demo]\n[00:02.00]\n\n[00:04.00]正文');
      expect(lines.length).assertEqual(1);
      expect(lines[0].text).assertEqual('正文');
    });

    it('findsLastLineBeforePosition', 0, () => {
      const lines: LyricLine[] = parseLrc('[00:01.00]A\n[00:03.00]B\n[00:05.00]C');
      expect(findLyricIndex(lines, 0)).assertEqual(-1);
      expect(findLyricIndex(lines, 1000)).assertEqual(0);
      expect(findLyricIndex(lines, 2999)).assertEqual(0);
      expect(findLyricIndex(lines, 3000)).assertEqual(1);
      expect(findLyricIndex(lines, 99999)).assertEqual(2);
    });
  });
}
