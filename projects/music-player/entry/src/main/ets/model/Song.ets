// entry/src/main/ets/model/Song.ets

/** 音质档位：同一首歌至少有两个可切换的码率源。 */
export enum AudioQuality {
  STANDARD = 'standard',
  HD = 'hd'
}

/** 一个可播放的音频源。rawFile 是 resources/rawfile 下的相对路径。 */
export interface AudioSource {
  quality: AudioQuality;
  rawFile: string;
  bitrateKbps: number;
}

/** 播放队列里的最小歌曲模型，只保留播放器需要的字段。 */
export interface Song {
  id: string;
  title: string;
  artist: string;
  album: string;
  cover: Resource;
  lyricFile: string;
  sources: AudioSource[];
}
