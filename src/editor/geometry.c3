module yun::editor;

import raylib6::rl;
import std::core::dstring;
import std::math;
import yun::card;
import yun::lsp;
import yun::text;
import yun::ui;

fn float min_card_width(EditorMetrics metrics)
{
	return (80.0f + 6.0f) * metrics.char_width + metrics.padding_x * 2.0f;
}

fn float min_card_height(EditorMetrics metrics)
{
	return 30.0f * metrics.line_height + ui::pxf(card::CARD_TITLE_HEIGHT) + metrics.padding_y * 2.0f;
}

struct EditorMetrics
{
	float char_width;
	float line_height;
	float padding_x;
	float padding_y;
	float font_size;
}

fn EditorMetrics default_metrics()
{
	return {
		.char_width = 8.0f,
		.line_height = 16.0f,
		.padding_x = g_editor_settings.padding_x,
		.padding_y = g_editor_settings.padding_y,
		.font_size = (float)FONT_SIZE_DEFAULT,
	};
}

fn RLVector2 default_card_size(EditorMetrics metrics)
{
	return { min_card_width(metrics), min_card_height(metrics) };
}

struct VisibleRange
{
	usz first;
	usz last;
}

enum CardRegion
{
	NONE,
	HANDLE,
	MAXIMIZE,
	MINIMIZE,
	PREVIEW,
	TITLE,
	BODY,
}

fn VisibleRange visible_lines(usz line_count, float scroll_y, float viewport_height, float line_height)
{
	VisibleRange range;
	if (line_height <= 0.0f || line_count == 0)
	{
		range.first = 0;
		range.last = 0;
		return range;
	}
	usz first = (usz)math::floor(math::max(scroll_y / line_height, 0.0f));
	usz last  = (usz)math::ceil((scroll_y + viewport_height) / line_height) + 1;
	if (first > line_count) first = line_count;
	if (last > line_count) last = line_count;
	if (last < first) last = first;
	range.first = first;
	range.last = last;
	return range;
}

fn float line_top_y(usz line, float scroll_y, EditorMetrics metrics)
{
	return (float)line * metrics.line_height - scroll_y;
}

fn float line_y(usz line, float scroll_y, EditorMetrics metrics)
{
	return metrics.padding_y + (float)line * metrics.line_height - scroll_y;
}

fn float x_for_column(usz column, EditorMetrics metrics)
{
	return metrics.padding_x + (float)column * metrics.char_width;
}

fn int tab_columns()
{
	return g_editor_settings.indent_width > 0 ? g_editor_settings.indent_width : 1;
}

fn String expand_tabs(String text, int width, Allocator allocator)
{
	if (width < 1) width = 1;
	bool has_tab = false;
	for (usz i = 0; i < text.len; i++)
	{
		if (text[i] == '\t')
		{
			has_tab = true;
			break;
		}
	}
	if (!has_tab) return text.copy(allocator);
	DString out;
	out.init(allocator, (sz)(text.len + 8));
	for (usz i = 0; i < text.len; i++)
	{
		char c = text[i];
		if (c == '\t')
		{
			for (int s = 0; s < width; s++) out.append_char(' ');
		}
		else
		{
			out.append_char(c);
		}
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn usz column_for_offset(PieceTable* table, usz line, usz offset)
{
	usz start = table.line_start(line);
	if (offset <= start) return 0;
	usz pos    = start;
	usz column = 0;
	int tabs   = tab_columns();
	while (pos < offset && pos < table.length())
	{
		if (table.byte_at(pos) == '\t')
		{
			column += (usz)tabs;
		}
		else
		{
			column++;
		}
		pos = table.next_boundary(pos);
	}
	return column;
}

fn float gutter_width(usz line_count, EditorMetrics metrics)
{
	if (!g_editor_settings.show_line_numbers) return 0.0f;
	usz digits = 1;
	usz n      = line_count > 0 ? line_count : 1;
	while (n >= 10)
	{
		n /= 10;
		digits++;
	}
	return (float)digits * metrics.char_width + metrics.char_width + metrics.padding_x * 0.5f;
}

fn usz max_line_columns(PieceTable* table, VisibleRange range)
{
	usz max_columns = 0;
	for (usz line = range.first; line < range.last; line++)
	{
		usz columns = column_for_offset(table, line, table.line_start(line) + line_length_bytes(table, line));
		if (columns > max_columns) max_columns = columns;
	}
	return max_columns;
}

fn float content_width(PieceTable* table, VisibleRange range, EditorMetrics metrics)
{
	return x_for_column(max_line_columns(table, range), metrics);
}

fn EditorMetrics metrics_for_font(RLFont font, float font_size)
{
	EditorMetrics metrics;
	RLVector2 size = rl::measure_text_ex(font, "M", font_size, 0.0f);
	metrics.char_width = size[0];
	metrics.line_height = font_size * g_editor_settings.line_height;
	metrics.padding_x = g_editor_settings.padding_x;
	metrics.padding_y = g_editor_settings.padding_y;
	metrics.font_size = font_size;
	return metrics;
}

fn Rect inner_rect(Rect card_rect, EditorMetrics metrics, float bottom_reserve = 0.0f)
{
	float reserve = bottom_reserve > 0.0f ? bottom_reserve : 0.0f;
	float width   = card_rect.width - metrics.padding_x * 2.0f;
	float height  = card_rect.height - ui::pxf(card::CARD_TITLE_HEIGHT) - metrics.padding_y * 2.0f - reserve;
	if (width < 0.0f) width = 0.0f;
	if (height < 0.0f) height = 0.0f;
	return {
		.x = card_rect.x + metrics.padding_x,
		.y = card_rect.y + ui::pxf(card::CARD_TITLE_HEIGHT) + metrics.padding_y,
		.width = width,
		.height = height,
	};
}

fn CardRegion region_at(FileCard* card, RLVector2 world, EditorMetrics metrics, RLCamera2D camera, bool title_buttons)
{
	if (!card.contains(world)) return CardRegion.NONE;
	if (card.resize_handle_at(world, camera) >= 0) return CardRegion.HANDLE;
	if (card.preview_marker_hit(world, camera.zoom, title_buttons)) return CardRegion.PREVIEW;
	if (card.maximize_marker_hit(world, camera.zoom, title_buttons)) return CardRegion.MAXIMIZE;
	if (card.minimize_marker_hit(world, camera.zoom, title_buttons)) return CardRegion.MINIMIZE;
	if (card.open && world[1] >= card.rect.y + ui::pxf(card::CARD_TITLE_HEIGHT)) return CardRegion.BODY;
	return CardRegion.TITLE;
}

fn Rect world_rect_to_screen(Rect area, RLCamera2D camera)
{
	RLVector2 tl = rl::get_world_to_screen2d({ area.x, area.y }, camera);
	RLVector2 br = rl::get_world_to_screen2d({ area.x + area.width, area.y + area.height }, camera);
	return { .x = tl[0], .y = tl[1], .width = br[0] - tl[0], .height = br[1] - tl[1] };
}

fn float max_scroll(usz line_count, EditorMetrics metrics, float area_height, FoldSet* folds = null)
{
	usz visible   = folds ? folds.visible_count(line_count) : line_count;
	float content = (float)visible * metrics.line_height + metrics.padding_y * 2.0f;
	float max     = content - area_height;
	return max > 0.0f ? max : 0.0f;
}

fn Rect caret_rect(
	PieceTable* table,
	Rect area,
	float scroll_y,
	float scroll_x,
	EditorMetrics metrics,
	usz cursor,
	lsp::InlayHint[] hints,
	FoldSet* folds = null
)
{
	usz line    = table.line_of(cursor);
	usz column  = visual_column_for_offset(table, line, cursor, hints);
	usz row     = folds ? folds.visible_line_for(table.line_count(), line) : line;
	float x     = area.x + (float)column * metrics.char_width - scroll_x;
	float y     = area.y + (float)row * metrics.line_height - scroll_y;
	float width = metrics.char_width > 0.0f ? metrics.char_width : 1.0f;
	return { .x = x, .y = y, .width = width, .height = metrics.line_height };
}

fn Rect match_rect(
	PieceTable* table,
	Rect area,
	float scroll_y,
	float scroll_x,
	EditorMetrics metrics,
	usz start,
	usz end,
	lsp::InlayHint[] hints,
	FoldSet* folds = null
)
{
	usz line        = table.line_of(start);
	usz col         = visual_column_for_offset(table, line, start, hints);
	usz line_end    = table.line_start(line) + line_length_bytes(table, line);
	usz end_clamped = end > line_end ? line_end : end;
	usz end_col     = end_clamped > start ? visual_column_for_offset(table, line, end_clamped, hints) : col;
	usz row         = folds ? folds.visible_line_for(table.line_count(), line) : line;
	float x         = area.x + (float)col * metrics.char_width - scroll_x;
	float y         = area.y + (float)row * metrics.line_height - scroll_y;
	float width     = (float)(end_col - col) * metrics.char_width;
	if (width <= 0.0f) width = metrics.char_width;
	return { .x = x, .y = y, .width = width, .height = metrics.line_height };
}

fn Rect selection_rect_for_line(
	usz start_col,
	usz end_col,
	usz line,
	Rect area,
	float scroll_y,
	float scroll_x,
	EditorMetrics metrics
)
{
	float x = area.x + (float)start_col * metrics.char_width - scroll_x;
	float w = (float)(end_col - start_col) * metrics.char_width;
	float y = area.y + (float)line * metrics.line_height - scroll_y;
	if (w < metrics.char_width) w = metrics.char_width;
	return { .x = x, .y = y, .width = w, .height = metrics.line_height };
}

fn void diagnostic_offsets(PieceTable* table, lsp::LspDiagnostic diag, usz* start, usz* end)
{
	*start = lsp::offset_from_position(table, diag.start_line, diag.start_character);
	*end = lsp::offset_from_position(table, diag.end_line, diag.end_character);
	if (*end < *start) *end = *start;
}

fn bool diagnostic_contains(PieceTable* table, lsp::LspDiagnostic diag, usz offset)
{
	usz start = 0;
	usz end   = 0;
	diagnostic_offsets(table, diag, &start, &end);
	if (end == start) end = start + 1;
	return offset >= start && offset < end;
}

fn float scroll_to_reveal(
	PieceTable* table,
	EditorMetrics metrics,
	float area_height,
	usz cursor,
	float current_scroll,
	FoldSet* folds = null
)
{
	usz line_count = table.line_count();
	usz line       = table.line_of(cursor);
	usz row        = folds ? folds.visible_line_for(line_count, line) : line;
	float top      = (float)row * metrics.line_height;
	float bottom   = top + metrics.line_height;
	float margin   = (float)g_editor_settings.scroll_margin_lines * metrics.line_height;
	float scroll   = current_scroll;
	if (top < scroll + margin) scroll = top - margin;
	if (bottom > scroll + area_height - margin) scroll = bottom - area_height + margin;
	if (scroll < 0.0f) scroll = 0.0f;
	float max = max_scroll(line_count, metrics, area_height, folds);
	if (scroll > max) scroll = max;
	return scroll;
}

fn float scroll_x_to_reveal(
	PieceTable* table,
	EditorMetrics metrics,
	float area_width,
	usz cursor,
	float current_scroll_x,
	lsp::InlayHint[] hints
)
{
	usz line     = table.line_of(cursor);
	usz column   = visual_column_for_offset(table, line, cursor, hints);
	float left   = (float)column * metrics.char_width;
	float right  = left + metrics.char_width;
	float margin = metrics.char_width * 4.0f;
	float scroll = current_scroll_x;
	if (left < scroll + margin) scroll = left - margin;
	if (right > scroll + area_width - margin) scroll = right - area_width + margin;
	if (scroll < 0.0f) scroll = 0.0f;
	return scroll;
}

fn Rect gutter_rect(Rect card_rect, EditorMetrics metrics, usz line_count, float bottom_reserve = 0.0f)
{
	Rect inner = inner_rect(card_rect, metrics, bottom_reserve);
	inner.width = gutter_width(line_count, metrics);
	return inner;
}

fn Rect text_rect(Rect card_rect, EditorMetrics metrics, usz line_count, float bottom_reserve = 0.0f)
{
	Rect inner   = inner_rect(card_rect, metrics, bottom_reserve);
	float gutter = gutter_width(line_count, metrics);
	inner.x += gutter;
	inner.width -= gutter;
	if (inner.width < 0.0f) inner.width = 0.0f;
	return inner;
}

fn Rect current_line_rect(
	PieceTable* table,
	Rect area,
	float scroll_y,
	EditorMetrics metrics,
	usz cursor,
	FoldSet* folds = null
)
{
	usz line = table.line_of(cursor);
	usz row  = folds ? folds.visible_line_for(table.line_count(), line) : line;
	float y  = area.y + line_top_y(row, scroll_y, metrics);
	return { .x = area.x, .y = y, .width = area.width, .height = metrics.line_height };
}

fn Rect scrollbar_thumb(Rect area, float content_height, float scroll_y)
{
	Rect track = { .x = area.x + area.width - 4.0f, .y = area.y, .width = 4.0f, .height = area.height };
	return ui::scrollbar_thumb(track, content_height, area.height, scroll_y, false);
}