module yun::ui_glass_helpers;

import raylib6::rl;
import yun::theme;

const String[] PRESETS = {
	"classic",
	"paper",
	"blueprint",
	"terminal",
};

const int[] LEVELS = {
	0,
	64,
	128,
	192,
	255,
};

fn float worst_contrast(RLColor fg, RLColor tint, RLColor overlay)
{
	float worst      = 100.0f;
	bool has_overlay = ((int)overlay[3] & 0xFF) != 255;
	for (usz ri = 0; ri < LEVELS.len; ri++)
	{
		for (usz gi = 0; gi < LEVELS.len; gi++)
		{
			for (usz bi = 0; bi < LEVELS.len; bi++)
			{
				RLColor backdrop = {
					(char)LEVELS[ri],
					(char)LEVELS[gi],
					(char)LEVELS[bi],
					(char)255,
				};
				RLColor composite = theme::blend(tint, backdrop);
				if (has_overlay) composite = theme::blend(overlay, composite);
				float value = theme::contrast(fg, composite);
				if (value < worst) worst = value;
			}
		}
	}
	return worst;
}

fn void assert_contrast(Theme* t, RLColor fill)
{
	RLColor tint        = theme::glass_surface_tint(t, fill);
	RLColor edge        = theme::glass_edge_for_tint(t, tint);
	RLColor transparent = { 0, 0, 0, (char)255 };
	RLColor selected    = theme::with_alpha(t.panel_selected, (char)190);
	assert(worst_contrast(t.panel_text, tint, transparent) >= 4.5f);
	assert(worst_contrast(t.panel_dim, tint, transparent) >= 3.2f);
	assert(worst_contrast(t.focus_ring, tint, transparent) >= 3.0f);
	assert(worst_contrast(edge, tint, transparent) >= 2.0f);
	assert(worst_contrast(t.panel_header, tint, transparent) >= 4.5f);
	assert(worst_contrast(t.panel_disabled, tint, transparent) >= 2.2f);
	assert(worst_contrast(t.selection_text, tint, selected) >= 4.5f);
}