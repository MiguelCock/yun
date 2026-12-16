module yun::ui_surface_helpers;

import raylib6::rl;
import yun::skin;
import yun::theme;

struct SurfaceContrastScenario
{
	String name;
	RLColor tint;
	RLColor scrim;
}

fn void surface_assert_contrast_pair(RLColor fg, skin::SurfaceBackdrop backdrop, float min_ratio)
{
	assert(theme::contrast(fg, backdrop.dark) >= min_ratio);
	assert(theme::contrast(fg, backdrop.bright) >= min_ratio);
}

fn int surface_test_image_alpha(skin::SurfaceConfig cfg)
{
	float alpha = (float)((int)cfg.tint[3] & 0xFF) * cfg.opacity;
	if (alpha < 0.0f) alpha = 0.0f;
	if (alpha > 255.0f) alpha = 255.0f;
	return (int)alpha;
}

fn void surface_assert_overlay_contrast(
	skin::SurfaceConfig cfg,
	RLColor base,
	RLColor overlay,
	RLColor fg,
	float min_ratio
)
{
	int image_alpha   = surface_test_image_alpha(cfg);
	RLColor dark_px   = { 0, 0, 0, (char)image_alpha };
	RLColor bright_px = { cfg.tint[0], cfg.tint[1], cfg.tint[2], (char)image_alpha };
	RLColor[3] candidates = {
		base,
		theme::blend(dark_px, base),
		theme::blend(bright_px, base),
	};
	for (usz i = 0; i < candidates.len; i++)
	{
		RLColor bg = candidates[i];
		if (((int)cfg.scrim[3] & 0xFF) > 0) bg = theme::blend(cfg.scrim, bg);
		bg = theme::blend(overlay, bg);
		assert(theme::contrast(fg, bg) >= min_ratio);
	}
}

fn void surface_assert_app_panel_overlay_contrast(
	skin::SurfaceConfig app_cfg,
	RLColor window_bg,
	RLColor panel_fill,
	RLColor overlay,
	RLColor fg,
	float min_ratio
)
{
	int image_alpha   = surface_test_image_alpha(app_cfg);
	RLColor dark_px   = { 0, 0, 0, (char)image_alpha };
	RLColor bright_px = { app_cfg.tint[0], app_cfg.tint[1], app_cfg.tint[2], (char)image_alpha };
	RLColor[3] apps = {
		window_bg,
		theme::blend(dark_px, window_bg),
		theme::blend(bright_px, window_bg),
	};
	for (usz i = 0; i < apps.len; i++)
	{
		RLColor app_bg = apps[i];
		if (((int)app_cfg.scrim[3] & 0xFF) > 0) app_bg = theme::blend(app_cfg.scrim, app_bg);
		RLColor panel_bg = theme::blend(panel_fill, app_bg);
		RLColor bg       = theme::blend(overlay, panel_bg);
		assert(theme::contrast(fg, bg) >= min_ratio);
	}
}