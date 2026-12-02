// entry/src/main/ets/game/Levels.ets
// 关卡是纯数据：一行 8 个数，0=空、1=1 血、2=2 血。
// 新增关卡只改这个文件，逻辑与渲染都不用动。

export class LevelDef {
  readonly name: string;
  readonly rows: string[];

  constructor(name: string, rows: string[]) {
    this.name = name;
    this.rows = rows;
  }
}

const EMPTY_ROW: string = '00000000';

function parseRows(rows: string[]): number[] {
  const layout: number[] = [];
  for (let r = 0; r < 7; r++) {
    const row: string = r < rows.length ? rows[r] : EMPTY_ROW;
    for (let c = 0; c < 8; c++) {
      const ch: string = c < row.length ? row.charAt(c) : '0';
      layout.push(ch === '2' ? 2 : (ch === '1' ? 1 : 0));
    }
  }
  return layout;
}

export class LevelData {
  readonly name: string;
  readonly layout: number[];

  constructor(def: LevelDef) {
    this.name = def.name;
    this.layout = parseRows(def.rows);
  }
}

export const LEVEL_DEFS: LevelDef[] = [
  new LevelDef('热身', [
    '00000000',
    '01111110',
    '01111110',
    '00000000'
  ]),
  new LevelDef('夹层', [
    '11111111',
    '00000000',
    '11111111',
    '00111100',
    '00000000'
  ]),
  new LevelDef('堡垒', [
    '12222221',
    '11111111',
    '00000000',
    '11111111',
    '12222221',
    '00000000'
  ])
];
