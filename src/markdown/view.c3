module yun::markdown;

import raylib6::rl;
import std::collections::list;
import std::core::mem::alloc;
import std::math::geometry;
import yun::highlight;
import yun::text;
import yun::theme;
import yun::ui;

fn View* view_create(Allocator allocator)
{
	View* view = alloc::new(allocator, View);
	view.allocator = allocator;
	view.doc = null;
	view.layout = null;
	view.code_spans.init(allocator);
	view.doc_table_id = 0;
	view.doc_edit_count = 0;
	view.selection = (MdViewSelection) { };
	view.layout_width = -1.0f;
	view.layout_char_width = 0.0f;
	view.layout_font_size = 0.0f;
	view.layout_line_height = 0.0f;
	view.dirty = true;
	return view;
}

fn void view_mark_dirty(View* view)
{
	if (view) view.dirty = true;
}

fn void view_destroy(View* view, Allocator allocator)
{
	if (!view) return;
	view_selection_reset(view);
	if (view.doc) free_document(view.doc, allocator);
	if (view.layout) free_layout(view.layout, allocator);
	view.code_spans.free();
	alloc::free(allocator, view);
}

fn void view_ensure(View* view, PieceTable* table, float width, float char_width, float font_size, float line_height)
{
	if (!view) return;
	bool same_params = view.layout != null && view.layout_width == width && view.layout_char_width == char_width
		&& view.layout_font_size == font_size
		&& view.layout_line_height == line_height;
	bool same_source = table != null && view.doc != null && view.doc_table_id == table.identity
		&& view.doc_edit_count == table.edit_count;
	if (!view.dirty && same_params && same_source) return;

	if (!table)
	{
		view_selection_reset(view);
		if (view.doc) free_document(view.doc, view.allocator);
		if (view.layout) free_layout(view.layout, view.allocator);
		view.doc = null;
		view.layout = null;
		view.doc_table_id = 0;
		view.doc_edit_count = 0;
		view.dirty = false;
		return;
	}

	bool rebuilt_doc = false;
	if (!same_source)
	{
		if (view.doc) free_document(view.doc, view.allocator);
		view.doc = null;
		usz len = table.length();
		@pool()
		{
			String src = len > 0 ? table.slice(0, len, tmem) : "";
			view.doc = parse(view.allocator, src);
		};
		view.doc_table_id = table.identity;
		view.doc_edit_count = table.edit_count;
		rebuilt_doc = true;
	}

	if (rebuilt_doc || !same_params || view.layout == null)
	{
		view_selection_reset(view);
		if (view.layout) free_layout(view.layout, view.allocator);
		view.layout = layout(view.allocator, view.doc, width, char_width, font_size, line_height);
		view.layout_width = width;
		view.layout_char_width = char_width;
		view.layout_font_size = font_size;
		view.layout_line_height = line_height;
	}
	view.dirty = false;
}

fn float view_content_height(
	View* view,
	PieceTable* table,
	float width,
	float char_width,
	float font_size,
	float line_height
)
{
	view_ensure(view, table, width, char_width, font_size, line_height);
	if (!view.layout) return 0.0f;
	return view.layout.height;
}

fn usz view_block_offset_at(View* view, float y)
{
	if (!view.layout) return 0;
	List{MdAnchor}* anchors = &view.layout.anchors;
	sz lo                   = 0;
	sz hi                   = anchors.len();
	while (lo < hi)
	{
		sz mid = (lo + hi) / 2;
		if ((*anchors)[mid].y <= y)
		{
			lo = mid + 1;
		}
		else
		{
			hi = mid;
		}
	}
	if (lo <= 0) return 0;
	return (*anchors)[lo - 1].offset;
}

fn RLColor style_color(MdStyle style)
{
	Theme* t = theme::current();
	switch (style)
	{
		case MdStyle.TEXT:
			return t.editor_text;
		case MdStyle.HEADING:
			return t.syn_keyword;
		case MdStyle.STRONG:
			return t.syn_type;
		case MdStyle.EM:
			return t.syn_attribute;
		case MdStyle.CODE:
			return t.editor_text;
		case MdStyle.LINK:
			return theme::ensure_contrast(t.link, theme::blend(t.card_body, t.window_bg), 4.5f);
		case MdStyle.QUOTE:
			return t.panel_dim;
	}
}

fn RLColor rect_color(MdRectKind kind)
{
	Theme* t = theme::current();
	switch (kind)
	{
		case MdRectKind.CODE_BG:
			return t.panel_bg_alt;
		case MdRectKind.QUOTE_BAR:
			return t.panel_border;
		case MdRectKind.BULLET:
			return t.panel_dim;
		case MdRectKind.RULE:
			return t.panel_border;
		case MdRectKind.TABLE_HEADER:
			return t.panel_bg_alt;
		case MdRectKind.TABLE_BORDER:
			return t.panel_border;
	}
}

fn void apply_scissor(Rect area, RLCamera2D camera)
{
	RLVector2 tl = rl::get_world_to_screen2d({ area.x, area.y }, camera);
	RLVector2 br = rl::get_world_to_screen2d({ area.x + area.width, area.y + area.height }, camera);
	rl::begin_scissor_mode((int)tl[0], (int)tl[1], (int)(br[0] - tl[0]), (int)(br[1] - tl[1]));
}

fn void draw_run(RLFont font, MdRun run, float x, float y, RLColor color)
{
	@pool()
	{
		ZString z = run.text.zstr_tcopy();
		rl::draw_text_ex(font, z, { x, y }, run.size, 0.0f, color);
		if (run.bold) rl::draw_text_ex(font, z, { x + 1.0f, y }, run.size, 0.0f, color);
	};
}

fn void draw_code_run(
	highlight::Highlighter* hl,
	MdRun run,
	float x,
	float y,
	float char_width,
	RLFont font,
	List{highlight::Span}* spans
)
{
	draw_run(font, run, x, y, style_color(MdStyle.CODE));
	if (!hl || run.src_end <= run.src_start) return;
	hl.runs_for_line(run.src_start, run.src_end, spans);
	foreach (highlight::Span span : *spans)
	{
		usz s = span.start > run.src_start ? (usz)(span.start - run.src_start) : 0;
		usz e = span.end < run.src_end ? (usz)(span.end - run.src_start) : run.text.len;
		if (e > run.text.len) e = run.text.len;
		if (s >= e) continue;
		draw_run(
			font,
			{ .text = run.text[s:e - s], .size = run.size, .bold = false },
			x + (float)s * char_width,
			y,
			highlight::role_color(span.role)
		);
	}
}

fn float view_draw(
	View* view,
	PieceTable* table,
	Rect area,
	float scroll,
	RLCamera2D camera,
	RLFont font,
	float font_size,
	float char_width,
	float line_height,
	highlight::Highlighter* hl
)
{
	if (!view) return 0.0f;
	view_ensure(view, table, area.width, char_width, font_size, line_height);
	MdLayout* l = view.layout;
	if (!l) return 0.0f;

	apply_scissor(area, camera);

	sz rect_first = 0;
	if (l.rects_sorted)
	{
		float min_y = scroll - l.max_rect_height;
		sz lo       = 0;
		sz hi       = l.rects.len();
		while (lo < hi)
		{
			sz mid = (lo + hi) / 2;
			if (l.rects[mid].rect.y < min_y)
			{
				lo = mid + 1;
			}
			else
			{
				hi = mid;
			}
		}
		rect_first = lo;
	}
	for (sz ri = rect_first; ri < l.rects.len(); ri++)
	{
		MdRect r = l.rects[ri];
		float ry = area.y + r.rect.y - scroll;
		if (ry + r.rect.height < area.y || ry > area.y + area.height) continue;
		Rect rr = { .x = area.x + r.rect.x, .y = ry, .width = r.rect.width, .height = r.rect.height };
		if (r.kind == MdRectKind.CODE_BG || r.kind == MdRectKind.TABLE_HEADER)
		{
			ui::rounded_rect(rr, ui::row_radius(), rect_color(r.kind));
		}
		else
		{
			rl::draw_rectangle_rec(rr, rect_color(r.kind));
		}
	}

	view_selection_draw(view, area, scroll);

	sz run_first = 0;
	if (l.runs_sorted)
	{
		float min_y = scroll - l.max_run_size;
		sz lo       = 0;
		sz hi       = l.runs.len();
		while (lo < hi)
		{
			sz mid = (lo + hi) / 2;
			if (l.runs[mid].y < min_y)
			{
				lo = mid + 1;
			}
			else
			{
				hi = mid;
			}
		}
		run_first = lo;
	}
	for (sz ri = run_first; ri < l.runs.len(); ri++)
	{
		MdRun run = l.runs[ri];
		float ry  = area.y + run.y - scroll;
		if (ry + run.size < area.y) continue;
		if (ry > area.y + area.height) break;
		float rx = area.x + run.x;
		if (run.style == MdStyle.CODE && hl && run.src_end > run.src_start)
		{
			draw_code_run(hl, run, rx, ry, char_width, font, &view.code_spans);
			continue;
		}
		RLColor color = style_color(run.style);
		draw_run(font, run, rx, ry, color);
		if (run.style == MdStyle.LINK)
		{
			rl::draw_rectangle(
				(int)rx,
				(int)(ry + run.size * 0.95f),
				(int)((float)run.text.len * char_width),
				1,
				color
			);
		}
	}

	rl::end_scissor_mode();

	float max = l.height - area.height;
	return max > 0.0f ? max : 0.0f;
}