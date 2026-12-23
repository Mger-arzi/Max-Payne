shader_type spatial;
// Мокрый асфальт: лужи по маске, круги от капель, влажная плёнка на остальном.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D puddle_tex : filter_linear_mipmap, repeat_enable;
uniform float tile = 0.4;
uniform float wet = 1.0;
uniform float puddles = 0.5;
uniform float rain = 1.0;
uniform vec3 tint : source_color = vec3(1.0);
varying vec3 wpos;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

vec2 ripple(vec2 p, float t) {
	vec2 cell = floor(p);
	float h = hash(cell);
	float phase = fract(t * (0.8 + h * 0.5) + h * 7.0);
	vec2 d = fract(p) - vec2(0.3) - 0.4 * vec2(hash(cell + 3.7), hash(cell + 9.1));
	float r = length(d);
	float wave = sin((r - phase * 0.45) * 60.0) * smoothstep(0.07, 0.0, abs(r - phase * 0.45)) * (1.0 - phase);
	return d / max(r, 0.001) * wave;
}

void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	vec2 uv = wpos.xz * tile;
	vec3 a = texture(albedo_tex, uv).rgb * tint;
	vec3 n = texture(normal_tex, uv).rgb;
	vec3 arm = texture(arm_tex, uv).rgb;
	float m = texture(puddle_tex, wpos.xz * 0.055).r * 0.75 + texture(puddle_tex, wpos.xz * 0.21).r * 0.25;
	float level = m + (a.r - 0.25) * -0.25;
	float pud = smoothstep(0.98 - puddles, 1.07 - puddles, level) * wet;
	float mirror = smoothstep(0.45, 1.0, pud);
	vec2 rp = vec2(0.0);
	if (pud > 0.05 && rain > 0.0) {
		rp = ripple(wpos.xz * 5.0, TIME) + ripple(wpos.xz * 3.7 + 17.0, TIME * 1.13);
	}
	vec3 flat_n = vec3(0.5 + rp * 0.16 * rain, 1.0);
	NORMAL_MAP = mix(n, flat_n, pud);
	NORMAL_MAP_DEPTH = mix(1.0, 0.8, pud);
	// Лужа отражает сильнее настоящей воды: так читается неон.
	// Рассеянный свет падает от сухого края к воде без скачка, иначе по берегу идёт светлая кайма.
	float metal = 0.9 * mirror;
	ALBEDO = mix(a * mix(1.0, 0.6, wet), vec3(0.027, 0.029, 0.033), mirror) / (1.0 - metal);
	ROUGHNESS = mix(arm.g * mix(1.0, 0.5, wet), 0.035, pud);
	AO = mix(arm.r, 1.0, pud);
	AO_LIGHT_AFFECT = 0.3;
	METALLIC = metal;
	SPECULAR = 0.5;
}
