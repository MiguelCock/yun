module yun::card;

import raylib6::rl;
import std::math;
import yun::render;
import yun::skin;
import yun::ui;

fn void card_world_image(skin::SurfaceId id, Rect dest, float zoom, float radius)
{
	render::render_workspace_legacy_begin();
	(void)skin::draw_world(id, dest, zoom, radius);
	render::render_workspace_legacy_end();
}

fn void card_world_top_image(skin::SurfaceId id, Rect dest, float zoom, float radius)
{
	render::render_workspace_legacy_begin();
	(void)skin::draw_world_top(id, dest, zoom, radius);
	render::render_workspace_legacy_end();
}

fn void card_world_bottom_image(skin::SurfaceId id, Rect dest, float zoom, float radius)
{
	render::render_workspace_legacy_begin();
	(void)skin::draw_world_bottom(id, dest, zoom, radius);
	render::render_workspace_legacy_end();
}

struct CardSurfacePlan
{
	bool active;
	bool card_base;
	bool card_title;
	bool closed_body;
	bool editor_body;
}

fn CardSurfacePlan card_surface_plan(bool open, bool selected)
{
	CardSurfacePlan plan = { };
	if (!skin::show_image(selected)) return plan;
	bool card_ready = skin::surface_ready(skin::SurfaceId.CARD);
	if (open)
	{
		plan.editor_body = skin::surface_ready(skin::SurfaceId.CARD_EDITOR);
	}
	else
	{
		plan.closed_body = skin::surface_ready(skin::SurfaceId.CLOSED_CARD);
	}
	bool has_state_body = plan.editor_body || plan.closed_body;
	plan.card_base = card_ready && !has_state_body;
	plan.card_title = skin::surface_ready(skin::SurfaceId.CARD_TITLE);
	plan.active = plan.card_base || plan.card_title || plan.closed_body || plan.editor_body;
	return plan;
}

fn bool card_surface_body_image(CardSurfacePlan plan, bool open)
{
	if (!plan.active) return false;
	return plan.card_base || (open ? plan.editor_body : plan.closed_body);
}

fn bool card_surface_title_image(CardSurfacePlan plan)
{
	return plan.active && (plan.card_base || plan.card_title);
}

fn Rect card_closed_body_rect(Rect r, Rect title)
{
	float top = math::min(r.y + r.height, title.y + title.height);
	return {
		.x = r.x,
		.y = top,
		.width = r.width,
		.height = math::max(0.0f, r.y + r.height - top),
	};
}

fn float card_surface_clip_radius(Rect dest, float screen_radius, float zoom)
{
	return skin::surface_clip_radius(dest, screen_radius, zoom);
}

fn float card_surface_clip_radius_for(Rect dest, float screen_radius, float zoom, int clip_mode)
{
	return skin::surface_clip_radius_for(dest, screen_radius, zoom, clip_mode);
}

fn void draw_card_surface_base(
	Rect r,
	Rect title,
	float zoom,
	float base_radius,
	RLColor body_fill,
	RLColor title_fill,
	CardSurfacePlan plan
)
{
	float z      = zoom > 0.0f ? zoom : 1.0f;
	float radius = base_radius / z;
	ui::rounded_rect(r, radius, body_fill);
	if (plan.card_base)
	{
		card_world_image(skin::SurfaceId.CARD, r, z, card_surface_clip_radius(r, base_radius, z));
	}
	if (plan.closed_body)
	{
		Rect body = card_closed_body_rect(r, title);
		if (body.width > 0.0f && body.height > 0.0f)
		{
			card_world_bottom_image(
				skin::SurfaceId.CLOSED_CARD,
				body,
				z,
				card_surface_clip_radius_for(body, base_radius, z, 2)
			);
		}
	}
	if (title.height > 0.0f)
	{
		ui::rounded_top(title, radius, title_fill);
		if (plan.card_title)
		{
			card_world_top_image(
				skin::SurfaceId.CARD_TITLE,
				title,
				z,
				card_surface_clip_radius_for(title, base_radius, z, 1)
			);
		}
	}
}

fn bool editor_surface_active(bool open, bool selected)
{
	CardSurfacePlan plan = card_surface_plan(open, selected);
	return plan.editor_body;
}

fn void draw_editor_surface(Rect area, float zoom, bool open, bool selected)
{
	CardSurfacePlan plan = card_surface_plan(open, selected);
	if (!plan.editor_body) return;
	if (area.width <= 0.0f || area.height <= 0.0f) return;
	card_world_bottom_image(
		skin::SurfaceId.CARD_EDITOR,
		area,
		zoom,
		card_surface_clip_radius_for(area, ui::style_card_radius(), zoom, 2)
	);
}