module yun::imports;

import raylib6::rl;
import std::math;
import yun::card;
import yun::project;
import yun::theme;
import yun::ui;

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
	t = math::clamp(t, 0.0f, 1.0f);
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