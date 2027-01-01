module yun::ui;

import raylib6::rl;
import std::math::geometry;
import yun::theme;

enum StateViewKind : int
{
	EMPTY,
	LOADING,
	ERROR,
}

fn String state_loading_glyph_for(double now, bool reduced)
{
	if (reduced) return "...";
	int frame = (int)(now * 6.0);
	if (frame < 0) frame = 0;
	switch (frame % 4)
	{
		case 0:
			return "|";
		case 1:
			return "/";
		case 2:
			return "-";
		case 3:
			return "\\";
	}
	return "|";
}

fn String state_loading_glyph(double now)
{
	return state_loading_glyph_for(now, reduced_motion());
}

fn void state_view_draw(RLFont font, Rect area, StateViewKind kind, String title, String hint, double now = 0.0)
{
	Theme* t            = theme::current();
	RLColor title_color = t.panel_dim;
	RLColor hint_color  = t.panel_disabled;
	if (kind == StateViewKind.ERROR)
	{
		title_color = theme::ensure_contrast(t.diag_error, t.panel_bg, 4.5f);
	}
	@pool()
	{
		String shown_title = title;
		if (kind == StateViewKind.LOADING && title.len > 0)
		{
			shown_title = string::format(tmem, "%s %s", state_loading_glyph(now), title);
		}
		empty_state_styled(font, area, shown_title, hint, title_color, hint_color);
	};
}

fn void error_state(RLFont font, Rect area, String title, String hint)
{
	state_view_draw(font, area, StateViewKind.ERROR, title, hint);
}

fn void loading_state_view(RLFont font, Rect area, String label, double now = 0.0)
{
	state_view_draw(font, area, StateViewKind.LOADING, label, "", now);
}