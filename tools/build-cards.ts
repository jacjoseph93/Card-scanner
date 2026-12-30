// Builds App/Resources/sets.txt and cards.txt from the open TCGdex card database (MIT).
//
//   git clone --depth 1 https://github.com/tcgdex/cards-database /tmp/tcgdex
//   bun tools/build-cards.ts /tmp/tcgdex App/Resources
//
// sets.txt   region  id  code  printed  date  en  ja  zh-tw  zh-cn
// cards.txt  setRow  localId  kind  rarity  hp  dex  en  ja  zh-tw  zh-cn
import { readdirSync, existsSync, writeFileSync, mkdirSync } from 'node:fs'
import { join, resolve } from 'node:path'

const [src, out] = process.argv.slice(2).map((p) => resolve(p))
if (!src || !out) throw new Error('usage: bun tools/build-cards.ts <tcgdex clone> <output folder>')

const clean = (s: unknown) => String(s ?? '').replace(/<[^>]+>|&[a-z]+;/g, ' ').replace(/[\t\r\n]+/g, ' ').replace(/ {2,}/g, ' ').trim()
const SKIP = new Set(['Pokémon TCG Pocket']) // digital-only cards
const dirs = (p: string) => readdirSync(p, { withFileTypes: true }).filter((d) => d.isDirectory()).map((d) => d.name).sort()
const numeric = (a: string, b: string) => a.localeCompare(b, 'en', { numeric: true })

type Row = { set: number; id: string; kind: string; rarity: string; hp: string; dex: number[]; en: string; ja: string; tw: string; cn: string }
const sets: string[][] = []
const cards: Row[] = []

for (const [region, folder] of [['en', 'data'], ['asia', 'data-asia']] as const) {
  for (const serie of dirs(join(src, folder))) {
    if (SKIP.has(serie)) continue
    for (const name of dirs(join(src, folder, serie))) {
      const setFile = join(src, folder, serie, name + '.ts')
      if (!existsSync(setFile)) continue
      const set = (await import(setFile)).default
      const files = readdirSync(join(src, folder, serie, name)).filter((f) => f.endsWith('.ts')).sort(numeric)
      const rows: Row[] = []
      for (const f of files) {
        const c = (await import(join(src, folder, serie, name, f))).default
        const n = c.name ?? {}
        const has = region === 'en' ? n.en && set.name.en : (n.ja && set.name.ja) || (n['zh-tw'] && set.name['zh-tw']) || (n['zh-cn'] && set.name['zh-cn'])
        if (!has) continue
        rows.push({
          set: sets.length, id: f.slice(0, -3), kind: ({ Pokemon: 'P', Trainer: 'T', Energy: 'E' } as any)[c.category] ?? '?',
          rarity: c.rarity && c.rarity !== 'None' ? c.rarity : '', hp: c.hp ? String(c.hp) : '', dex: c.dexId ?? [],
          en: region === 'en' ? clean(n.en) : '',
          ja: region === 'asia' && set.name.ja ? clean(n.ja) : '',
          tw: region === 'asia' && set.name['zh-tw'] ? clean(n['zh-tw']) : '',
          cn: region === 'asia' && set.name['zh-cn'] ? clean(n['zh-cn']) : '',
        })
      }
      if (!rows.length) continue
      const d = set.releaseDate
      const date = typeof d === 'string' ? d : (region === 'en' ? d?.en : d?.ja ?? d?.['zh-tw'] ?? d?.['zh-cn']) ?? Object.values(d ?? {})[0] ?? ''
      const code = region === 'en' ? set.abbreviations?.official ?? set.tcgOnline ?? '' : set.id
      sets.push([region, set.id, clean(code), String(set.cardCount?.official ?? 0), String(date), clean(set.name.en), clean(set.name.ja), clean(set.name['zh-tw']), clean(set.name['zh-cn'])])
      cards.push(...rows)
    }
  }
}

// English species name for each Pokédex number: the shortest name printed on an English card of that species alone.
const species = new Map<number, Map<string, number>>()
const MECH = /\b(ex|EX|GX|V|VMAX|VSTAR|BREAK|LV\.X|Prime|LEGEND|δ|Star|Prism|G|GL|FB|C|M)\b|[★◇δ]/g
for (const c of cards) if (c.en && c.kind === 'P' && c.dex.length === 1) {
  const base = c.en.replace(MECH, '').replace(/^(Dark|Light|Shining|Radiant|Mega|Primal|Galarian|Alolan|Hisuian|Paldean|Detective) /, '').replace(/^.*['’]s /, '').replace(/\s+/g, ' ').trim()
  const m = species.get(c.dex[0]) ?? species.set(c.dex[0], new Map()).get(c.dex[0])!
  m.set(base, (m.get(base) ?? 0) + 1)
}
// The Asian lists have gaps: some old Japanese rows carry a Chinese or English name, and many Chinese rows have no Pokédex number.
// Fill both from the other cards of the same species.
const strip = (s: string) => s.replace(/(VMAX|VSTAR|V-UNION|GX|EX|ex|V|BREAK|LV\.X|☆|★|δ)\s*$/, '').trim()
const jaOf = new Map<number, Map<string, number>>(), dexOf = new Map<string, number>()
for (const c of cards) if (c.kind === 'P' && c.dex.length === 1) {
  if (/[ァ-ヶ]/.test(c.ja)) { const m = jaOf.get(c.dex[0]) ?? jaOf.set(c.dex[0], new Map()).get(c.dex[0])!; const k = strip(c.ja); m.set(k, (m.get(k) ?? 0) + 1) }
  for (const k of [c.tw, c.cn, c.ja]) if (k) dexOf.set(strip(k), c.dex[0])
}
let fixedNames = 0, fixedDex = 0
for (const c of cards) if (c.kind === 'P' && !c.en) {
  if (!c.dex.length) { const d = dexOf.get(strip(c.tw || c.cn || c.ja)); if (d) { c.dex = [d]; fixedDex++ } }
  if (c.ja && !/[ぁ-んァ-ヶ]/.test(c.ja) && c.dex.length === 1) {
    const best = [...(jaOf.get(c.dex[0]) ?? [])].sort((a, b) => b[1] - a[1] || a[0].length - b[0].length)[0]?.[0]
    if (best) { c.ja = best; fixedNames++ }
  }
}

const nameOf = (d: number) => [...(species.get(d) ?? [])].sort((a, b) => b[1] - a[1])[0]?.[0] ?? ''
const PRE: [RegExp, string][] = [[/^メガ|^M(?=[ァ-ヶ])|^超級|^超级/, 'Mega '], [/^ガラル|^伽勒爾|^伽勒尔/, 'Galarian '], [/^アローラ|^阿羅拉|^阿罗拉/, 'Alolan '], [/^ヒスイ|^洗翠/, 'Hisuian '], [/^パルデア|^帕底亞|^帕底亚/, 'Paldean '], [/^かがやく|^光輝/, 'Radiant '], [/^わるい/, 'Dark '], [/^やさしい/, 'Light '], [/^ひかる/, 'Shining ']]
for (const c of cards) if (!c.en && c.kind === 'P' && c.dex.length) {
  const parts = c.dex.map(nameOf).filter(Boolean); if (!parts.length) continue
  const native = c.ja || c.tw || c.cn
  const pre = parts.length === 1 && /^(Mega|Galarian|Alolan|Hisuian|Paldean)/.test(parts[0]) ? '' : PRE.find(([r]) => r.test(native))?.[1] ?? ''
  const suf = native.match(/(VMAX|VSTAR|V-UNION|GX|EX|ex|V|BREAK|LV\.X|☆|★)\s*$/)?.[1] ?? ''
  c.en = pre + parts.join(' & ') + (suf ? ' ' + suf.replace(/[☆★]/, 'Star') : '')
}

mkdirSync(out, { recursive: true })
writeFileSync(join(out, 'sets.txt'), sets.map((s) => s.join('\t')).join('\n') + '\n')
writeFileSync(join(out, 'cards.txt'), cards.map((c) => [c.set, c.id, c.kind, c.rarity, c.hp, c.dex.join(','), c.en, c.ja, c.tw, c.cn].join('\t')).join('\n') + '\n')
console.log(`filled ${fixedNames} Japanese names and ${fixedDex} Pokédex numbers`)
const n = (k: keyof Row, r: string) => cards.filter((c) => c[k] && sets[c.set][0] === r).length
console.log(`${sets.length} sets, ${cards.length} cards: English ${n('en', 'en')}, Japanese ${n('ja', 'asia')}, Traditional Chinese ${n('tw', 'asia')}, Simplified Chinese ${n('cn', 'asia')}`)
