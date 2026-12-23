// Скачивает исходные ассеты в _source/. Запуск: node tools/fetch_assets.mjs [группа ...]
// Группы: characters gestures clips props textures audio misc
import fs from 'node:fs'; import path from 'node:path';
const OUT = '_source', UA = { 'User-Agent': 'asset-fetch' };
const RB = 'https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/master/Assets/';
const M2M = 'https://raw.githubusercontent.com/Mesh2Motion/mesh2motion-app/main/static/assets/human/';
const OGA = 'https://opengameart.org/sites/default/files/', GF = 'https://raw.githubusercontent.com/google/fonts/main/ofl/';
const CHARS = ['Adults/Male_Adult_07','Adults/Male_Adult_04','Adults/Male_Adult_10','Adults/Male_Adult_13','Adults/Male_Adult_18','Professions/Business_Male_02','Professions/Business_Male_04'];
const GEST = { all_animations_max_motextr_static: ['m_idle_neutral_01','m_idle_breathe_01','m_idle_touch_face_01','m_idle_look_around_01','m_idle_nervous_01','m_idle_angry_01','m_gestic_talk_neutral_01','m_gestic_talk_cool','m_gestic_talk_relaxed_01','m_gestic_listen_neutral_01','m_gestic_shrug_01','m_gestic_thoughtful_01','m_work_table'],
  all_animations_max_motextr_xy: ['m_walk_neutral_01','m_walk_cool_01','m_run_neutral_01'], all_animations_max_motextr_xyz: ['m_gestic_talk_angry_01'] };
const CLIPS = 'crouch-idle crouch-walk death-a death-b death-c death-d death-spin-rm dodge-back dodge-left dodge-right hit-chest hit-head hit-knockback jog jump-air jump-land jump-start jump-running laytoidle pistol-aim-down pistol-aim-neutral pistol-aim-up pistol-fire pistol-idle-aim pistol-idle pistol-prone pistol-reload pistol-reload-2 pistol-shoot pistol-walk rifle-fire rifle-idle rifle-reload rifle-run rifle-walk roll run-stealth slide slide-start slide-exit sprint strafe-left strafe-right walk walk-backwards walk-cautious walk-formal walk-injured weapon-draw two-handed-horizontal-swing two-handed-overhead-slam melee-hook idle-hurt freefall interact kneel'.split(' ');
const PROPS = 'service_pistol modular_urban_apartments_facade modular_factory_facade modular_fire_escape street_lamp_01 covered_car metal_trash_can trashbag fire_hydrant exterior_aircon_unit modular_chainlink_fence korean_public_payphone_01 water_manhole_cover wooden_crate_02 plastic_crate_01 modular_pipes utility_box_01 power_box_01 rollershutter_door security_light barrel_03 cardboard_box_01 propane_tank concrete_road_barrier_02 modular_electric_cables modular_airduct_rectangular_01 modular_metal_gutter bar_chair_round_01 wine_bottles_01 sofa_02 small_wooden_table_01 painted_wooden_chair_01 television_02 boombox dartboard ceiling_fan hanging_industrial_lamp fancy_picture_frame_02 cigarette_pack baseball_bat wooden_display_shelves_01 wall_clock standing_chalkboard_01 street_rat'.split(' ');
const TEX = 'worn_asphalt asphalt_02 concrete_pavement brick_wall_09 dark_brick_wall painted_brick worn_plaster_wall old_wood_floor concrete_wall_008 rusty_metal_02 dirty_tiles painted_metal_shutter'.split(' ');
const jobs = []; const add = (u, f) => jobs.push([u, path.join(OUT, f)]);
async function list(repo, branch, dir) {
  const s = await (await fetch(`https://github.com/${repo}/tree/${branch}/${dir}`, { headers: { Accept: 'application/json' } })).text();
  let it; try { const p = JSON.parse(s).payload; it = (p.tree || p.codeViewTreeRoute?.tree)?.items } catch {}
  if (!it) { const m = s.match(/"items":(\[.*?\])/); it = m ? JSON.parse(m[1]) : [] }
  return it.map(x => x.name);
}
const groups = {
  async characters() { await Promise.all(CHARS.map(async c => { const n = c.split('/')[1];
    for (const t of await list('microsoft/Microsoft-Rocketbox', 'master', `Assets/Avatars/${c}/Textures`)) add(`${RB}Avatars/${c}/Textures/${t}`, `characters/${n}/${t}`);
    for (const e of [`${n}.fbx`, `${n}_facial.fbx`]) add(`${RB}Avatars/${c}/Export/${e}`, `characters/${n}/${e}`); })); },
  async gestures() { await Promise.all(Object.entries(GEST).map(async ([d, names]) => { const all = await list('microsoft/Microsoft-Rocketbox', 'master', `Assets/Animations/${d}`);
    for (const n of names) { const f = all.find(x => x.startsWith(n + '.')); f ? add(`${RB}Animations/${d}/${f}`, `gestures/${n}.fbx`) : console.log('нет клипа', n); } })); },
  async clips() { for (const c of CLIPS) add(`${M2M}animations/${c}.glb`, `clips/${c}.glb`); add(`${M2M}model.glb`, 'clips/_model.glb'); add(OGA + 'universal_animation_librarystandard.zip', 'ual/ual.zip'); },
  async props() { await Promise.all(PROPS.map(async p => { const g = (await (await fetch('https://api.polyhaven.com/files/' + p, { headers: UA })).json()).gltf['1k'].gltf;
    add(g.url, `props/${p}/${p}.gltf`); for (const [k, v] of Object.entries(g.include || {})) add(v.url, `props/${p}/${k}`); })); },
  async textures() { await Promise.all(TEX.map(async p => { const g = (await (await fetch('https://api.polyhaven.com/files/' + p, { headers: UA })).json()).gltf['2k'].gltf;
    for (const [k, v] of Object.entries(g.include || {})) if (!k.endsWith('.bin')) add(v.url, `textures/${p}/${path.basename(k)}`); }));
    const h = await (await fetch('https://api.polyhaven.com/files/cobblestone_street_night', { headers: UA })).json(); add(h.hdri['2k'].hdr.url, 'textures/night.hdr'); },
  async audio() { for (const f of ['amb_rain_loop_1.ogg', 'rain-gutter-loop_0.mp3', 'CoffeeBlack.ogg', 'Noire%20Crime%20Time.ogg', 'Prepared%20SFX%20Library.7z']) add(OGA + f, 'audio/' + decodeURIComponent(f).replace(/ /g, '_')); },
  // Мелкие звуки: шаги, стекло, удары, перезарядка. Все CC0.
  async foley() { for (const f of ['clipload1.wav', 'clipload2.wav', 'singlebullet1.wav', 'glass_breaking.wav', '10_clicks_and_switches.zip', 'sfx_breaking_and_falling.zip', '25-CC0-bang-sfx.zip', 'Fantozzi-footsteps.7z', '100-CC0-SFX_0.zip', 'reload.wav', 'shotgunsounds.zip', 'heartbeat_slow_0.wav', 'independent_nu_ljudbank-hits_and_punches.7z']) add(OGA + f, 'foley/' + f); },
  async misc() { add(OGA + 'Benelli%20M1.blend', 'weapons/benelli.blend'); add(GF + 'oswald/Oswald%5Bwght%5D.ttf', 'fonts/Oswald.ttf'); add(GF + 'pacifico/Pacifico-Regular.ttf', 'fonts/Pacifico.ttf'); add(GF + 'oswald/OFL.txt', 'fonts/Oswald-OFL.txt'); add(GF + 'pacifico/OFL.txt', 'fonts/Pacifico-OFL.txt'); },
};
const want = process.argv.slice(2); await Promise.all(Object.keys(groups).filter(g => !want.length || want.includes(g)).map(g => groups[g]()));
let bytes = 0, bad = 0, i = 0;
await Promise.all(Array.from({ length: 8 }, async () => { while (i < jobs.length) { const [u, f] = jobs[i++];
  if (fs.existsSync(f)) { bytes += fs.statSync(f).size; continue; }
  for (let k = 0; ; k++) { try { const r = await fetch(u, { headers: UA }); if (!r.ok) throw Error(r.status); const b = Buffer.from(await r.arrayBuffer());
      fs.mkdirSync(path.dirname(f), { recursive: true }); fs.writeFileSync(f, b); bytes += b.length; break; }
    catch (e) { if (k == 2) { bad++; console.log('ОШИБКА', e.message, u); break; } } } } }));
console.log(want.join(' ') || 'всё', 'файлов', jobs.length, 'ошибок', bad, 'всего', (bytes / 1e6).toFixed(0) + ' МБ');
