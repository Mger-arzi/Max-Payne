// Пишет настройки импорта (ретаргет на SkeletonProfileHumanoid, зацикливание). node tools/write_imports.mjs
import fs from 'node:fs';
// При перезаписи настроек сохраняем uid, иначе Godot теряет ссылки между ресурсами.
const keepUid = (f, t) => {
  if (f.endsWith('.import') && fs.existsSync(f)) { const uid = fs.readFileSync(f, 'utf8').match(/^uid=.*$/m); if (uid) t = t.replace(/^(type=.*)$/m, '$1\n' + uid[0]); }
  fs.writeFileSync(f, t);
};
const F = ['Thumb', 'Index', 'Middle', 'Ring', 'Little']; const B = ['Root', 'Hips', 'Spine', 'Chest', 'UpperChest', 'Neck', 'Head', 'LeftEye', 'RightEye', 'Jaw'];
for (const s of ['Left', 'Right']) { B.push(...['Shoulder', 'UpperArm', 'LowerArm', 'Hand', 'UpperLeg', 'LowerLeg', 'Foot', 'Toes'].map(x => s + x)); F.forEach((f, i) => (i ? ['Proximal', 'Intermediate', 'Distal'] : ['Metacarpal', 'Proximal', 'Distal']).forEach(j => B.push(s + f + j))); }
fs.mkdirSync('assets/rig', { recursive: true });
const map = (file, bones) => keepUid(file, `[gd_resource type="BoneMap" load_steps=2 format=3]\n\n[sub_resource type="SkeletonProfileHumanoid" id="p"]\n\n[resource]\nprofile = SubResource("p")\n${B.map(b => `bone_map/${b} = &"${bones.includes(b) ? b : ''}"`).join('\n')}\n`);
map('assets/rig/character_map.tres', B); map('assets/rig/clips_map.tres', B.filter(b => !['LeftEye', 'RightEye', 'Jaw'].includes(b)));
const node = (path, m, extra = '') => `"nodes": {\n"PATH:${path}": {\n"retarget/bone_map": Resource("res://assets/rig/${m}.tres"),\n"retarget/bone_renamer/unique_node/skeleton_name": "GeneralSkeleton",\n"retarget/rest_fixer/retarget_method": 1,\n"retarget/rest_fixer/fix_silhouette/enable": true,\n"retarget/rest_fixer/fix_silhouette/filter": Array[StringName]([&"LeftFoot", &"RightFoot", &"LeftToes", &"RightToes"]),\n"retarget/remove_tracks/unmapped_bones": 0${extra}\n}\n}`;
const write = (file, importer, type, sub, params = '') => keepUid(file + '.import', `[remap]\n\nimporter="${importer}"\nimporter_version=1\ntype="${type}"\n\n[deps]\n\nsource_file="res://${file}"\n\n[params]\n\n${params}_subresources={\n${sub}\n}\n`);
for (const id of fs.readdirSync('assets/characters')) write(`assets/characters/${id}/${id}.glb`, 'scene', 'PackedScene', node('Skeleton3D', 'character_map'), 'meshes/generate_lods=true\nmeshes/create_shadow_meshes=true\nanimation/import=false\n');
const loops = 'crouch_idle crouch_walk freefall idle_hurt jog jump_air pistol_idle pistol_idle_aim pistol_prone pistol_walk rifle_idle rifle_run rifle_walk run_stealth slide sprint strafe_left strafe_right walk walk_backwards walk_cautious walk_formal walk_injured kneel'.split(' ');
const anims = l => `"animations": {\n${l.map(a => `"${a}": {\n"settings/loop_mode": 1\n}`).join(',\n')}\n}`;
write('assets/animations/combat_clips.glb', 'animation_library', 'AnimationLibrary', anims(loops) + ',\n' + node('Armature/Skeleton3D', 'clips_map'));
const gest = 'idle_neutral_01 idle_breathe_01 idle_nervous_01 idle_angry_01 idle_look_around_01 gestic_talk_neutral_01 gestic_talk_cool gestic_talk_relaxed_01 gestic_talk_angry_01 gestic_listen_neutral_01 walk_neutral_01 walk_cool_01 run_neutral_01 work_table'.split(' ');
write('assets/animations/gestures.glb', 'animation_library', 'AnimationLibrary', anims(gest) + ',\n' + node('Skeleton3D', 'character_map'));
// Текстуры: сжатие для видеопамяти и мип-уровни сразу, без догадок редактора.
import path from 'node:path';
const walk = d => fs.readdirSync(d, { withFileTypes: true }).flatMap(e => e.isDirectory() ? walk(path.posix.join(d, e.name)) : [path.posix.join(d, e.name)]);
const all = walk('assets');
for (const f of all.filter(f => /\.(png|jpg)$/.test(f) && !f.startsWith('assets/ui'))) { const n = /_nor_|_normal/.test(f);
  keepUid(f + '.import', `[remap]\n\nimporter="texture"\nimporter_version=1\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="res://${f}"\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=false\ncompress/normal_map=${n ? 1 : 2}\nmipmaps/generate=true\nroughness/mode=${n ? 1 : 0}\nprocess/size_limit=${/props\//.test(f) ? 1024 : 0}\ndetect_3d/compress_to=0\n`); }
// Реквизит: развёртка для запечённого света, LOD и теневые сетки.
for (const f of all.filter(f => /assets\/(props|weapons)\/.*\.(gltf|glb)$/.test(f))) { const lm = f.includes('/props/');
  keepUid(f + '.import', `[remap]\n\nimporter="scene"\nimporter_version=1\ntype="PackedScene"\n\n[deps]\n\nsource_file="res://${f}"\n\n[params]\n\nmeshes/generate_lods=true\nmeshes/create_shadow_meshes=true\nmeshes/light_baking=${lm ? 2 : 1}\nmeshes/lightmap_texel_size=0.12\nanimation/import=false\n`); }
