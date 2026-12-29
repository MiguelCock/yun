module yun::style;

import raylib6::rl;
import std::math;
import yun::theme;

fn bool style_is_dark(Theme* base)
{
	return !base.light;
}

fn RLColor style_effective(RLColor fill, Theme* base)
{
	return theme::blend(fill, base.window_bg);
}

fn bool style_polarity_ok(Theme* base, RLColor fill)
{
	float eff = theme::luminance(style_effective(fill, base));
	float bg  = theme::luminance(base.window_bg);
	float fg  = theme::luminance(base.fg_subtle);
	float mid = (bg + fg) * 0.5f;
	return base.light ? eff >= mid : eff <= mid;
}

fn RLColor style_polar_surface(Theme* base, RLColor anchor, RLColor tint, float mix_amount)
{
	mix_amount = math::clamp(mix_amount, 0.0f, 1.0f);
	RLColor out = theme::mix(anchor, tint, mix_amount);
	if (style_polarity_ok(base, out)) return out;
	for (int i = 1; i <= 8; i++)
	{
		RLColor mixed = theme::mix(out, anchor, (float)i / 8.0f);
		mixed.a = 255;
		if (style_polarity_ok(base, mixed)) return mixed;
	}
	out = anchor;
	out.a = 255;
	return out;
}

fn RLColor style_contrast_colors(RLColor fg, RLColor[] bgs, float min_ratio)
{
	if (bgs.len == 0) return fg;
	Theme* base     = theme::base();
	RLColor anchor  = theme::best_ink(base.window_bg);
	bool light_base = theme::luminance(anchor) > 0.45f;
	RLColor light   = light_base ? anchor : theme::best_ink(anchor);
	RLColor dark    = light_base ? theme::best_ink(anchor) : anchor;
	float dark_min  = 1000.0f;
	float light_min = 1000.0f;
	foreach (RLColor bg : bgs)
	{
		float dc = theme::contrast(dark, bg);
		if (dc < dark_min) dark_min = dc;
		float lc = theme::contrast(light, bg);
		if (lc < light_min) light_min = lc;
	}
	RLColor target = dark_min >= light_min ? dark : light;
	for (int i = 0; i <= 32; i++)
	{
		RLColor candidate = i == 0 ? fg : theme::mix(fg, target, (float)i / 32.0f);
		candidate[3] = 255;
		bool ok = true;
		foreach (RLColor bg : bgs)
		{
			if (theme::contrast(candidate, bg) < min_ratio)
			{
				ok = false;
				break;
			}
		}
		if (ok) return candidate;
	}
	return target;
}

fn RLColor style_contrast2(RLColor fg, RLColor a, RLColor b, float min_ratio)
{
	RLColor[2] bgs = { a, b };
	return style_contrast_colors(fg, bgs[0:2], min_ratio);
}

fn RLColor style_contrast3(RLColor fg, RLColor a, RLColor b, RLColor c, float min_ratio)
{
	RLColor[3] bgs = { a, b, c };
	return style_contrast_colors(fg, bgs[0:3], min_ratio);
}

fn RLColor style_contrast4(RLColor fg, RLColor a, RLColor b, RLColor c, RLColor d, float min_ratio)
{
	RLColor[4] bgs = { a, b, c, d };
	return style_contrast_colors(fg, bgs[0:4], min_ratio);
}

fn RLColor style_polar_ink(Theme* base)
{
	return theme::best_ink(base.window_bg);
}

fn bool style_polar_over_ok(RLColor ink, RLColor fill, RLColor[] backdrops, float min_ratio)
{
	if (theme::contrast(ink, fill) < min_ratio) return false;
	foreach (RLColor bg : backdrops)
	{
		if (theme::contrast(ink, theme::blend(fill, bg)) < min_ratio) return false;
	}
	return true;
}

fn RLColor style_polarize_fill(Theme* base, RLColor fill, float min_ratio)
{
	RLColor ink = style_polar_ink(base);
	fill[3] = 255;
	if (theme::contrast(ink, fill) >= min_ratio) return fill;
	RLColor target = base.window_bg;
	target[3] = 255;
	for (int i = 1; i <= 32; i++)
	{
		RLColor mixed = theme::mix(fill, target, (float)i / 32.0f);
		mixed[3] = 255;
		if (theme::contrast(ink, mixed) >= min_ratio) return mixed;
	}
	return target;
}

fn RLColor style_polarize_over(Theme* base, RLColor fill, RLColor[] backdrops, float min_ratio)
{
	RLColor ink = style_polar_ink(base);
	if (style_polar_over_ok(ink, fill, backdrops, min_ratio)) return fill;
	char alpha     = fill[3];
	RLColor target = base.window_bg;
	for (int i = 1; i <= 32; i++)
	{
		RLColor mixed = theme::mix(fill, target, (float)i / 32.0f);
		mixed[3] = alpha;
		if (style_polar_over_ok(ink, mixed, backdrops, min_ratio)) return mixed;
	}
	for (int ai = 1; ai <= 8; ai++)
	{
		RLColor mixed = theme::mix(fill, target, 1.0f);
		mixed[3] = (char)((int)alpha + ((int)(255 - (int)alpha) * ai) / 8);
		if (style_polar_over_ok(ink, mixed, backdrops, min_ratio)) return mixed;
	}
	target[3] = 255;
	return target;
}

fn RLColor style_selection_visible(RLColor selection, RLColor bg, float min_ratio)
{
	if (theme::contrast(theme::blend(selection, bg), bg) >= min_ratio) return selection;
	char alpha     = selection[3];
	RLColor target = theme::best_ink(bg);
	for (int i = 1; i <= 32; i++)
	{
		RLColor candidate = theme::mix(selection, target, (float)i / 32.0f);
		candidate[3] = alpha;
		if (theme::contrast(theme::blend(candidate, bg), bg) >= min_ratio) return candidate;
	}
	target[3] = alpha;
	return target;
}

fn RLColor style_card_body_bg(Theme* base, RLColor body)
{
	return style_effective(body, base);
}

fn RLColor style_card_title_bg(Theme* base, RLColor body, RLColor title)
{
	return theme::blend(title, style_card_body_bg(base, body));
}

fn RLColor style_card_cover_bg(Theme* base, RLColor body, RLColor cover)
{
	return theme::blend(cover, style_card_body_bg(base, body));
}

fn RLColor style_card_accent_safe(RLColor seed, RLColor body_bg, RLColor title_bg, RLColor editor_bg, RLColor alt_bg)
{
	return style_contrast4(seed, body_bg, title_bg, editor_bg, alt_bg, 3.0f);
}