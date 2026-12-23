// Собирает сжатые клипы Mesh2Motion (EXT_meshopt_compression) в один обычный GLB.
// node tools/unpack_clips.mjs <папка с пакетом meshoptimizer>
import fs from 'node:fs'; import path from 'node:path'; import { pathToFileURL } from 'node:url';
const { MeshoptDecoder } = await import(pathToFileURL(path.join(process.argv[2], 'node_modules/meshoptimizer/index.js')).href).then(m => m.MeshoptDecoder ? m : m.default);
await MeshoptDecoder.ready;
const SRC = '_source/clips', OUT = 'assets/animations/combat_clips.glb';
const N = { SCALAR: 1, VEC2: 2, VEC3: 3, VEC4: 4, MAT4: 16 };
function open(f) { const b = fs.readFileSync(f), L = b.readUInt32LE(12), j = JSON.parse(b.toString('utf8', 20, 20 + L)); const bin = b.subarray(20 + L + 8);
  const views = (j.bufferViews || []).map(v => { const x = v.extensions?.EXT_meshopt_compression; if (!x) return { d: bin.subarray(v.byteOffset || 0, (v.byteOffset || 0) + v.byteLength), s: v.byteStride };
    const out = new Uint8Array(x.count * x.byteStride); MeshoptDecoder.decodeGltfBuffer(out, x.count, x.byteStride, bin.subarray(x.byteOffset || 0, (x.byteOffset || 0) + x.byteLength), x.mode, x.filter); return { d: out, s: x.byteStride }; });
  const acc = i => { const a = j.accessors[i], n = N[a.type], v = views[a.bufferView], dv = new DataView(v.d.buffer, v.d.byteOffset, v.d.byteLength); const [sz, get, div] = { 5126: [4, 'getFloat32', 1], 5123: [2, 'getUint16', 65535], 5122: [2, 'getInt16', 32767], 5121: [1, 'getUint8', 255], 5120: [1, 'getInt8', 127] }[a.componentType];
    const st = v.s || n * sz, r = new Float32Array(a.count * n); for (let e = 0; e < a.count; e++) for (let c = 0; c < n; c++) { let q = dv[get]((a.byteOffset || 0) + e * st + c * sz, true); r[e * n + c] = a.normalized ? Math.max(q / div, -1) : q; } return r; };
  return { j, acc }; }
const HUMAN = { root: 'Root', pelvis: 'Hips', spine_01: 'Spine', spine_02: 'Chest', spine_03: 'UpperChest', neck_01: 'Neck', head: 'Head' };
for (const [a, b] of [['l', 'Left'], ['r', 'Right']]) { for (const [x, y] of Object.entries({ clavicle: 'Shoulder', upperarm: 'UpperArm', lowerarm: 'LowerArm', hand: 'Hand', thigh: 'UpperLeg', calf: 'LowerLeg', foot: 'Foot', ball: 'Toes' })) HUMAN[x + '_' + a] = b + y;
  for (const [x, y] of Object.entries({ thumb: 'Thumb', index: 'Index', middle: 'Middle', ring: 'Ring', pinky: 'Little' })) ['01', '02', '03'].forEach((n, i) => HUMAN[x + '_' + n + '_' + a] = b + y + (x == 'thumb' ? ['Metacarpal', 'Proximal', 'Distal'] : ['Proximal', 'Intermediate', 'Distal'])[i]); }
const files = fs.readdirSync(SRC).filter(f => f.endsWith('.glb') && f[0] != '_'); const base = open(path.join(SRC, files[0]));
const chunks = []; let off = 0; const g = { asset: { version: '2.0', generator: 'migraine' }, scene: 0, scenes: [], nodes: [], skins: [], animations: [], accessors: [], bufferViews: [], buffers: [] };
function put(arr, type) { const b = Buffer.from(arr.buffer, arr.byteOffset, arr.byteLength); g.bufferViews.push({ buffer: 0, byteOffset: off, byteLength: b.length }); chunks.push(b); off += b.length; const n = N[type];
  const a = { bufferView: g.bufferViews.length - 1, componentType: 5126, count: arr.length / n, type }; if (type == 'SCALAR') { a.min = [arr[0]]; a.max = [arr[arr.length - 1]]; } g.accessors.push(a); return g.accessors.length - 1; }
g.nodes = base.j.nodes.map(n => { const c = { ...n }; delete c.mesh; delete c.skin; delete c.extensions; return c; }); g.scenes = base.j.scenes;
const sk = base.j.skins?.[0]; if (sk) { const s = { joints: sk.joints, name: 'human' }; if (sk.skeleton != null) s.skeleton = sk.skeleton; if (sk.inverseBindMatrices != null) s.inverseBindMatrices = put(base.acc(sk.inverseBindMatrices), 'MAT4'); g.skins = [s]; } else delete g.skins;
const idx = Object.fromEntries(g.nodes.map((n, i) => [n.name, i]));
for (const f of files) { const s = open(path.join(SRC, f)); const a = s.j.animations[0], out = { name: f.replace('.glb', '').replace(/-/g, '_'), channels: [], samplers: [] }; const cache = {};
  for (const c of a.channels) { const t = idx[s.j.nodes[c.target.node].name]; if (t == null || c.target.path == 'scale') continue; const sm = a.samplers[c.sampler];
    const inp = cache[sm.input] ??= put(s.acc(sm.input), 'SCALAR'); let v = s.acc(sm.output); if (c.target.path == 'rotation') for (let i = 0; i < v.length; i += 4) { const l = Math.hypot(v[i], v[i + 1], v[i + 2], v[i + 3]) || 1; for (let k = 0; k < 4; k++) v[i + k] /= l; }
    out.samplers.push({ input: inp, output: put(v, c.target.path == 'rotation' ? 'VEC4' : 'VEC3'), interpolation: sm.interpolation || 'LINEAR' }); out.channels.push({ sampler: out.samplers.length - 1, target: { node: t, path: c.target.path } }); }
  g.animations.push(out); }
g.nodes.forEach(n => n.name = HUMAN[n.name] || n.name);
g.buffers = [{ byteLength: off }]; let js = Buffer.from(JSON.stringify(g)); js = Buffer.concat([js, Buffer.alloc((4 - js.length % 4) % 4, 32)]); const bin = Buffer.concat(chunks);
const h = Buffer.alloc(20); h.write('glTF'); h.writeUInt32LE(2, 4); h.writeUInt32LE(28 + js.length + bin.length, 8); h.writeUInt32LE(js.length, 12); h.writeUInt32LE(0x4E4F534A, 16); const h2 = Buffer.alloc(8); h2.writeUInt32LE(bin.length, 0); h2.writeUInt32LE(0x004E4942, 4);
fs.mkdirSync(path.dirname(OUT), { recursive: true }); fs.writeFileSync(OUT, Buffer.concat([h, js, h2, bin])); console.log('клипов', g.animations.length, 'узлов', g.nodes.length, 'skin', !!sk, (off / 1e6).toFixed(1) + ' МБ');
console.log('корни', g.scenes[0].nodes.map(i => g.nodes[i].name + JSON.stringify(g.nodes[i].rotation || '') + JSON.stringify(g.nodes[i].scale || '')).join(), 'pelvis', g.nodes.map(n => n.name).filter(n => !Object.values(HUMAN).includes(n)).join());
