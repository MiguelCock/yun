module yun::imports;

import raylib6::rl;
import std::core::mem::alloc;
import std::math;
import yun::card;
import yun::input;
import yun::language;
import yun::hover;
import yun::project;
import yun::render;
import yun::theme;
import yun::ui;

fn void draw_arrowhead(RLVector2 from, RLVector2 tip, float thick, float zoom, RLColor color)
{
	float dx  = tip[0] - from[0];
	float dy  = tip[1] - from[1];
	float len = math::sqrt(dx * dx + dy * dy);
	if (len <= 0.0001f) return;
	float ux        = dx / len;
	float uy        = dy / len;
	float size      = g_import_settings.arrowhead_size / zoom;
	float half      = size * 0.5f;
	RLVector2 base  = { tip[0] - ux * size, tip[1] - uy * size };
	RLVector2 perp  = { -uy, ux };
	RLVector2 left  = { base[0] + perp[0] * half, base[1] + perp[1] * half };
	RLVector2 right = { base[0] - perp[0] * half, base[1] - perp[1] * half };
	render::render_workspace_line(tip, left, thick, color);
	render::render_workspace_line(tip, right, thick, color);
}

fn void draw_styled_line(RLVector2 p1, RLVector2 p2, float thick, float zoom, ArrowStyle style, RLColor color)
{
	if (style == ArrowStyle.SOLID)
	{
		render::render_workspace_line(p1, p2, thick, color);
		return;
	}
	float dx  = p2[0] - p1[0];
	float dy  = p2[1] - p1[1];
	float len = math::sqrt(dx * dx + dy * dy);
	if (len <= 0.0001f) return;
	float dash = g_import_settings.dash_length / zoom;
	float gap  = g_import_settings.dash_gap / zoom;
	if (style == ArrowStyle.DOTTED)
	{
		dash = 1.0f / zoom;
	}
	else if (style == ArrowStyle.LONG_DASH)
	{
		dash = (g_import_settings.dash_length * 2.0f) / zoom;
	}
	float small     = 1.0f / zoom;
	float pos       = 0.0f;
	bool on         = true;
	bool short_dash = false;
	float segment   = dash;
	while (pos < len)
	{
		float end = math::min(pos + segment, len);
		if (on)
		{
			render::render_workspace_line(
				{ p1[0] + dx * pos / len, p1[1] + dy * pos / len },
				{ p1[0] + dx * end / len, p1[1] + dy * end / len },
				thick,
				color
			);
		}
		pos = end;
		if (on)
		{
			on = false;
			segment = gap;
		}
		else if (style == ArrowStyle.DASH_DOT && !short_dash)
		{
			on = true;
			short_dash = true;
			segment = small;
		}
		else
		{
			on = true;
			short_dash = false;
			segment = dash;
		}
	}
}

fn void draw_label(RLFont font, String text, float x, float y, float size, RLColor color)
{
	if (text.len == 0) return;
	@pool()
	{
		ui::text_draw_ex(font, text.zstr_tcopy(), { x, y }, size, 0.0f, color);
	};
}

fn void draw_edge(
	project::Project* project,
	ImportIndex* index,
	ImportEdge* edge,
	sz edge_index,
	RLCamera2D camera,
	RLFont font,
	int active,
	bool hovered
)
{
	float zoom = camera.zoom > 0.0f ? camera.zoom : 1.0f;
	EdgeRoute* route;
	float length;
	if (!index.edge_route_cached(project, edge, edge_index, zoom, &route, &length)) return;
	if (!hovered && length * zoom < ARROW_MIN_DRAW_PX) return;

	bool related  = edge_related(edge, active) || hovered;
	float thick   = (hovered ? g_import_settings.hover_thickness : g_import_settings.line_thickness) / zoom;
	RLColor color = hovered
		? theme::current().import_solid_hover
		: (related ? theme::current().import_solid : theme::current().import_solid_dim);

	for (int i = 1; i < route.count; i++)
	{
		draw_styled_line(
			route.points[(usz)i - 1],
			route.points[(usz)i],
			thick,
			zoom,
			g_import_settings.internal_style,
			color
		);
	}
	float joint_radius = thick * 0.5f;
	for (int i = 1; i < route.count - 1; i++)
	{
		render::render_workspace_circle(route.points[(usz)i], joint_radius, color);
	}
	draw_arrowhead(route.points[(usz)route.count - 2], route.points[(usz)route.count - 1], thick, zoom, color);

	if (g_import_settings.labels && (hovered || related) && zoom >= ARROW_LABEL_MIN_ZOOM && edge.label.len > 0)
	{
		@pool()
		{
			RLVector2 mid = route_midpoint_len(route, length);
			String label  = edge.count > 1 ? string::format(tmem, "%s  x%d", edge.label, (long)edge.count) : edge.label;
			draw_label(
				font,
				label,
				mid[0] + 8.0f * ui::scale() / zoom,
				mid[1] - 16.0f * ui::scale() / zoom,
				13.0f * ui::text_scale(),
				related ? theme::current().import_label : theme::current().import_label_dim
			);
		};
	}
}

fn void ImportIndex.clear_hover(&self)
{
	self.hover.valid = false;
}

fn void draw_ring_in_clip(Rect r, float radius, float inner, float outer, RLColor accent, Rect clip)
{
	if (clip.width <= 0.0f || clip.height <= 0.0f) return;
	Rect scissor = {
		.x = (float)(int)clip.x,
		.y = (float)(int)clip.y,
		.width = (float)(int)clip.width,
		.height = (float)(int)clip.height,
	};
	render::render_workspace_push_clip(scissor);
	ui::rect_contrast_ring(r, radius, inner, outer, accent);
	render::render_workspace_pop_clip();
}

fn void ImportIndex.draw_connected_card_rings(&self, project::Project* project, RLCamera2D camera)
{
	if (mode() == ArrowMode.OFF) return;
	if (camera.zoom < g_import_settings.min_zoom) return;
	int active = edge_active_card(project);
	if (active < 0 || project.cards.len() == 0) return;
	self.ensure_edges(project);
	if (self.edges.len() == 0) return;
	Rect visible = project::expand_rect(project::visible_world_rect(camera), 64.0f);
	@pool()
	{
		bool[] connected = alloc::new_array(tmem, bool, (sz)project.cards.len());
		for (sz i = 0; i < self.edges.len(); i++)
		{
			ImportEdge* edge = self.edges.get_ref(i);
			if (!edge_related(edge, active)) continue;
			int other = edge.source_card == active ? edge.target_card : edge.source_card;
			if (other >= 0 && other < (int)project.cards.len() && other != active) connected[(sz)other] = true;
		}
		float zoom            = camera.zoom > 0.0f ? camera.zoom : 1.0f;
		float inner           = card::screen_thickness(ui::pxf(2.0f), zoom);
		float outer           = card::screen_thickness(ui::pxf(3.5f), zoom);
		RLColor selected_ring = theme::current().focus_ring;
		bool clip_active      = project.editing && active == project.focused && active < (int)project.cards.len();
		Rect active_screen    = { };
		if (clip_active)
		{
			Rect ar      = project.cards[active].effective_rect();
			RLVector2 tl = rl::get_world_to_screen2d({ ar.x, ar.y }, camera);
			RLVector2 br = rl::get_world_to_screen2d({ ar.x + ar.width, ar.y + ar.height }, camera);
			active_screen = { .x = tl[0], .y = tl[1], .width = br[0] - tl[0], .height = br[1] - tl[1] };
		}
		for (sz i = 0; i < project.cards.len(); i++)
		{
			if (!connected[i] || (int)i == active || !project.card_visible((int)i)) continue;
			Rect r = project.cards[i].effective_rect();
			if (!project::rect_intersects(r, visible)) continue;
			float radius   = ui::style_card_radius() / zoom;
			RLColor accent = connected_card_ring_color(project, (int)i, selected_ring);
			if (!clip_active)
			{
				ui::rect_contrast_ring(r, radius, inner, outer, accent);
				continue;
			}
			int sw  = rl::get_screen_width();
			int sh  = rl::get_screen_height();
			int ax0 = (int)math::floor(active_screen.x);
			int ay0 = (int)math::floor(active_screen.y);
			int ax1 = (int)math::ceil(active_screen.x + active_screen.width);
			int ay1 = (int)math::ceil(active_screen.y + active_screen.height);
			ax0 = math::max(ax0, 0);
			ay0 = math::max(ay0, 0);
			ax1 = math::min(ax1, sw);
			ay1 = math::min(ay1, sh);
			Rect[4] strips = {
				{ 0.0f, 0.0f, (float)sw, (float)ay0 },
				{ 0.0f, (float)ay1, (float)sw, (float)(sh - ay1) },
				{ 0.0f, (float)ay0, (float)ax0, (float)(ay1 - ay0) },
				{ (float)ax1, (float)ay0, (float)(sw - ax1), (float)(ay1 - ay0) },
			};
			for (int strip = 0; strip < 4; strip++)
			{
				draw_ring_in_clip(r, radius, inner, outer, accent, strips[strip]);
			}
		}
	};
}

fn bool ImportIndex.hit_test(&self, project::Project* project, RLCamera2D camera, RLVector2 world)
{
	self.hover.valid = false;
	if (!g_import_settings.enabled || camera.zoom < g_import_settings.min_zoom) return false;
	float zoom      = camera.zoom > 0.0f ? camera.zoom : 1.0f;
	float threshold = g_import_settings.hit_tolerance / zoom;
	Rect visible    = project::expand_rect(project::visible_world_rect(camera), 64.0f);
	int active      = edge_active_card(project);
	if (g_import_settings.related_only && active < 0) return false;
	self.ensure_edges(project);

	float best = threshold;
	for (sz i = 0; i < self.edges.len(); i++)
	{
		ImportEdge* edge = self.edges.get_ref(i);
		if (g_import_settings.related_only && !edge_related(edge, active)) continue;
		if (!edge_visible(project, edge, visible)) continue;
		EdgeRoute* route;
		float length;
		if (!self.edge_route_cached(project, edge, i, zoom, &route, &length)) continue;
		float d = route_distance(route, world);
		if (d > best) continue;
		best = d;
		self.hover.valid = true;
		self.hover.source = edge.source_card;
		self.hover.ref_index = edge.source_ref;
		self.hover.target = edge.target_card;
		self.hover.world = world;
		self.hover.grouped = edge.count > 1;
		self.hover.group_count = edge.count;
	}
	return self.hover.valid;
}

fn void ImportIndex.draw(&self, project::Project* project, RLCamera2D camera, RLFont font)
{
	if (!g_import_settings.enabled) return;
	if (camera.zoom < g_import_settings.min_zoom) return;
	int active = edge_active_card(project);
	if (g_import_settings.related_only && active < 0) return;
	Rect visible = project::expand_rect(project::visible_world_rect(camera), 64.0f);
	self.ensure_edges(project);
	bool all_on_top = mode() == ArrowMode.ALL_ON_TOP;

	int drawn = 0;
	for (sz i = 0; i < self.edges.len() && drawn < ARROW_MAX_PER_FRAME; i++)
	{
		ImportEdge* edge = self.edges.get_ref(i);
		if (!all_on_top)
		{
			bool related = edge_related(edge, active);
			if (g_import_settings.related_only)
			{
				if (!related) continue;
				if (active >= 0) continue;
			}
			else if (active >= 0 && related)
			{
				continue;
			}
		}
		if (!edge_visible(project, edge, visible)) continue;
		bool hovered = self.hover.valid && self.hover.source == edge.source_card
			&& self.hover.ref_index == edge.source_ref;
		draw_edge(project, self, edge, i, camera, font, active, hovered);
		drawn++;
	}
}

fn void ImportIndex.draw_active_overlay(&self, project::Project* project, RLCamera2D camera, RLFont font)
{
	if (!g_import_settings.enabled || mode() == ArrowMode.ALL_ON_TOP) return;
	if (camera.zoom < g_import_settings.min_zoom) return;
	int active = edge_active_card(project);
	if (active < 0) return;
	Rect visible = project::expand_rect(project::visible_world_rect(camera), 64.0f);
	self.ensure_edges(project);

	int drawn = 0;
	for (sz i = 0; i < self.edges.len() && drawn < ARROW_MAX_PER_FRAME; i++)
	{
		ImportEdge* edge = self.edges.get_ref(i);
		if (!edge_related(edge, active)) continue;
		if (!edge_visible(project, edge, visible)) continue;
		bool hovered = self.hover.valid && self.hover.source == edge.source_card
			&& self.hover.ref_index == edge.source_ref;
		draw_edge(project, self, edge, i, camera, font, active, hovered);
		drawn++;
	}
}

fn String import_tooltip_keyword(language::Language lang, String kind)
{
	if (lang == language::Language.SLANG && kind.compare_to("import") == 0) return "import";
	switch (lang)
	{
		case language::Language.C:
		case language::Language.CPP:
		case language::Language.GLSL:
		case language::Language.HLSL:
		case language::Language.SLANG:
		case language::Language.METAL:
			return "#include";
		default:
			return "import";
	}
}

fn void ImportIndex.draw_tooltip(&self, project::Project* project, RLFont font)
{
	if (!g_import_settings.enabled) return;
	if (!self.hover.valid) return;
	if (self.hover.source < 0 || self.hover.source >= (int)project.cards.len()) return;
	FileCard* card   = &project.cards[self.hover.source];
	ImportRef[] refs = self.imports_for((String)card.path);
	if (self.hover.ref_index >= refs.len) return;
	ImportRef ref = refs[self.hover.ref_index];

	@pool()
	{
		String source_name = rl::get_file_name((ZString)card.path.ptr).str_view();
		String keyword     = import_tooltip_keyword(language::language_for_path((String)card.path), ref.kind);
		String group       = self.hover.grouped
			? string::format(tmem, "\n%d imports grouped", (long)self.hover.group_count)
			: "";
		String markdown;
		if (ref.resolved)
		{
			String target_name = "";
			int*? target       = self.card_paths.get_ref(ref.target_path);
			if (catch err = target)
			{
				target_name = "";
			}
			else
			{
				target_name = rl::get_file_name((ZString)project.cards[*target].path.ptr).str_view();
			}
			markdown = string::format(
				tmem,
				"`%s %s`\n%s:%d -> %s%s",
				keyword,
				ref.specifier,
				source_name,
				(long)(ref.line + 1),
				target_name,
				group
			);
		}
		else
		{
			markdown = string::format(
				tmem,
				"`%s %s`\n%s:%d (unresolved)%s",
				keyword,
				ref.specifier,
				source_name,
				(long)(ref.line + 1),
				group
			);
		}
		hover::draw_hover(markdown, input::mouse_position(), font);
	};
}