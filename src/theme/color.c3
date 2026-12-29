module yun::theme;

import raylib6::rl;
import std::math;

fn char lerp8(char a, char b, float t)
{
	float v = (float)a + ((float)b - (float)a) * t;
	if (v < 0.0f) v = 0.0f;
	if (v > 255.0f) v = 255.0f;
	return (char)v;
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