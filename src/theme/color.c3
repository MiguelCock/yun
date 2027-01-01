module yun::theme;

import raylib6::rl;
import std::math;

fn char lerp8(char a, char b, float t)
{
	return (char)math::clamp(math::lerp((float)a, (float)b, t), 0.0f, 255.0f);
}

fn RLColor mix(RLColor a, RLColor b, float t)
{
	return { lerp8(a[0], b[0], t), lerp8(a[1], b[1], t), lerp8(a[2], b[2], t), a[3] };
}

fn RLColor with_alpha(RLColor c, char alpha)
{
	return { c[0], c[1], c[2], alpha };
}

fn int color_byte(char v)
{
	return (int)v & 0xFF;
}

fn float channel_linear(char v)
{
	float c = (float)color_byte(v) / 255.0f;
	if (c <= 0.04045f) return c / 12.92f;
	return math::pow((c + 0.055f) / 1.055f, 2.4f);
}

fn float luminance(RLColor c)
{
	return 0.2126f * channel_linear(c[0]) + 0.7152f * channel_linear(c[1]) + 0.0722f * channel_linear(c[2]);
}

fn float contrast(RLColor a, RLColor b)
{
	float la = luminance(a);
	float lb = luminance(b);
	float hi = la > lb ? la : lb;
	float lo = la > lb ? lb : la;
	return (hi + 0.05f) / (lo + 0.05f);
}

fn RLColor blend(RLColor top, RLColor bottom)
{
	int alpha = color_byte(top[3]);
	if (alpha >= 255) return { top[0], top[1], top[2], 255 };
	if (alpha <= 0) return { bottom[0], bottom[1], bottom[2], 255 };
	int inv = 255 - alpha;
	return {
		(char)((color_byte(top[0]) * alpha + color_byte(bottom[0]) * inv) / 255),
		(char)((color_byte(top[1]) * alpha + color_byte(bottom[1]) * inv) / 255),
		(char)((color_byte(top[2]) * alpha + color_byte(bottom[2]) * inv) / 255),
		255,
	};
}

fn RLColor best_ink(RLColor bg)
{
	float dark  = contrast({ 18, 20, 26, 255 }, bg);
	float light = contrast({ 248, 250, 255, 255 }, bg);
	return dark >= light ? (RLColor) { 18, 20, 26, 255 } : (RLColor) { 248, 250, 255, 255 };
}

fn RLColor ensure_contrast(RLColor fg, RLColor bg, float min_ratio)
{
	if (contrast(fg, bg) >= min_ratio) return { fg[0], fg[1], fg[2], 255 };
	RLColor dark   = { 12, 14, 18, 255 };
	RLColor light  = { 250, 252, 255, 255 };
	RLColor target = contrast(dark, bg) >= contrast(light, bg) ? dark : light;
	for (int i = 1; i <= 16; i++)
	{
		RLColor mixed = mix(fg, target, (float)i / 16.0f);
		mixed[3] = 255;
		if (contrast(mixed, bg) >= min_ratio) return mixed;
	}
	return target;
}

fn RLColor glass_extreme_color(bool light)
{
	return light ? (RLColor) { (char)255, (char)255, (char)255, (char)255 } : (RLColor) { 0, 0, 0, (char)255 };
}

fn float glass_interval_contrast(RLColor fg, RLColor low, RLColor high)
{
	float lf = luminance(fg);
	float ll = luminance(low);
	float lh = luminance(high);
	if (lf >= lh) return contrast(fg, high);
	if (lf <= ll) return contrast(fg, low);
	return 1.0f;
}

fn float glass_tint_min_contrast(RLColor fg, RLColor tint)
{
	RLColor low  = blend(tint, { 0, 0, 0, (char)255 });
	RLColor high = blend(tint, { (char)255, (char)255, (char)255, (char)255 });
	return glass_interval_contrast(fg, low, high);
}

fn float glass_selection_min_contrast(Theme* t, RLColor tint)
{
	RLColor low      = blend(tint, { 0, 0, 0, (char)255 });
	RLColor high     = blend(tint, { (char)255, (char)255, (char)255, (char)255 });
	RLColor selected = with_alpha(t.panel_selected, (char)190);
	RLColor low_sel  = blend(selected, low);
	RLColor high_sel = blend(selected, high);
	float alpha_sel  = glass_interval_contrast(t.selection_text, low_sel, high_sel);
	float opaque     = contrast(t.selection_text, t.panel_selected);
	return alpha_sel < opaque ? alpha_sel : opaque;
}

fn float glass_tint_floor_score(Theme* t, RLColor tint)
{
	float score = glass_tint_min_contrast(t.panel_text, tint) / 4.5f;
	float value = glass_tint_min_contrast(t.panel_dim, tint) / 3.2f;
	if (value < score) score = value;
	value = glass_tint_min_contrast(t.focus_ring, tint) / 3.0f;
	if (value < score) score = value;
	value = glass_tint_min_contrast(t.panel_header, tint) / 4.5f;
	if (value < score) score = value;
	value = glass_tint_min_contrast(t.panel_disabled, tint) / 2.2f;
	if (value < score) score = value;
	value = glass_selection_min_contrast(t, tint) / 4.5f;
	if (value < score) score = value;
	return score;
}

fn RLColor glass_tint_choose(Theme* t, RLColor base, int start_alpha)
{
	RLColor extreme = glass_extreme_color(t.light);
	if (start_alpha < GLASS_TINT_MIN_ALPHA) start_alpha = GLASS_TINT_MIN_ALPHA;
	if (start_alpha > 255) start_alpha = 255;
	RLColor best     = with_alpha(extreme, (char)255);
	float best_score = glass_tint_floor_score(t, best);
	for (int alpha = start_alpha; alpha <= 255; alpha++)
	{
		for (int step = 0; step <= 16; step++)
		{
			RLColor color = mix(base, extreme, (float)step / 16.0f);
			RLColor tint  = with_alpha(color, (char)alpha);
			float score   = glass_tint_floor_score(t, tint);
			if (score >= 1.0f) return tint;
			if (score > best_score)
			{
				best_score = score;
				best = tint;
			}
		}
	}
	return best;
}

fn RLColor glass_tint_for_color(Theme* t, RLColor color, int start_alpha)
{
	if (start_alpha < GLASS_TINT_MIN_ALPHA) start_alpha = GLASS_TINT_MIN_ALPHA;
	if (start_alpha > 255) start_alpha = 255;
	for (int alpha = start_alpha; alpha <= 255; alpha++)
	{
		RLColor tint = with_alpha(color, (char)alpha);
		if (glass_tint_floor_score(t, tint) >= 1.0f) return tint;
	}
	return glass_tint_choose(t, color, start_alpha);
}

fn RLColor glass_edge_for_tint(Theme* t, RLColor tint)
{
	RLColor base   = blend(t.panel_bg, t.window_bg);
	RLColor seed   = mix(base, t.panel_text, 0.45f);
	RLColor target = t.light ? (RLColor) { 12, 14, 18, 255 } : (RLColor) { 250, 252, 255, 255 };
	for (int i = 0; i <= 32; i++)
	{
		RLColor candidate = i == 0 ? seed : mix(seed, target, (float)i / 32.0f);
		candidate[3] = 255;
		if (glass_tint_min_contrast(candidate, tint) >= 2.0f) return candidate;
	}
	target[3] = 255;
	return target;
}

fn char glass_shift_byte(char value, int delta)
{
	int out = color_byte(value) + delta;
	if (out < 0) out = 0;
	if (out > 255) out = 255;
	return (char)out;
}

fn RLColor glass_surface_tint(Theme* t, RLColor fill)
{
	if (t.panel_bg[0] == fill[0] && t.panel_bg[1] == fill[1] && t.panel_bg[2] == fill[2]
		&& t.panel_bg[3] == fill[3]) return t.glass_tint;
	RLColor panel_base   = blend(t.panel_bg, t.window_bg);
	RLColor surface_base = blend(fill, t.window_bg);
	RLColor color = {
		glass_shift_byte(t.glass_tint[0], color_byte(surface_base[0]) - color_byte(panel_base[0])),
		glass_shift_byte(t.glass_tint[1], color_byte(surface_base[1]) - color_byte(panel_base[1])),
		glass_shift_byte(t.glass_tint[2], color_byte(surface_base[2]) - color_byte(panel_base[2])),
		(char)255,
	};
	int fill_alpha  = color_byte(fill[3]);
	int start_alpha = (color_byte(t.glass_tint[3]) * fill_alpha + 127) / 255;
	return glass_tint_for_color(t, color, start_alpha);
}

fn RLColor ensure_contrast_many(RLColor fg, RLColor[] backgrounds, float min_ratio)
{
	if (backgrounds.len == 0) return { fg[0], fg[1], fg[2], 255 };
	bool ok = true;
	for (usz i = 0; i < backgrounds.len; i++)
	{
		if (contrast(fg, backgrounds[i]) < min_ratio)
		{
			ok = false;
			break;
		}
	}
	if (ok) return { fg[0], fg[1], fg[2], 255 };
	RLColor dark    = { 12, 14, 18, 255 };
	RLColor light   = { 250, 252, 255, 255 };
	float dark_min  = contrast(dark, backgrounds[0]);
	float light_min = contrast(light, backgrounds[0]);
	for (usz i = 1; i < backgrounds.len; i++)
	{
		float dr = contrast(dark, backgrounds[i]);
		if (dr < dark_min) dark_min = dr;
		float lr = contrast(light, backgrounds[i]);
		if (lr < light_min) light_min = lr;
	}
	RLColor target = dark_min >= light_min ? dark : light;
	float best_min = dark_min >= light_min ? dark_min : light_min;
	if (best_min < min_ratio)
	{
		RLColor black   = { 0, 0, 0, 255 };
		RLColor white   = { 255, 255, 255, 255 };
		float black_min = contrast(black, backgrounds[0]);
		float white_min = contrast(white, backgrounds[0]);
		for (usz i = 1; i < backgrounds.len; i++)
		{
			float br = contrast(black, backgrounds[i]);
			if (br < black_min) black_min = br;
			float wr = contrast(white, backgrounds[i]);
			if (wr < white_min) white_min = wr;
		}
		if (black_min > best_min)
		{
			best_min = black_min;
			target = black;
		}
		if (white_min > best_min)
		{
			best_min = white_min;
			target = white;
		}
	}
	for (int i = 1; i <= 16; i++)
	{
		RLColor mixed = mix(fg, target, (float)i / 16.0f);
		mixed[3] = 255;
		bool pass = true;
		for (usz j = 0; j < backgrounds.len; j++)
		{
			if (contrast(mixed, backgrounds[j]) < min_ratio)
			{
				pass = false;
				break;
			}
		}
		if (pass) return mixed;
	}
	return target;
}