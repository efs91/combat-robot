shader_type canvas_item;
render_mode unshaded;

uniform sampler2D carte : filter_nearest, repeat_disable;
uniform sampler2D herbe : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D foret : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D boue : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D sable : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D neige : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D chemin : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D pave : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D eau : source_color, filter_linear_mipmap, repeat_enable;
uniform vec2 origine;
uniform vec2 etendue;
uniform float temps;

const int FORET = 1;
const int EAU = 2;
const int CHEMIN = 3;
const int VILLE = 4;
const int MUR = 5;
const int SABLE = 7;
const int NEIGE = 8;
const int BOUE = 9;
const int INCONNU = 255;
const vec3 BROUILLARD = vec3(0.055, 0.084, 0.104);

ivec2 case_carte(ivec2 p, ivec2 dimensions) {
	p = clamp(p, ivec2(0), dimensions - ivec2(1));
	return ivec2(round(texelFetch(carte, p, 0).rg * 255.0));
}

vec3 sol(ivec2 cell, vec2 uv) {
	if (cell.y == 4 || cell.y == 5) {
		bool forge = cell.y == 4;
		if (cell.x == CHEMIN || cell.x == VILLE || cell.x == MUR) {
			vec3 pierre = texture(pave, uv * 1.48).rgb;
			return mix(pierre, forge ? vec3(0.82, 0.45, 0.24) : vec3(0.92, 0.84, 0.99), 0.51);
		}
		if (forge) {
			return texture(sable, uv * 0.82).rgb * vec3(0.72, 0.49, 0.46) + vec3(0.08, 0.04, 0.09);
		}
		return mix(texture(neige, uv * 0.71).rgb, vec3(0.40, 0.35, 0.77), 0.56);
	}
	if (cell.x == VILLE || cell.x == MUR) {
		vec3 pierre = texture(pave, uv * 1.48).rgb;
		vec3 ton = cell.y == 3 ? vec3(0.72, 0.72, 0.76) : vec3(0.79, 0.67, 0.49);
		return mix(pierre, ton, cell.y == 3 ? 0.39 : 0.24);
	}
	if (cell.x == CHEMIN) {
		vec3 piste = texture(chemin, uv).rgb;
		if (cell.y == 3) {
			return mix(piste, vec3(0.71, 0.71, 0.77), 0.53);
		}
		return piste;
	}
	if (cell.x == SABLE || cell.y == 2) {
		vec3 dunes = texture(sable, uv * 0.82).rgb;
		vec3 grain = texture(sable, vec2(-uv.y, uv.x) * 0.49).rgb;
		return mix(dunes, grain, 0.29);
	}
	if (cell.x == NEIGE || cell.y == 3) {
		return mix(texture(neige, uv * 0.71).rgb, vec3(0.84, 0.90, 0.95), 0.24);
	}
	if (cell.x == BOUE || cell.y == 1) {
		return texture(boue, uv).rgb;
	}
	if (cell.x == FORET) {
		return texture(foret, uv).rgb;
	}
	vec3 brins = texture(herbe, uv * 0.84).rgb;
	vec3 meche = texture(herbe, vec2(-uv.y, uv.x) * 0.46).rgb;
	return mix(brins, meche, 0.23);
}

float couverture(ivec4 cases, vec4 poids, int type) {
	vec4 matches = mix(vec4(0.0), vec4(1.0), equal(cases, ivec4(type)));
	return dot(matches, poids);
}

vec3 surface(ivec2 a, ivec2 b, ivec2 c, ivec2 d, vec4 poids, vec2 p) {
	vec2 uv = p * 0.20;
	vec3 terrain;
	if (a == b && a == c && a == d) {
		terrain = sol(a, uv);
	} else {
		terrain = sol(a, uv) * poids.x + sol(b, uv) * poids.y;
		terrain += sol(c, uv) * poids.z + sol(d, uv) * poids.w;
	}
	ivec4 types = ivec4(a.x, b.x, c.x, d.x);
	float mouille = couverture(types, poids, EAU);
	if (mouille > 0.01) {
		vec2 reflet = p * 0.155 + vec2(temps * 0.012, -temps * 0.005);
		vec3 lac = texture(eau, reflet).rgb;
		vec3 rides = texture(eau, p * 0.087 + vec2(-temps * 0.008, temps * 0.009)).rgb;
		lac = mix(lac, rides, 0.25);
		float marais = couverture(ivec4(a.y, b.y, c.y, d.y), poids, 1);
		float froid = couverture(ivec4(a.y, b.y, c.y, d.y), poids, 3);
		lac = mix(lac, lac * vec3(0.83, 1.05, 0.77), marais * 0.72);
		lac = mix(lac, lac * vec3(0.80, 0.98, 1.24) + vec3(0.08, 0.07, 0.10), froid * 0.70);
		float lave = couverture(ivec4(a.y, b.y, c.y, d.y), poids, 4);
		lac = mix(lac, vec3(1.0, 0.12 + lac.b * 0.46, 0.025), lave);
		float bord = smoothstep(0.41, 0.51, mouille) * (1.0 - smoothstep(0.55, 0.91, mouille));
		float clapot = 0.57 + 0.43 * sin(dot(p, vec2(1.75, 1.16)) + temps * 1.5);
		vec3 ecume = mix(vec3(0.60, 0.89, 0.72), vec3(0.74, 0.93, 1.0), froid);
		ecume = mix(ecume, vec3(1.0, 0.84, 0.28), lave);
		vec3 rive = mix(lac, ecume, bord * (0.39 + 0.26 * clapot));
		terrain = mix(terrain, rive, smoothstep(0.40, 0.62, mouille));
	}
	return mix(terrain, BROUILLARD, smoothstep(0.0, 0.65, couverture(types, poids, INCONNU)));
}

void fragment() {
	vec2 p = origine + UV * etendue;
	ivec2 dimensions = textureSize(carte, 0);
	vec3 couleur = BROUILLARD;
	if (all(greaterThanEqual(p, vec2(0.0))) && all(lessThan(p, vec2(dimensions)))) {
		vec2 voisins = p - vec2(0.5);
		ivec2 coin = ivec2(floor(voisins));
		vec2 f = fract(voisins);
		vec2 ondulation = vec2(sin(p.y * 4.2 + sin(p.x * 2.8)), sin(p.x * 3.9 - sin(p.y * 3.2)));
		vec2 k = smoothstep(vec2(0.09), vec2(0.91), f + ondulation * 0.085);
		vec4 poids = vec4((1.0 - k.x) * (1.0 - k.y), k.x * (1.0 - k.y), (1.0 - k.x) * k.y, k.x * k.y);
		ivec2 a = case_carte(coin, dimensions);
		ivec2 b = case_carte(coin + ivec2(1, 0), dimensions);
		ivec2 c = case_carte(coin + ivec2(0, 1), dimensions);
		ivec2 d = case_carte(coin + ivec2(1, 1), dimensions);
		couleur = surface(a, b, c, d, poids, p);
	}
	COLOR = vec4(couleur, 1.0);
}
