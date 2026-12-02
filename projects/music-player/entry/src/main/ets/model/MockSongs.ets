// entry/src/main/ets/model/MockSongs.ets
import { AudioQuality, Song } from './Song';

/**
 * 演示队列：音频与封面都是工程内生成的素材，不依赖网络。
 * 每首歌两个码率源，用来验证“切音质不丢进度”。
 */
export const MOCK_SONGS: Song[] = [
  {
    id: 'song_01',
    title: '晨雾',
    artist: 'Demo Tone',
    album: 'Deep Water',
    cover: $r('app.media.cover_01'),
    lyricFile: 'lyric/song_01.lrc',
    sources: [
      { quality: AudioQuality.STANDARD, rawFile: 'audio/song_01.mp3', bitrateKbps: 64 },
      { quality: AudioQuality.HD, rawFile: 'audio/song_01_hd.mp3', bitrateKbps: 128 }
    ]
  },
  {
    id: 'song_02',
    title: '夜航',
    artist: 'Demo Tone',
    album: 'Deep Water',
    cover: $r('app.media.cover_02'),
    lyricFile: 'lyric/song_02.lrc',
    sources: [
      { quality: AudioQuality.STANDARD, rawFile: 'audio/song_02.mp3', bitrateKbps: 64 },
      { quality: AudioQuality.HD, rawFile: 'audio/song_02_hd.mp3', bitrateKbps: 128 }
    ]
  },
  {
    id: 'song_03',
    title: '回声',
    artist: 'Demo Tone',
    album: 'Deep Water',
    cover: $r('app.media.cover_03'),
    lyricFile: 'lyric/song_03.lrc',
    sources: [
      { quality: AudioQuality.STANDARD, rawFile: 'audio/song_03.mp3', bitrateKbps: 64 },
      { quality: AudioQuality.HD, rawFile: 'audio/song_03_hd.mp3', bitrateKbps: 128 }
    ]
  }
];
