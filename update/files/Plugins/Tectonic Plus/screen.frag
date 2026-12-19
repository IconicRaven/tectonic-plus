// TECTONIC SCREEN 1
// What the picture looks like on the way to the display: colors that pop, and the
// screens of older handhelds. The pixels of the game are squares, and the lines of a grid
// always fall between two of them. Whatever is drawn finer than that keeps all its detail.

#ifdef GLSLES
	precision highp float;
#endif

uniform sampler2D texture;
uniform vec2 sourceSize;
uniform vec2 texSizeInv;
uniform vec2 targetScale;
varying vec2 v_texCoord;

const vec3 LUMA = vec3(0.299, 0.587, 0.114);

vec3 at(vec2 spot)
{
	return texture2D(texture, (spot + 0.5) * texSizeInv).rgb;
}

// The picture in one spot, without the dots below in its last row
vec3 pixel(vec2 spot)
{
	spot = clamp(floor(spot), vec2(0.0), sourceSize - 1.0);
	if (spot.y > sourceSize.y - 1.5 && spot.x < 9.0) spot.y -= 1.0;
	return at(spot);
}

// Settings come in as dots in the last row of the picture, after one that's always white.
// Each has three of their bits: red, green and blue. Comparing them with the white one
// keeps them readable during fades.
vec3 dots3(float place, float white)
{
	return step(white * 0.5, at(vec2(place, sourceSize.y - 1.0)));
}

float bright(vec3 color) { return dot(color, LUMA); }

vec3 saturate(vec3 color, float amount) { return mix(vec3(bright(color)), color, amount); }

vec3 curve(vec3 color, float amount) { color = clamp(color, 0.0, 1.0); return mix(color, color * color * (3.0 - 2.0 * color), amount); }

// Colors that pop: 1 Vivid, 2 Bold, 3 Golden, 4 Crystal, 5 Glow, 6 Color-blind help, 7 Night dim
vec3 pop(vec3 color, float kind, float part)
{
	if (kind < 0.5) return color;
	vec3 made;
	if (kind < 1.5) made = curve(saturate(color, 1.45), 0.25);
	else if (kind < 2.5) made = curve(saturate(color, 1.2), 0.85);
	else if (kind < 3.5) made = curve(saturate(color, 1.25) * vec3(1.08, 1.01, 0.86), 0.35);
	else if (kind < 4.5) made = curve(saturate(color, 1.25) * vec3(0.93, 1.02, 1.12), 0.35);
	else if (kind < 5.5) made = curve(saturate(color, 1.2), 0.3);
	else if (kind < 6.5)
	{
		// Color-blind help: what a red-green weak eye would miss is moved into blue and brightness
		vec3 seen = vec3(0.625 * color.r + 0.375 * color.g, 0.7 * color.r + 0.3 * color.g, 0.3 * color.g + 0.7 * color.b);
		vec3 lost = color - seen;
		made = color + vec3(0.0, 0.7 * lost.r + lost.g, 0.7 * lost.r + lost.b);
	}
	else made = color * vec3(0.72, 0.64, 0.5);   // Night dim: darker and warmer
	return clamp(mix(color, made, part), 0.0, 1.0);
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

// The nearest of PICO-8's sixteen colors
vec3 best; float gap;
void try8(vec3 c, vec3 p) { float d = dot(c - p, c - p); if (d < gap) { gap = d; best = p; } }
vec3 pico(vec3 c)
{
	gap = 9.0; best = c;
	try8(c, vec3(0.0)); try8(c, vec3(0.114, 0.169, 0.325)); try8(c, vec3(0.494, 0.145, 0.325)); try8(c, vec3(0.0, 0.529, 0.318));
	try8(c, vec3(0.671, 0.322, 0.212)); try8(c, vec3(0.373, 0.341, 0.310)); try8(c, vec3(0.761, 0.765, 0.780)); try8(c, vec3(1.0, 0.945, 0.910));
	try8(c, vec3(1.0, 0.0, 0.302)); try8(c, vec3(1.0, 0.639, 0.0)); try8(c, vec3(1.0, 0.925, 0.153)); try8(c, vec3(0.0, 0.894, 0.212));
	try8(c, vec3(0.161, 0.678, 1.0)); try8(c, vec3(0.514, 0.463, 0.612)); try8(c, vec3(1.0, 0.467, 0.659)); try8(c, vec3(1.0, 0.8, 0.667));
	return best;
}

// Light that spills over from whatever is bright
vec3 spill(vec2 spot)
{
	vec3 sum = vec3(0.0);
	for (int y = -2; y <= 2; y++)
		for (int x = -2; x <= 2; x++)
		{
			vec3 color = texture2D(texture, clamp((spot + vec2(float(x), float(y)) * 3.0) * texSizeInv, vec2(0.0), vec2(1.0))).rgb;
			sum += color * smoothstep(0.45, 0.95, bright(color)) * (3.0 - abs(float(x))) * (3.0 - abs(float(y)));
		}
	return sum / 81.0;
}

// One Screen Type on a color. Two can be used one after the other
vec3 look(float screen, vec3 color, vec2 spot, vec2 uv, vec2 cell, vec2 inside, vec2 dots, vec2 edge, float stripe, float part, float tint, float tinted)
{
	if (screen < 1.5)        // Lines
	{
		color *= 1.0 + part * 0.45;
		color *= 1.0 - edge.y * part;
	}
	else if (screen < 2.5)   // Grid
	{
		color *= 1.0 + part * 0.8;
		color *= 1.0 - max(edge.x, edge.y) * part;
	}
	else if (screen < 3.5)   // CRT
	{
		vec3 mask = stripe < 0.5 ? vec3(1.0, 0.72, 0.72) : stripe < 1.5 ? vec3(0.72, 1.0, 0.72) : stripe < 2.5 ? vec3(0.72, 0.72, 1.0) : vec3(0.72);
		float middle = abs(inside.y - 0.5 + 0.5 / dots.y) * 2.0;   // Each line of the picture is brightest along its middle
		color = mix(color, color * mask * 1.25, part);
		color *= mix(1.0, 1.35 - 0.95 * middle * middle * (1.0 - 0.45 * bright(color)), part);
		vec2 off = v_texCoord - 0.5;
		color *= 1.0 - dot(off, off) * 0.55 * part;
	}
	else if (screen < 5.5 || (screen > 11.5 && screen < 12.5))   // GB, GB Pocket and GB Light: four shades, with the empty screen showing between the pixels
	{
		bool pocket = screen > 4.5 && screen < 5.5;
		bool lit = screen > 11.5;
		float weave = mod(cell.x + cell.y, 2.0) * 0.5 + mod(cell.y, 2.0) * 0.25 - 0.375;
		float level = clamp((bright(color) - 0.11) * 1.18, 0.0, 1.0);
		float ink = 1.0 - clamp(floor(pow(level, 0.72) * 3.0 + weave * 0.4 + 0.5), 0.0, 3.0) / 3.0;
		vec3 empty = lit ? vec3(0.0, 0.749, 0.627) : pocket ? vec3(0.800, 0.824, 0.745) : vec3(0.690, 0.741, 0.231);
		vec3 full = lit ? vec3(0.0, 0.22, 0.2) : pocket ? vec3(0.086, 0.098, 0.090) : vec3(0.071, 0.176, 0.106);
		float line = max(edge.x, edge.y) * part * (pocket ? 0.36 : 0.5);
		color = mix(empty, full, ink * (1.0 - line));
	}
	else if (screen < 6.5)   // GBC
	{
		color = floor(color * 31.0 + 0.5) / 31.0;
		color = vec3(dot(color, vec3(0.80, 0.16, 0.04)), dot(color, vec3(0.06, 0.78, 0.16)), dot(color, vec3(0.10, 0.18, 0.72)));
		color = 0.05 + 0.95 * pow(color, vec3(0.92));
		vec3 mask = stripe < 0.5 ? vec3(1.0, 0.84, 0.84) : stripe < 1.5 ? vec3(0.84, 1.0, 0.84) : stripe < 2.5 ? vec3(0.84, 0.84, 1.0) : vec3(0.9);
		color *= mix(vec3(1.0), mask * 1.12, part);
		color *= 0.96 + part * 0.45;
		color *= 1.0 - max(edge.x, edge.y) * part * 0.75;
	}
	else if (screen < 7.5)   // GBA
	{
		color = floor(color * 31.0 + 0.5) / 31.0;
		color = pow(color, vec3(1.15));
		color = vec3(dot(color, vec3(0.82, 0.18, 0.0)), dot(color, vec3(0.09, 0.80, 0.11)), dot(color, vec3(0.16, 0.12, 0.72)));
		color = 0.03 + 0.97 * color;
		color *= 1.04 + part * 0.36;
		color *= 1.0 - max(edge.x, edge.y) * part * 0.6;
	}
	else if (screen < 8.5)   // PSP
	{
		color = curve(saturate(color, 1.15), 0.2) * vec3(0.97, 1.0, 1.05);
		vec3 mask = stripe < 0.5 ? vec3(1.0, 0.9, 0.9) : stripe < 1.5 ? vec3(0.9, 1.0, 0.9) : stripe < 2.5 ? vec3(0.9, 0.9, 1.0) : vec3(0.94);
		color *= mix(vec3(1.0), mask * 1.08, part);
		color *= 1.0 + part * 0.12;
		color = 0.018 + 0.982 * color;
		color *= 1.0 - max(edge.x, edge.y) * part * 0.3;
	}
	else if (screen > 9.5 && screen < 10.5)   // Studio monitor: a sharp grille of stripes, and thin dark lines
	{
		vec3 mask = stripe < 0.5 ? vec3(1.0, 0.8, 0.8) : stripe < 1.5 ? vec3(0.8, 1.0, 0.8) : stripe < 2.5 ? vec3(0.8, 0.8, 1.0) : vec3(0.85);
		color = mix(color, color * mask * 1.18, part);
		color *= 1.0 - edge.y * part * 0.55;
		color *= 1.0 + part * 0.15;
	}
	else if (screen > 10.5 && screen < 11.5)   // TV through composite: the colors smear sideways, the brightness stays sharp
	{
		vec3 wide = (pixel(spot - vec2(4.0, 0.0)) + pixel(spot - vec2(2.0, 0.0)) * 2.0 + color * 2.0 + pixel(spot + vec2(2.0, 0.0)) * 2.0 + pixel(spot + vec2(4.0, 0.0))) / 8.0;
		vec3 smeared = bright(color) + (wide - bright(wide)) * 1.1;
		color = mix(color, smeared, part);
		color *= 1.0 - edge.y * part * 0.25;
		color = mix(color, color * 0.94 + 0.03, part);
	}
	else if (screen > 12.5 && screen < 13.5)   // PICO-8: only its sixteen colors
	{
		color = mix(color, pico(color), part);
		color *= 1.0 - max(edge.x, edge.y) * part * 0.15;
	}
	else if (screen > 13.5)   // Arcade CRT: thick lines, glow and dark corners
	{
		float middle = abs(inside.y - 0.5 + 0.5 / dots.y) * 2.0;
		color += max(spill((cell + 0.5) * 2.0) - 0.05, 0.0) * part * 0.6;
		color *= mix(1.0, 1.5 - 1.2 * middle * middle, part);
		vec2 off = uv - 0.5;
		color *= 1.0 - dot(off, off) * 1.4 * part;
	}
	else                     // Game Gear
	{
		color = mix(color, pop(pixel(spot - vec2(2.0, 0.0)), tint, tinted), 0.28);
		color = floor(color * 15.0 + 0.5) / 15.0;
		color = saturate(color, 0.85) * vec3(0.98, 1.0, 1.04);
		color = vec3(0.10, 0.105, 0.14) + color * 0.88;
		vec3 mask = stripe < 0.5 ? vec3(1.0, 0.68, 0.68) : stripe < 1.5 ? vec3(0.68, 1.0, 0.68) : stripe < 2.5 ? vec3(0.68, 0.68, 1.0) : vec3(0.74);
		color *= mix(vec3(1.0), mask * 1.28, part);
		color *= 1.0 + part * 0.2;
		color *= 1.0 - max(edge.x * 0.5, edge.y) * part * 0.7;
	}
	return color;
}

void main()
{
	// How much bigger the display is. The engine's own number for it isn't always up to date.
#ifdef GLSLES
	vec2 scale = targetScale;
#else
	vec2 scale = 1.0 / max(abs(vec2(dFdx(v_texCoord.x), dFdy(v_texCoord.y))) * sourceSize, vec2(0.0001));
	scale = floor(scale * 1000.0 + 0.5) / 1000.0;
#endif
	// The engine also copies and stretches other pictures with this. Those stay as they are.
	if (scale.x < 1.2 || abs(sourceSize.x - 640.0) + abs(sourceSize.y - 400.0) > 0.5)
	{
		gl_FragColor = texture2D(texture, v_texCoord);
		return;
	}
	vec2 uv = v_texCoord;
	vec2 spot = uv * sourceSize;
	float white = at(vec2(0.0, sourceSize.y - 1.0)).g;
	vec3 a = dots3(1.0, white);
	vec3 b = dots3(2.0, white);
	vec3 c = dots3(3.0, white);
	vec3 d = dots3(4.0, white);
	vec3 e = dots3(5.0, white);
	vec3 f = dots3(6.0, white);
	float screen = a.r + a.g * 2.0 + a.b * 4.0 + b.r * 8.0;
	float part = (b.g + b.b * 2.0 + c.r * 4.0 + c.g * 8.0 + c.b * 16.0) / 20.0;
	float tint = d.r + d.g * 2.0 + d.b * 4.0;
	float tinted = (e.r + e.g * 2.0 + e.b * 4.0 + f.r * 8.0 + f.g * 16.0) / 20.0;
	vec3 g = dots3(7.0, white);
	vec3 h = dots3(8.0, white);
	float second = g.r + g.g * 2.0 + g.b * 4.0 + h.r * 8.0;
	if (screen < 0.5) { screen = second; second = 0.0; }
	vec3 color;

	// A screen type needs every pixel the same size, or its lines can't be even. Where the display
	// isn't a whole number of times bigger (a 1080p TV is 2.7 times), the picture is drawn at the
	// biggest whole size that fits, in the middle, with black around it.
	float whole = floor(min(scale.x, scale.y) + 0.01);
	if (screen > 0.5 && white >= 0.02 && whole >= 1.0 && abs(min(scale.x, scale.y) - whole) > 0.01)
	{
		vec2 dot = v_texCoord * sourceSize * scale;
		vec2 margin = floor((sourceSize * scale - sourceSize * whole) * 0.5);
		vec2 inPicture = (dot - margin) / whole;
		if (inPicture.x < 0.0 || inPicture.y < 0.0 || inPicture.x >= sourceSize.x || inPicture.y >= sourceSize.y)
		{
			gl_FragColor = vec4(0.0, 0.0, 0.0, 1.0);
			return;
		}
		uv = inPicture / sourceSize;
		spot = inPicture;
		scale = vec2(whole);
	}

	// Arcade CRT: the glass bulges, so the picture curves away at the corners
	if (screen > 13.5 || second > 13.5)
	{
		vec2 d = uv - 0.5;
		uv = 0.5 + d * (1.0 + 0.11 * part * dot(d, d) * 4.0);
		if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) { gl_FragColor = vec4(0.0, 0.0, 0.0, 1.0); return; }
		spot = uv * sourceSize;
	}
		// The bar can go on top: the strip along the bottom is shown first, then everything above it
	if (f.b > 0.5 && white >= 0.02) spot.y = spot.y < 16.0 ? spot.y + sourceSize.y - 16.0 : spot.y - 16.0;

	if (white < 0.02) { screen = 0.0; second = 0.0; tint = 0.0; }

	if (screen < 0.5)
	{
		vec2 here = floor(spot);
		color = pixel(here);
		// On a TV the pixels can't all be as big. Where two of them share a dot, it's a bit of both
		if (abs(scale.x - floor(scale.x + 0.5)) > 0.01)
		{
			vec2 within = fract(spot);
			vec2 to = step(0.5, within) * 2.0 - 1.0;
			vec2 share = clamp(0.5 - min(within, 1.0 - within) * scale, 0.0, 0.5);
			color = mix(mix(color, at(here + vec2(to.x, 0.0)), share.x), mix(at(here + vec2(0.0, to.y)), at(here + to), share.x), share.y);
		}
		color = pop(color, tint, tinted);
		if (tint > 4.5) color += max(spill(spot) - 0.10, 0.0) * tinted * 0.55;
		gl_FragColor = vec4(color, 1.0);
		return;
	}

	vec2 cell = floor(spot / 2.0);            // Squares are two of the picture's pixels wide
	vec2 inside = spot / 2.0 - cell;          // Where in the square, 0 to 1
	vec2 dots = scale * 2.0;            // How many dots of the display a square has
	// Is this dot part of the line? That's the last dot of every square, across and down.
	// It's always exactly one dot, also on a TV where squares can't all be as big.
	vec2 edge = step(dots - 0.99, inside * dots);
	float stripe = floor(inside.x * 4.0);     // Red, green, blue, and the gap

	color = pop(pixel(spot), tint, tinted);
	if (tint > 4.5) color += max(spill((cell + 0.5) * 2.0) - 0.10, 0.0) * tinted * 0.55;
	color = clamp(color, 0.0, 1.0);

	color = look(screen, color, spot, uv, cell, inside, dots, edge, stripe, part, tint, tinted);
	if (second > 0.5 && second != screen) color = look(second, clamp(color, 0.0, 1.0), spot, uv, cell, inside, dots, edge, stripe, part, tint, tinted);
	gl_FragColor = vec4(color, 1.0);
}
