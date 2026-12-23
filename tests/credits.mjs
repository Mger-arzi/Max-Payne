// У каждого файла в assets/ должен быть источник в CREDITS.md, а у каждой записи — файлы. node tests/credits.mjs
import fs from 'node:fs';
const walk = d => fs.readdirSync(d, { withFileTypes: true }).flatMap(e => e.isDirectory() ? walk(`${d}/${e.name}`) : [`${d}/${e.name}`]);
const text = fs.readFileSync('CREDITS.md', 'utf8');
const paths = [...text.matchAll(/^\| (.*?) \|/gm)].flatMap(m => [...m[1].matchAll(/`([^`]+)`/g)].map(x => x[1])).map(p => p.startsWith('assets/') ? p : 'assets/audio/' + p);
const files = walk('assets').filter(f => !/\.(import|uid)$/.test(f) && !f.endsWith('-OFL.txt'));
const orphans = files.filter(f => !paths.some(p => f.startsWith(p))), empty = paths.filter(p => !files.some(f => f.startsWith(p)));
// Предметы и текстуры должны быть ровно теми, что скачаны с Poly Haven.
const src = fs.readFileSync('tools/fetch_assets.mjs', 'utf8');
const unknown = ['props', 'textures'].flatMap(d => fs.readdirSync('assets/' + d).filter(n => !n.endsWith('.import') && !src.includes(n.replace(/\.hdr$/, ''))));
console.log(`файлов ${files.length}, без источника ${orphans.length}, пустых записей ${empty.length}, неизвестных предметов ${unknown.length}`, orphans.slice(0, 5), empty, unknown);
console.log('RESULT:', orphans.length + empty.length + unknown.length ? 'FAILED' : 'OK'); process.exit(orphans.length + empty.length + unknown.length ? 1 : 0);
