// Собирает build/Migraine-Windows.zip. Запуск: node tools/release/build.mjs
// Нужен шаблон _source/tools/export_templates/windows_release_x86_64.exe из официального архива export_templates.tpz для Godot 4.8.
import fs from 'node:fs'; import path from 'node:path'; import { execFileSync, spawnSync } from 'node:child_process';
const pkgs = path.join(process.env.LOCALAPPDATA, 'Microsoft/WinGet/Packages');
const dir = fs.readdirSync(pkgs).find(d => d.startsWith('GodotEngine.GodotEngine')), godot = path.join(pkgs, dir, fs.readdirSync(path.join(pkgs, dir)).find(f => /console\.exe$/.test(f)));
const D = 'build/Migraine/', run = (...a) => spawnSync(godot, ['--headless', '--path', '.', ...a], { encoding: 'utf8' });
fs.rmSync('build/Migraine', { recursive: true, force: true }); fs.rmSync('build/Migraine-Windows.zip', { force: true });
fs.mkdirSync(D + 'licenses', { recursive: true }); fs.writeFileSync('build/.gdignore', '');
const r = run('--export-release', 'Windows', D + 'Migraine.exe');
if (r.status || !fs.existsSync(D + 'Migraine.exe')) { console.log(r.stdout, r.stderr); process.exit(1); }
run('-s', 'res://tools/engine_license.gd', '--', path.resolve('build/godot.txt'));
const put = (from, to, fix = t => t) => fs.writeFileSync(D + to, '\ufeff' + fix(fs.readFileSync(from, 'utf8').replace(/^\ufeff/, '')).replace(/\r?\n/g, '\r\n'));
put('tools/release/README.txt', 'README.txt'); put('CREDITS.md', 'CREDITS.txt', t => t.replace(/^Проверить, что у каждого.*\n/m, ''));
put('build/godot.txt', 'licenses/Godot.txt'); fs.rmSync('build/godot.txt');
for (const f of ['Oswald', 'Pacifico']) put(`assets/fonts/${f}-OFL.txt`, `licenses/${f}-OFL.txt`);
execFileSync('C:/Windows/System32/tar.exe', ['-a', '-c', '-f', 'Migraine-Windows.zip', 'Migraine'], { cwd: 'build' });
console.log('готово:', (fs.statSync('build/Migraine-Windows.zip').size / 1e6).toFixed(0), 'МБ');
