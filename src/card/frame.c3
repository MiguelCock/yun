module yun::card;

import raylib6::rl;
import std::math;
import yun::icons;
import yun::render;
import yun::style;
import yun::ui;

fn RLColor card_ui_text(bool active)
{
	style::CardLook look = style::card_look();
	return active ? look.ui_text : look.text;
}

fn RLColor card_ui_hover()
{
	return style::card_look().ui_hover;
}

fn RLColor card_ui_pressed()
{
	return style::card_look().ui_pressed;
}

fn void draw_title_button(Rect button, icons::IconKind icon, bool active, bool hovered, bool pressed, float zoom)
{
	if (pressed)
	{
		ui::rounded_rect(button, zoom > 0.0f ? ui::row_radius() / zoom : ui::row_radius(), card_ui_pressed());
	}
	else if (hovered || active)
	{
		ui::rounded_rect(button, zoom > 0.0f ? ui::row_radius() / zoom : ui::row_radius(), card_ui_hover());
	}
	float size = math::min(icons::icon_size(18), math::min(button.width, button.height) * 0.84f);
	if (size <= 0.0f) return;
	render::render_workspace_legacy_begin();
	icons::draw(
		icon,
		{
			.x = button.x + (button.width - size) * 0.5f,
			.y = button.y + (button.height - size) * 0.5f,
			.width = size,
			.height = size,
		},
		card_ui_text(active)
	);
	render::render_workspace_legacy_end();
}

struct CardLeftBars
{
	Rect spine;
	Rect git;
	bool spine_visible;
	bool git_visible;
}

fn CardLeftBars card_left_bars(
	Rect r,
	float title_height,
	float radius,
	float bar_x,
	float thickness,
	bool has_spine,
	bool has_git
)
{
	CardLeftBars bars = { };
	if (r.width <= 0.0f || r.height <= 0.0f || thickness <= 0.0f) return bars;
	bar_x = math::clamp(bar_x, r.x, r.x + r.width);
	thickness = math::min(thickness, r.x + r.width - bar_x);
	if (thickness <= 0.0f) return bars;
	float top_inset    = math::clamp(radius * 0.25f, 0.0f, math::max(0.0f, title_height * 0.3f));
	float top          = math::clamp(r.y + top_inset, r.y, r.y + r.height);
	float card_bottom  = r.y + r.height;
	float bottom_inset = math::min(math::max(0.0f, radius), r.height * 0.2f);
	float bottom       = math::max(top, card_bottom - bottom_inset);
	float title_end    = math::min(r.y + title_height, card_bottom);
	if (has_spine && has_git)
	{
		float split = math::max(top, math::min(title_end, bottom));
		if (split > top)
		{
			bars.spine = { .x = bar_x, .y = top, .width = thickness, .height = split - top };
			bars.spine_visible = true;
		}
		if (bottom > split)
		{
			bars.git = { .x = bar_x, .y = split, .width = thickness, .height = bottom - split };
			bars.git_visible = true;
		}
	}
	else if (has_spine)
	{
		float spine_bottom = math::max(top, math::min(card_bottom, r.y + title_height - top_inset));
		if (spine_bottom > top)
		{
			bars.spine = { .x = bar_x, .y = top, .width = thickness, .height = spine_bottom - top };
			bars.spine_visible = true;
		}
	}
	else if (has_git)
	{
		if (bottom > top)
		{
			bars.git = { .x = bar_x, .y = top, .width = thickness, .height = bottom - top };
			bars.git_visible = true;
		}
	}
	return bars;
}

fn style::CardFrame card_frame_make(
	Rect r,
	Rect title,
	float zoom,
	bool open,
	bool focused,
	bool selected,
	bool hovered,
	int role,
	style::CardLook look,
	CardSurfacePlan plan
)
{
	float z      = zoom > 0.0f ? zoom : 1.0f;
	float radius = ui::style_card_radius() / z;
	return {
		.rect = r,
		.title = title,
		.radius = radius,
		.px = ui::pxf(1.0f),
		.zoom = z,
		.open = open,
		.focused = focused,
		.selected = selected,
		.hovered = hovered,
		.has_images = plan.active,
		.has_body_image = card_surface_body_image(plan, open),
		.has_title_image = card_surface_title_image(plan),
		.role = role,
		.body = look.body,
		.title_fill = look.title,
		.border = focused ? look.focus : look.border,
		.accent = look.accent,
	};
}

fn void draw_card_frame_plan(style::CardFrame* frame, style::CardLook look, CardSurfacePlan plan)
{
	style::card_shadow(frame);
	if (plan.active)
	{
		draw_card_surface_base(
			frame.rect,
			frame.title,
			frame.zoom,
			ui::style_card_radius(),
			look.body,
			look.title,
			plan
		);
	}
	style::card_frame(frame);
}