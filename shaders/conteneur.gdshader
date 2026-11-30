// Tôle peinte de conteneur maritime, usée : peinture teintée (couleur franche délavée), plaques de rouille,
// coulures sous le toit, éclats, crasse en bas. UV du modèle en mètres (tools/blender/build_fret.py).
shader_type spatial;
render_mode cull_disabled;

uniform vec3 teinte : source_color = vec3(0.6, 0.25, 0.18);
uniform float delave : hint_range(0.0, 1.0) = 0.25;     // peinture passée au soleil
uniform float rouille : hint_range(0.0, 1.0) = 0.45;    // quantité de rouille
uniform float graine = 0.0;                              // décalage de l'usure d'un conteneur à l'autre
uniform float hauteur = 2.59;
uniform float relief : hint_range(0.0, 3.0) = 1.3;

uniform sampler2D detail_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;   // container_side
uniform sampler2D detail_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rouille_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;  // rusty_painted_metal
uniform sampler2D rouille_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D usure : filter_linear_mipmap, repeat_enable;                                  // R plaques, G coulures, B éclats

varying float h;

void vertex() {
	h = VERTEX.y;
}

void fragment() {
	vec2 uv = UV + vec2(graine * 0.37, graine * 0.21);
	vec3 m = texture(usure, uv / 1.5).rgb;
	float coul = texture(usure, vec2(uv.x / 2.4, 0.02 + 0.9 * clamp(1.0 - h / hauteur, 0.0, 1.0))).g;
	float haut = smoothstep(hauteur - 0.9, hauteur - 0.05, h);
	float bas = 1.0 - smoothstep(0.05, 0.7, h);

	// peinture : couleur franche, délavée, avec le grain et les nuances de la tôle d'origine
	vec3 d = texture(detail_alb, uv * 0.42).rgb;
	float lum = dot(d, vec3(0.3, 0.55, 0.15));
	vec3 peint = mix(teinte, vec3(dot(teinte, vec3(0.33))), delave) * (0.55 + 0.6 * lum);
	peint = mix(peint, peint * vec3(1.06, 1.02, 0.94), m.r * 0.5);          // jaunissement irrégulier

	// rouille : plaques + bords (haut/bas) + coulures depuis le toit + éclats
	float r = smoothstep(0.5, 1.05, m.r * 0.85 + rouille * 0.3 + haut * 0.4 + bas * 0.5 - 0.25);
	float c = smoothstep(0.25, 0.8, coul) * (0.35 + rouille) * (0.4 + 0.6 * (1.0 - bas));
	float e = smoothstep(0.35, 0.7, m.b) * (0.5 + rouille);
	vec3 ra = texture(rouille_alb, uv * 0.5).rgb;
	vec3 rouille_c = mix(vec3(0.13, 0.07, 0.04), vec3(0.3, 0.15, 0.07), ra.r) * (0.75 + 0.35 * ra.g);
	vec3 col = mix(peint, rouille_c, clamp(r, 0.0, 1.0));
	col = mix(col, col * vec3(0.55, 0.42, 0.33), c * 0.85);                  // coulures brunes
	col = mix(col, rouille_c * 0.8, e * 0.9);
	col *= mix(1.0, 0.45, bas * 0.8);                                        // crasse et boue en bas
	ALBEDO = col;

	float rr = clamp(r + e, 0.0, 1.0);
	ROUGHNESS = mix(0.48 + 0.25 * lum, 0.92, rr);
	METALLIC = 0.0;
	SPECULAR = mix(0.5, 0.3, rr);
	vec3 n1 = texture(detail_nrm, uv * 0.42).rgb;
	vec3 n2 = texture(rouille_nrm, uv * 0.5).rgb;
	NORMAL_MAP = mix(n1, n2, rr);
	NORMAL_MAP_DEPTH = relief * (1.0 + rr);
}
