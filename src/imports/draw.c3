module yun::imports;

import raylib6::rl;
import std::core::mem::alloc;
import std::math;
import yun::card;
import yun::language;
import yun::hover;
import yun::project;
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
	rl::draw_line_ex(tip, left, thick, color);
	rl::draw_line_ex(tip, right, thick, color);
}

fn void draw_styled_line(RLVector2 p1, RLVector2 p2, float thick, float zoom, ArrowStyle style, RLColor color)
{
	if (style == ArrowStyle.SOLID)
	{
		rl::draw_line_ex(p1, p2, thick, color);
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
		float end = pos + segment;
		if (end > len) end = len;
		if (on)
		{
			rl::draw_line_ex(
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

fn void route_point(EdgeRoute* route, float x, float y)
{
	if (route.count > 0)
	{
		RLVector2 last = route.points[(usz)route.count - 1];
		if (math::abs(last[0] - x) < 0.01f && math::abs(last[1] - y) < 0.01f) return;
	}
	if (route.count >= ORTHO_ROUTE_POINTS) return;
	route.points[(usz)route.count] = { x, y };
	route.count++;
}

fn bool edge_route(project::Project* project, ImportEdge* edge, float zoom, EdgeRoute* out)
{
	out.count = 0;
	if (edge.source_card < 0 || edge.source_card >= (int)project.cards.len()) return false;
	if (edge.target_card < 0 || edge.target_card >= (int)project.cards.len()) return false;
	Rect source = project.cards[edge.source_card].effective_rect();
	Rect target = project.cards[edge.target_card].effective_rect();
	if (source.width <= 0.0f || source.height <= 0.0f) return false;
	if (target.width <= 0.0f || target.height <= 0.0f) return false;
	float stub = ui::pxf(ORTHO_STUB_PX);
	float head = g_import_settings.arrowhead_size / zoom;
	if (project::rect_intersects(source, target))
	{
		float lane_y = math::min(source.y, target.y) - math::max(stub * 1.5f, head + 6.0f / zoom);
		float sx     = source.x + source.width * 0.72f;
		float tx     = target.x + target.width * 0.28f;
		route_point(out, sx, source.y);
		route_point(out, sx, lane_y);
		route_point(out, tx, lane_y);
		route_point(out, tx, target.y);
		return out.count >= 2;
	}

	float source_x  = source.x + source.width * 0.5f;
	float source_y  = source.y + source.height * 0.5f;
	float target_x  = target.x + target.width * 0.5f;
	float target_y  = target.y + target.height * 0.5f;
	float gap_x     = math::max(target.x - (source.x + source.width), source.x - (target.x + target.width));
	float gap_y     = math::max(target.y - (source.y + source.height), source.y - (target.y + target.height));
	bool horizontal = gap_x >= gap_y;
	if (horizontal && gap_x <= 0.0f && gap_y > 0.0f) horizontal = false;
	if (!horizontal && gap_y <= 0.0f && gap_x > 0.0f) horizontal = true;
	if (horizontal && gap_x < stub * 2.0f + head)
	{
		float lane_y = math::min(source.y, target.y) - math::max(stub, head + 4.0f / zoom);
		route_point(out, source_x, source.y);
		route_point(out, source_x, lane_y);
		route_point(out, target_x, lane_y);
		route_point(out, target_x, target.y);
	}
	else if (!horizontal && gap_y < stub * 2.0f + head)
	{
		float lane_x = math::min(source.x, target.x) - math::max(stub, head + 4.0f / zoom);
		route_point(out, source.x, source_y);
		route_point(out, lane_x, source_y);
		route_point(out, lane_x, target_y);
		route_point(out, target.x, target_y);
	}
	else if (horizontal)
	{
		bool right   = target_x >= source_x;
		RLVector2 p1 = { right ? source.x + source.width : source.x, source_y };
		RLVector2 p2 = { right ? target.x : target.x + target.width, target_y };
		RLVector2 o1 = { p1[0] + (right ? stub : -stub), p1[1] };
		RLVector2 o2 = { p2[0] + (right ? -stub : stub), p2[1] };
		float mid_x  = (o1[0] + o2[0]) * 0.5f;
		route_point(out, p1[0], p1[1]);
		route_point(out, o1[0], o1[1]);
		route_point(out, mid_x, o1[1]);
		route_point(out, mid_x, o2[1]);
		route_point(out, o2[0], o2[1]);
		route_point(out, p2[0], p2[1]);
	}
	else
	{
		bool down    = target_y >= source_y;
		RLVector2 p1 = { source_x, down ? source.y + source.height : source.y };
		RLVector2 p2 = { target_x, down ? target.y : target.y + target.height };
		RLVector2 o1 = { p1[0], p1[1] + (down ? stub : -stub) };
		RLVector2 o2 = { p2[0], p2[1] + (down ? -stub : stub) };
		float mid_y  = (o1[1] + o2[1]) * 0.5f;
		route_point(out, p1[0], p1[1]);
		route_point(out, o1[0], o1[1]);
		route_point(out, o1[0], mid_y);
		route_point(out, o2[0], mid_y);
		route_point(out, o2[0], o2[1]);
		route_point(out, p2[0], p2[1]);
	}
	return out.count >= 2;
}

fn float route_length(EdgeRoute* route)
{
	float total = 0.0f;
	for (int i = 1; i < route.count; i++)
	{
		RLVector2 a = route.points[(usz)i - 1];
		RLVector2 b = route.points[(usz)i];
		float dx    = b[0] - a[0];
		float dy    = b[1] - a[1];
		total += math::sqrt(dx * dx + dy * dy);
	}
	return total;
}

fn RLVector2 route_midpoint_len(EdgeRoute* route, float total)
{
	if (route.count == 0) return { 0.0f, 0.0f };
	if (total <= 0.0001f) return route.points[0];
	float wanted = total * 0.5f;
	float walked = 0.0f;
	for (int i = 1; i < route.count; i++)
	{
		RLVector2 a = route.points[(usz)i - 1];
		RLVector2 b = route.points[(usz)i];
		float dx    = b[0] - a[0];
		float dy    = b[1] - a[1];
		float len   = math::sqrt(dx * dx + dy * dy);
		if (walked + len >= wanted && len > 0.0001f)
		{
			float t = (wanted - walked) / len;
			return { a[0] + dx * t, a[1] + dy * t };
		}
		walked += len;
	}
	return route.points[(usz)route.count - 1];
}

fn RLVector2 route_midpoint(EdgeRoute* route)
{
	return route_midpoint_len(route, route_length(route));
}

fn float point_segment_distance(RLVector2 p, RLVector2 a, RLVector2 b)
{
	float abx   = b[0] - a[0];
	float aby   = b[1] - a[1];
	float apx   = p[0] - a[0];
	float apy   = p[1] - a[1];
	float denom = abx * abx + aby * aby;
	float t     = 0.0f;
	if (denom > 0.000001f) t = (apx * abx + apy * aby) / denom;
	if (t < 0.0f) t = 0.0f;
	if (t > 1.0f) t = 1.0f;
	float cx = a[0] + abx * t;
	float cy = a[1] + aby * t;
	float dx = p[0] - cx;
	float dy = p[1] - cy;
	return math::sqrt(dx * dx + dy * dy);
}

fn float route_distance(EdgeRoute* route, RLVector2 point)
{
	float best = 1000000000.0f;
	for (int i = 1; i < route.count; i++)
	{
		float d = point_segment_distance(point, route.points[(usz)i - 1], route.points[(usz)i]);
		if (d < best) best = d;
	}
	return best;
}

fn int edge_active_card(project::Project* project)
{
	if (project.focused >= 0 && project.focused < (int)project.cards.len()) return project.focused;
	if (project.selected >= 0 && project.selected < (int)project.cards.len()) return project.selected;
	if (project.hover_card >= 0 && project.hover_card < (int)project.cards.len()) return project.hover_card;
	return -1;
}

fn bool edge_related(ImportEdge* edge, int active)
{
	return active >= 0 && (edge.source_card == active || edge.target_card == active);
}

fn float color_distance_sq(RLColor a, RLColor b)
{
	float dr = (float)((int)a[0] - (int)b[0]);
	float dg = (float)((int)a[1] - (int)b[1]);
	float db = (float)((int)a[2] - (int)b[2]);
	return dr * dr + dg * dg + db * db;
}

fn RLColor connected_card_ring_color(project::Project* project, int card_index, RLColor selected_ring)
{
	if (card_index >= 0 && card_index < (int)project.cards.len()
		&& project.cards[card_index].color != card::ColorTag.NONE)
	{
		return card::color_tag_color(project.cards[card_index].color);
	}
	Theme* t              = theme::current();
	RLColor[4] candidates = { t.import_solid, t.palette_orange, t.palette_teal, t.palette_pink };
	RLColor best          = candidates[0];
	float best_distance   = color_distance_sq(best, selected_ring);
	for (int i = 1; i < 4; i++)
	{
		float distance = color_distance_sq(candidates[i], selected_ring);
		if (distance > best_distance)
		{
			best = candidates[i];
			best_distance = distance;
		}
		if (best_distance >= 80.0f * 80.0f) return best;
	}
	return best;
}

fn bool edge_connects_card(ImportEdge* edge, int active, int card)
{
	return active >= 0 && card >= 0 && card != active
		&& ((edge.source_card == active && edge.target_card == card)
			|| (edge.target_card == active && edge.source_card == card));
}

fn bool edge_visible(project::Project* project, ImportEdge* edge, Rect visible)
{
	if (edge.source_card < 0 || edge.source_card >= (int)project.cards.len()) return false;
	if (edge.target_card < 0 || edge.target_card >= (int)project.cards.len()) return false;
	if (!project.card_visible(edge.source_card) || !project.card_visible(edge.target_card)) return false;
	Rect source = project.cards[edge.source_card].effective_rect();
	Rect target = project.cards[edge.target_card].effective_rect();
	return project::rect_intersects(source, visible) && project::rect_intersects(target, visible);
}

fn bool route_rect_equal(Rect a, Rect b)
{
	return a.x == b.x && a.y == b.y && a.width == b.width && a.height == b.height;
}

fn bool ImportIndex.edge_route_cached(
	&self,
	project::Project* project,
	ImportEdge* edge,
	sz edge_index,
	float zoom,
	EdgeRoute** out_route,
	float* out_length
)
{
	if (edge_index >= self.route_cache.len()) return false;
	EdgeRouteCache* entry = self.route_cache.get_ref(edge_index);
	bool source_ok        = edge.source_card >= 0 && edge.source_card < (int)project.cards.len();
	bool target_ok        = edge.target_card >= 0 && edge.target_card < (int)project.cards.len();
	float stub            = ui::pxf(ORTHO_STUB_PX);
	float arrowhead       = g_import_settings.arrowhead_size;
	bool matches          = entry.valid && entry.source_card == edge.source_card
		&& entry.target_card == edge.target_card
		&& entry.card_count == (int)project.cards.len()
		&& entry.cards_revision == project.cards_revision
		&& entry.order_revision == project.order_revision
		&& entry.zoom == zoom
		&& entry.arrowhead_size == arrowhead
		&& entry.stub == stub;
	if (matches && source_ok && target_ok)
	{
		Rect source = project.cards[edge.source_card].effective_rect();
		Rect target = project.cards[edge.target_card].effective_rect();
		matches = route_rect_equal(entry.source_rect, source) && route_rect_equal(entry.target_rect, target);
	}
	if (!matches)
	{
		entry.valid = true;
		entry.source_card = edge.source_card;
		entry.target_card = edge.target_card;
		entry.card_count = (int)project.cards.len();
		entry.cards_revision = project.cards_revision;
		entry.order_revision = project.order_revision;
		entry.zoom = zoom;
		entry.arrowhead_size = arrowhead;
		entry.stub = stub;
		if (source_ok) entry.source_rect = project.cards[edge.source_card].effective_rect();
		if (target_ok) entry.target_rect = project.cards[edge.target_card].effective_rect();
		(void)edge_route(project, edge, zoom, &entry.route);
		entry.length = route_length(&entry.route);
		self.route_cache_builds++;
	}
	if (entry.route.count < 2)
	{
		*out_route = null;
		*out_length = 0.0f;
		return false;
	}
	*out_route = &entry.route;
	*out_length = entry.length;
	return true;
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
		rl::draw_circle_v(route.points[(usz)i], joint_radius, color);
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
	rl::begin_scissor_mode((int)clip.x, (int)clip.y, (int)clip.width, (int)clip.height);
	ui::rect_contrast_ring(r, radius, inner, outer, accent);
	rl::end_scissor_mode();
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
			if (ax0 < 0) ax0 = 0;
			if (ay0 < 0) ay0 = 0;
			if (ax1 > sw) ax1 = sw;
			if (ay1 > sh) ay1 = sh;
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
		hover::draw_hover(markdown, rl::get_mouse_position(), font);
	};
}