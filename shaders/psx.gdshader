shader_type spatial;
render_mode unshaded, cull_back;

// PSX-шейдер: привязка вершин к сетке (дрожание), аффинные текстуры,
// постеризация цвета, туман и простое освещение лампами.

uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float density = 1.0;          // повторов текстуры на метр
uniform float snap_res = 120.0;       // меньше = сильнее дрожание вершин
uniform float affine_amount = 1.0;
uniform float emit = 0.0;             // самосвечение (лампы)
uniform vec4 emit_color : source_color = vec4(1.0, 0.95, 0.8, 1.0);

uniform vec4 ambient : source_color = vec4(0.12, 0.13, 0.12, 1.0);
uniform vec3 lamp1_pos = vec3(0.0, 2.35, 0.0);
uniform vec4 lamp1_color : source_color = vec4(0.85, 0.95, 0.85, 1.0);
uniform float lamp1_range = 6.5;
uniform float lamp1_level = 1.0;      // мерцание 0..1
uniform vec3 lamp2_pos = vec3(0.6, 1.05, -0.6);
uniform vec4 lamp2_color : source_color = vec4(1.0, 0.75, 0.4, 1.0);
uniform float lamp2_range = 2.6;
uniform float lamp2_level = 1.0;

uniform vec4 fog_color : source_color = vec4(0.015, 0.02, 0.018, 1.0);
uniform float fog_start = 2.5;
uniform float fog_end = 11.0;
uniform float colors = 31.0;

varying vec2 v_uv;
varying float v_w;
varying vec3 v_world;
varying vec3 v_nrm;

void vertex() {
	vec3 an = abs(NORMAL);
	vec2 uv_obj;
	if (an.y > an.x && an.y > an.z) {
		uv_obj = VERTEX.xz;
	} else if (an.x > an.z) {
		uv_obj = VERTEX.zy;
	} else {
		uv_obj = VERTEX.xy;
	}
	vec2 base_uv = uv_obj * density;

	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float w = max(clip.w, 0.001);
	vec3 ndc = clip.xyz / w;
	ndc.xy = floor(ndc.xy * snap_res + 0.5) / snap_res;
	POSITION = vec4(ndc * w, w);

	v_w = w;
	v_uv = mix(base_uv, base_uv * w, affine_amount);
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 uv = mix(v_uv, v_uv / max(v_w, 0.001), affine_amount);
	vec3 col = texture(albedo_tex, uv).rgb * tint.rgb;

	vec3 l1 = lamp1_pos - v_world;
	float d1 = length(l1);
	float a1 = clamp(1.0 - d1 / lamp1_range, 0.0, 1.0);
	float n1 = max(dot(v_nrm, l1 / max(d1, 0.001)), 0.0) * 0.6 + 0.4;
	vec3 light = ambient.rgb + lamp1_color.rgb * a1 * a1 * n1 * 1.5 * lamp1_level;

	vec3 l2 = lamp2_pos - v_world;
	float d2 = length(l2);
	float a2 = clamp(1.0 - d2 / lamp2_range, 0.0, 1.0);
	float n2 = max(dot(v_nrm, l2 / max(d2, 0.001)), 0.0) * 0.7 + 0.3;
	light += lamp2_color.rgb * a2 * a2 * n2 * 1.3 * lamp2_level;

	col *= light;
	col += emit_color.rgb * emit;

	float f = clamp((v_w - fog_start) / (fog_end - fog_start), 0.0, 1.0);
	col = mix(col, fog_color.rgb, f);

	col = floor(col * colors + 0.5) / colors;
	ALBEDO = col;
}
