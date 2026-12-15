module yun::editor;

import libc;
import raylib6::rl;
import std::collections::list;
import std::core::dstring;
import std::core::mem::alloc;
import std::io::os;
import std::math;
import yun::card;
import yun::highlight;
import yun::input;
import yun::lsp;
import yun::markdown;
import yun::text;
import yun::theme;
import yun::ui;

const int MAX_DIAGNOSTIC_SEGMENTS = 512;
const int FONT_SIZE_MIN           = 8;
const int FONT_SIZE_MAX           = 48;
const int FONT_SIZE_DEFAULT       = 16;

struct EditorSettings
{
	float line_height;
	float padding_x;
	float padding_y;
	int caret_blink_ms;
	int scroll_margin_lines;
	int wheel_scroll_lines;
	bool show_line_numbers;
	bool vim_mode;
	int indent_width;
	bool indent_spaces;
	bool auto_indent;
	usz history_budget;
	int diagnostic_segments;
	int highlight_max_mb;
}

const EditorSettings DEFAULT_SETTINGS = {
	.line_height = 1.25f,
	.padding_x = 8.0f,
	.padding_y = 6.0f,
	.caret_blink_ms = 500,
	.scroll_margin_lines = 1,
	.wheel_scroll_lines = 3,
	.show_line_numbers = true,
	.vim_mode = false,
	.indent_width = 4,
	.indent_spaces = false,
	.auto_indent = true,
	.history_budget = text::HISTORY_BUDGET,
	.diagnostic_segments = MAX_DIAGNOSTIC_SEGMENTS,
	.highlight_max_mb = 4,
};

EditorSettings g_editor_settings = DEFAULT_SETTINGS;

fn EditorSettings settings()
{
	return g_editor_settings;
}

fn void set_settings(EditorSettings value)
{
	if (value.highlight_max_mb < 0) value.highlight_max_mb = 0;
	g_editor_settings = value;
}

fn usz highlight_max_bytes()
{
	if (g_editor_settings.highlight_max_mb <= 0) return 0;
	return (usz)g_editor_settings.highlight_max_mb * 1024u * 1024u;
}

fn bool highlight_allowed(PieceTable* table)
{
	usz limit = highlight_max_bytes();
	return limit == 0 || table.length() <= limit;
}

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

fn usz line_length_bytes(PieceTable* table, usz line)
{
	usz start = table.line_start(line);
	usz end   = line + 1 < table.line_count() ? table.line_start(line + 1) : table.length();
	usz len   = end - start;
	if (len > 0 && table.char_at(end - 1) == '\n') len--;
	return len;
}

fn String line_text(PieceTable* table, usz line, Allocator allocator)
{
	return table.slice(table.line_start(line), line_length_bytes(table, line), allocator);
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

fn uint text_columns(String text)
{
	uint columns = 0;
	for (usz i = 0; i < text.len; i++)
	{
		if (((int)text[i] & 0xC0) != 0x80) columns++;
	}
	return columns;
}

fn usz inlay_offset(PieceTable* table, lsp::InlayHint hint)
{
	return lsp::offset_from_position(table, hint.line, hint.character);
}

fn uint hint_columns_before(PieceTable* table, lsp::InlayHint[] hints, usz line, usz offset, bool inclusive)
{
	uint columns = 0;
	for (usz i = 0; i < hints.len; i++)
	{
		lsp::InlayHint hint = hints[i];
		if ((usz)hint.line != line) continue;
		usz at = inlay_offset(table, hint);
		if (inclusive ? at <= offset : at < offset) columns += text_columns(hint.label);
	}
	return columns;
}

fn sz hint_hidden_offset(PieceTable* table, lsp::InlayHint hint)
{
	if (hint.kind != 1) return -1;
	usz len = table.length();
	usz pos = inlay_offset(table, hint);
	while (pos < len && (table.byte_at(pos) == ' ' || table.byte_at(pos) == '\t')) pos++;
	if (pos + 1 >= len) return -1;
	if (table.byte_at(pos) != ':') return -1;
	char next = table.byte_at(pos + 1);
	if (next != '=' && next != ':') return -1;
	return (sz)pos;
}

fn uint hidden_columns_before(PieceTable* table, lsp::InlayHint[] hints, usz line, usz offset, bool inclusive)
{
	uint columns = 0;
	for (usz i = 0; i < hints.len; i++)
	{
		lsp::InlayHint hint = hints[i];
		if ((usz)hint.line != line) continue;
		sz hidden = hint_hidden_offset(table, hint);
		if (hidden < 0) continue;
		usz at = (usz)hidden;
		if (inclusive ? at <= offset : at < offset) columns++;
	}
	return columns;
}

fn bool is_hidden_offset(PieceTable* table, lsp::InlayHint[] hints, usz line, usz offset)
{
	for (usz i = 0; i < hints.len; i++)
	{
		lsp::InlayHint hint = hints[i];
		if ((usz)hint.line != line) continue;
		sz hidden = hint_hidden_offset(table, hint);
		if (hidden >= 0 && (usz)hidden == offset) return true;
	}
	return false;
}

fn sz hint_hidden_in_range(PieceTable* table, lsp::InlayHint[] hints, usz line, usz start, usz end)
{
	for (usz i = 0; i < hints.len; i++)
	{
		lsp::InlayHint hint = hints[i];
		if ((usz)hint.line != line) continue;
		sz hidden = hint_hidden_offset(table, hint);
		if (hidden < 0) continue;
		usz at = (usz)hidden;
		if (at >= start && at < end) return hidden;
	}
	return -1;
}

fn usz visual_column_for_offset(PieceTable* table, usz line, usz offset, lsp::InlayHint[] hints)
{
	return column_for_offset(
		table,
		line,
		offset
	) + hint_columns_before(
		table,
		hints,
		line,
		offset,
		true
	) - hidden_columns_before(table, hints, line, offset, false);
}

fn usz offset_for_visual_column(PieceTable* table, usz line, usz target, lsp::InlayHint[] hints)
{
	usz start  = table.line_start(line);
	usz end    = start + line_length_bytes(table, line);
	usz pos    = start;
	usz visual = 0;
	int tabs   = tab_columns();
	while (pos < end)
	{
		if (is_hidden_offset(table, hints, line, pos))
		{
			pos = table.next_boundary(pos);
			continue;
		}
		uint before = hint_columns_before(table, hints, line, pos, false);
		uint gap    = hint_columns_before(table, hints, line, pos, true) - before;
		if (gap > 0)
		{
			if (target < visual + gap) return pos;
			visual += gap;
		}
		uint width = table.byte_at(pos) == '\t' ? (uint)tabs : 1u;
		if (target < visual + width) return pos;
		visual += width;
		pos = table.next_boundary(pos);
	}
	return end;
}

fn usz offset_for_point(
	PieceTable* table,
	float local_x,
	float local_y,
	float scroll_y,
	float scroll_x,
	EditorMetrics metrics,
	lsp::InlayHint[] hints
)
{
	if (metrics.line_height <= 0.0f || metrics.char_width <= 0.0f) return 0;
	usz line_count = table.line_count();
	if (line_count == 0) return 0;

	float content_y = local_y + scroll_y - metrics.padding_y;
	sz line         = (sz)math::floor(content_y / metrics.line_height);
	if (line < 0) line = 0;
	if ((usz)line >= line_count) line = (sz)(line_count - 1);

	float content_x = local_x + scroll_x - metrics.padding_x;
	sz column       = (sz)math::round(content_x / metrics.char_width);
	if (column < 0) column = 0;

	return offset_for_visual_column(table, (usz)line, (usz)column, hints);
}

fn void selection_range(usz anchor, usz cursor, usz* start, usz* end)
{
	if (anchor < cursor)
	{
		*start = anchor;
		*end = cursor;
	}
	else
	{
		*start = cursor;
		*end = anchor;
	}
}

fn bool has_selection(usz anchor, usz cursor)
{
	return anchor != cursor;
}

fn bool word_char(char c)
{
	return input::word_class(c) == input::WordClass.WORD;
}

fn void word_range(PieceTable* table, usz offset, usz* start, usz* end)
{
	usz length = table.length();
	if (length == 0)
	{
		*start = 0;
		*end = 0;
		return;
	}
	if (offset > length) offset = length;

	usz s = offset;
	while (s > 0)
	{
		usz prev = table.prev_boundary(s - 1);
		if (!word_char(table.byte_at(prev))) break;
		s = prev;
	}
	usz e = offset;
	while (e < length)
	{
		if (!word_char(table.byte_at(e))) break;
		e = table.next_boundary(e);
	}
	if (s == e)
	{
		if (offset < length)
		{
			e = table.next_boundary(offset);
		}
		else if (offset > 0)
		{
			s = table.prev_boundary(offset);
		}
	}
	*start = s;
	*end = e;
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
	return (float)digits * metrics.char_width + metrics.padding_x * 2.0f;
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

fn String indent_unit(Allocator allocator, bool spaces, int width)
{
	if (!spaces) return "\t".copy(allocator);
	DString out;
	out.init(allocator, (usz)(width > 0 ? width : 1));
	for (int i = 0; i < width; i++) out.append_char(' ');
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn String newline_text(PieceTable* table, usz cursor, bool auto_indent, bool spaces, int width, Allocator allocator)
{
	DString out;
	out.init(allocator, 16);
	out.append_char('\n');
	if (auto_indent)
	{
		usz line       = table.line_of(cursor);
		usz start      = table.line_start(line);
		usz indent_end = start;
		while (indent_end < cursor)
		{
			char c = table.char_at(indent_end);
			if (c != ' ' && c != '\t') break;
			indent_end++;
		}
		for (usz i = start; i < indent_end; i++) out.append_char(table.char_at(i));

		bool brace = false;
		usz p      = cursor;
		while (p > 0)
		{
			char c = table.char_at(p - 1);
			if (c == ' ' || c == '\t')
			{
				p--;
				continue;
			}
			brace = c == '{';
			break;
		}
		if (brace)
		{
			if (spaces)
			{
				for (int i = 0; i < width; i++) out.append_char(' ');
			}
			else
			{
				out.append_char('\t');
			}
		}
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn usz outdent_count(PieceTable* table, usz cursor, bool spaces, int width)
{
	usz line  = table.line_of(cursor);
	usz start = table.line_start(line);
	char c    = table.char_at(start);
	if (c == '\t') return 1;
	if (c != ' ') return 0;
	int count = 0;
	while (count < width && table.char_at(start + (usz)count) == ' ') count++;
	return (usz)count;
}

fn int clamp_font_size(int size)
{
	if (size < FONT_SIZE_MIN) return FONT_SIZE_MIN;
	if (size > FONT_SIZE_MAX) return FONT_SIZE_MAX;
	return size;
}

float g_font_size = (float)FONT_SIZE_DEFAULT;

fn void set_font_size(float size)
{
	g_font_size = size;
}

fn void reset_settings()
{
	g_editor_settings = DEFAULT_SETTINGS;
	g_font_size = (float)FONT_SIZE_DEFAULT;
}

fn float text_scale()
{
	return g_font_size / (float)FONT_SIZE_DEFAULT;
}

fn Rect inner_rect(Rect card_rect, EditorMetrics metrics)
{
	return {
		.x = card_rect.x + metrics.padding_x,
		.y = card_rect.y + ui::pxf(card::CARD_TITLE_HEIGHT) + metrics.padding_y,
		.width = card_rect.width - metrics.padding_x * 2.0f,
		.height = card_rect.height - ui::pxf(card::CARD_TITLE_HEIGHT) - metrics.padding_y * 2.0f,
	};
}

fn CardRegion region_at(FileCard* card, RLVector2 world, EditorMetrics metrics, RLCamera2D camera)
{
	if (!card.contains(world)) return CardRegion.NONE;
	if (card.resize_handle_at(world, camera) >= 0) return CardRegion.HANDLE;
	if (card.preview_marker_hit(world)) return CardRegion.PREVIEW;
	if (card.maximize_marker_hit(world)) return CardRegion.MAXIMIZE;
	if (card.minimize_marker_hit(world)) return CardRegion.MINIMIZE;
	if (card.open && world[1] >= card.rect.y + ui::pxf(card::CARD_TITLE_HEIGHT)) return CardRegion.BODY;
	return CardRegion.TITLE;
}

fn void ensure_buffer(FileCard* card, Allocator allocator)
{
	bool created = false;
	if (!card.buffer)
	{
		PieceTable* buffer = alloc::new(allocator, PieceTable);
		(void)buffer.init_from_file(allocator, (String)card.path);
		card.buffer = buffer;
		created = true;
	}
	if (!card.history)
	{
		History* history = alloc::new(allocator, History);
		history.init(allocator);
		history.budget = g_editor_settings.history_budget;
		card.history = history;
	}
	if (!card.highlight && card.buffer)
	{
		card.highlight = highlight::create(allocator, card.buffer, (String)card.path);
	}
	if (!card.view && card.buffer && markdown::is_markdown_path((String)card.path))
	{
		card.view = markdown::view_create(allocator);
	}
	if (created && card.buffer) lsp::lsp_did_open((String)card.path, card.buffer);
	stamp_file(card);
}

fn void restore_buffer(FileCard* card, String text, Allocator allocator)
{
	destroy_buffer(card, allocator);
	PieceTable* buffer = alloc::new(allocator, PieceTable);
	buffer.init_from_buffer(allocator, text);
	card.buffer = buffer;

	History* history = alloc::new(allocator, History);
	history.init(allocator);
	history.budget = g_editor_settings.history_budget;
	card.history = history;

	card.highlight = highlight::create(allocator, card.buffer, (String)card.path);
	if (markdown::is_markdown_path((String)card.path)) card.view = markdown::view_create(allocator);
	lsp::lsp_did_open((String)card.path, card.buffer);
	stamp_file(card);
	card.dirty = true;
	card.cursor = 0;
	card.selection_anchor = 0;
	card.preferred_column = 0;
	card.scroll = 0.0f;
	card.scroll_x = 0.0f;
}

fn void stamp_file(FileCard* card)
{
	Time_t? mtime = os::native_get_modified_time((String)card.path);
	long? size    = os::native_file_size((String)card.path);
	if (catch err = mtime)
	{
		card.missing = true;
		return;
	}
	if (catch err = size)
	{
		card.missing = true;
		return;
	}
	card.mtime = (long)mtime;
	card.size = size;
	card.missing = false;
}

fn bool file_changed(FileCard* card)
{
	Time_t? mtime = os::native_get_modified_time((String)card.path);
	long? size    = os::native_file_size((String)card.path);
	if (catch err = mtime) return true;
	if (catch err = size) return true;
	return (long)mtime != card.mtime || size != card.size;
}

fn void destroy_buffer(FileCard* card, Allocator allocator)
{
	lsp::lsp_did_close((String)card.path);
	if (card.buffer)
	{
		card.buffer.destroy();
		alloc::free(allocator, card.buffer);
		card.buffer = null;
	}

	if (card.history)
	{
		card.history.free();
		alloc::free(allocator, card.history);
		card.history = null;
	}

	if (card.highlight)
	{
		highlight::destroy(card.highlight, allocator);
		card.highlight = null;
	}

	if (card.view)
	{
		markdown::view_destroy(card.view, allocator);
		card.view = null;
	}

	card.cursor = 0;
	card.selection_anchor = 0;
	card.preferred_column = 0;
	card.scroll = 0.0f;
	card.scroll_x = 0.0f;
	card.dirty = false;
}

fn bool unload_buffer(FileCard* card, Allocator allocator)
{
	if (!card.buffer) return false;
	if (card.dirty) return false;
	destroy_buffer(card, allocator);
	return true;
}

fn bool save_buffer(FileCard* card, Allocator allocator)
{
	if (!card.buffer) return false;
	if (!card.buffer.save_to_file((String)card.path, allocator)) return false;
	card.dirty = false;
	stamp_file(card);
	return true;
}

fn bool reload_buffer(FileCard* card, Allocator allocator)
{
	if (!card.buffer) return false;
	PieceTable loaded;
	if (!loaded.init_from_file(allocator, (String)card.path))
	{
		loaded.destroy();
		return false;
	}
	card.buffer.destroy();
	*card.buffer = loaded;
	if (card.history) card.history.reset();
	if (card.highlight) card.highlight.mark_dirty();
	if (card.view) markdown::view_mark_dirty(card.view);
	lsp::lsp_did_change((String)card.path, card.buffer);
	card.cursor = 0;
	card.selection_anchor = 0;
	card.preferred_column = 0;
	card.scroll = 0.0f;
	card.scroll_x = 0.0f;
	card.dirty = false;
	stamp_file(card);
	return true;
}

fn Rect world_rect_to_screen(Rect area, RLCamera2D camera)
{
	RLVector2 tl = rl::get_world_to_screen2d({ area.x, area.y }, camera);
	RLVector2 br = rl::get_world_to_screen2d({ area.x + area.width, area.y + area.height }, camera);
	return { .x = tl[0], .y = tl[1], .width = br[0] - tl[0], .height = br[1] - tl[1] };
}

fn void apply_scissor(Rect area, RLCamera2D camera)
{
	Rect screen = world_rect_to_screen(area, camera);
	rl::begin_scissor_mode((int)screen.x, (int)screen.y, (int)screen.width, (int)screen.height);
}

fn float max_scroll(usz line_count, EditorMetrics metrics, float area_height)
{
	float content = (float)line_count * metrics.line_height + metrics.padding_y * 2.0f;
	float max     = content - area_height;
	return max > 0.0f ? max : 0.0f;
}

fn void draw_text(
	PieceTable* table,
	Rect area,
	float scroll_y,
	float scroll_x,
	EditorMetrics metrics,
	RLCamera2D camera,
	RLFont font,
	float font_size,
	RLColor color
)
{
	if (table.length() == 0 || metrics.line_height <= 0.0f) return;
	apply_scissor(area, camera);
	@pool()
	{
		VisibleRange range = visible_lines(table.line_count(), scroll_y, area.height, metrics.line_height);
		for (usz line = range.first; line < range.last; line++)
		{
			String text = line_text(table, line, tmem);
			if (text.len == 0) continue;
			String vis = expand_tabs(text, tab_columns(), tmem);
			float y    = area.y + (float)line * metrics.line_height - scroll_y;
			rl::draw_text_ex(font, vis.zstr_tcopy(), { area.x - scroll_x, y }, font_size, 0.0f, color);
		}
	};
	rl::end_scissor_mode();
}

fn usz advance_columns(String text, usz from, usz to, int tabs, usz col)
{
	usz pos = from;
	while (pos < to)
	{
		char c = text[pos];
		if (c == '\t')
		{
			col += (usz)tabs;
		}
		else if (((int)c & 0xC0) != 0x80)
		{
			col++;
		}
		pos++;
	}
	return col;
}

fn void draw_span_text(
	RLFont font,
	char* raw,
	String text,
	usz start,
	usz end,
	float x,
	float y,
	float font_size,
	RLColor color,
	bool has_tab,
	int tabs,
	Allocator allocator
)
{
	if (end <= start) return;
	if (has_tab)
	{
		String span = text[start:end - start];
		String vis  = expand_tabs(span, tabs, allocator);
		rl::draw_text_ex(font, vis.zstr_tcopy(), { x, y }, font_size, 0.0f, color);
	}
	else
	{
		char saved = raw[end];
		raw[end] = 0;
		rl::draw_text_ex(font, (ZString)&raw[start], { x, y }, font_size, 0.0f, color);
		raw[end] = saved;
	}
}

fn void draw_text_highlighted(
	highlight::Highlighter* highlighter,
	PieceTable* table,
	Rect area,
	float scroll_y,
	float scroll_x,
	EditorMetrics metrics,
	RLCamera2D camera,
	RLFont font,
	float font_size,
	lsp::InlayHint[] hints,
	RLColor base
)
{
	if (!highlighter || table.length() == 0 || metrics.line_height <= 0.0f || !highlight_allowed(table))
	{
		draw_text(table, area, scroll_y, scroll_x, metrics, camera, font, font_size, base);
		return;
	}

	highlighter.ensure_parsed();
	apply_scissor(area, camera);
	@pool()
	{
		VisibleRange range = visible_lines(table.line_count(), scroll_y, area.height, metrics.line_height);
		List{highlight::Span} runs;
		runs.init(tmem);
		highlighter.begin_runs();
		for (usz line = range.first; line < range.last; line++)
		{
			usz line_start = table.line_start(line);
			usz len        = line_length_bytes(table, line);
			if (len == 0) continue;

			String text  = table.slice(line_start, len, tmem);
			char* raw    = text.ptr;
			bool has_tab = false;
			for (usz k = 0; k < len; k++)
			{
				if (raw[k] == '\t')
				{
					has_tab = true;
					break;
				}
			}
			highlighter.runs_for_line(line_start, line_start + len, &runs);

			float y  = area.y + (float)line * metrics.line_height - scroll_y;
			int tabs = tab_columns();
			usz pos  = 0;
			usz col  = 0;
			foreach (highlight::Span run : runs)
			{
				usz start = run.start - line_start;
				usz end   = run.end - line_start;
				col = advance_columns(text, pos, start, tabs, col);
				pos = start;
				usz visual_col = visual_column_for_offset(table, line, line_start + start, hints);
				float x        = area.x + (float)visual_col * metrics.char_width - scroll_x;
				RLColor color  = highlight::role_color(run.role);
				sz hidden      = hint_hidden_in_range(table, hints, line, line_start + start, line_start + end);
				if (hidden >= 0)
				{
					usz hs = (usz)hidden - line_start;
					draw_span_text(font, raw, text, start, hs, x, y, font_size, color, has_tab, tabs, tmem);
					usz second_col = visual_column_for_offset(table, line, (usz)hidden + 1, hints);
					draw_span_text(
						font,
						raw,
						text,
						hs + 1,
						end,
						area.x + (float)second_col * metrics.char_width - scroll_x,
						y,
						font_size,
						color,
						has_tab,
						tabs,
						tmem
					);
				}
				else
				{
					draw_span_text(font, raw, text, start, end, x, y, font_size, color, has_tab, tabs, tmem);
				}
				col = advance_columns(text, pos, end, tabs, col);
				pos = end;
			}
			for (usz h = 0; h < hints.len; h++)
			{
				lsp::InlayHint hint = hints[h];
				if ((usz)hint.line != line) continue;
				usz at = inlay_offset(table, hint);
				if (at < line_start || at > line_start + len) continue;
				usz hint_col = column_for_offset(table, line, at) + hint_columns_before(table, hints, line, at, false);
				RLVector2 hint_at = {
					area.x + (float)hint_col * metrics.char_width - scroll_x,
					y,
				};
				rl::draw_text_ex(font, hint.label.zstr_tcopy(), hint_at, font_size, 0.0f, theme::current().syn_comment);
			}
		}
		runs.free();
	};
	rl::end_scissor_mode();
}

fn float placeholder_bar_width(int line_index, float max_width, float char_width)
{
	if (char_width <= 0.0f) return max_width;
	int columns = (int)(max_width / char_width);
	if (columns <= 1) return max_width;
	int[5] pattern = { 32, 20, 28, 12, 24 };
	int target     = pattern[line_index % 5];
	if (target > columns) target = columns;
	return (float)target * char_width;
}

fn void draw_placeholder(Rect area, EditorMetrics metrics, RLCamera2D camera, RLColor color)
{
	if (metrics.line_height <= 0.0f) return;
	apply_scissor(area, camera);
	int lines = (int)(area.height / metrics.line_height);
	for (int i = 0; i < lines; i++)
	{
		float y     = area.y + (float)i * metrics.line_height + metrics.line_height * 0.25f;
		float width = placeholder_bar_width(i, area.width, metrics.char_width);
		rl::draw_rectangle((int)area.x, (int)y, (int)width, (int)(metrics.line_height * 0.5f), color);
	}
	rl::end_scissor_mode();
}
fn int utf8_encode(int codepoint, char* out)
{
	if (codepoint < 0x80)
	{
		out[0] = (char)codepoint;
		return 1;
	}
	if (codepoint < 0x800)
	{
		out[0] = (char)(0xC0 | (codepoint >> 6));
		out[1] = (char)(0x80 | (codepoint & 0x3F));
		return 2;
	}
	if (codepoint < 0x10000)
	{
		out[0] = (char)(0xE0 | (codepoint >> 12));
		out[1] = (char)(0x80 | ((codepoint >> 6) & 0x3F));
		out[2] = (char)(0x80 | (codepoint & 0x3F));
		return 3;
	}
	out[0] = (char)(0xF0 | (codepoint >> 18));
	out[1] = (char)(0x80 | ((codepoint >> 12) & 0x3F));
	out[2] = (char)(0x80 | ((codepoint >> 6) & 0x3F));
	out[3] = (char)(0x80 | (codepoint & 0x3F));
	return 4;
}

fn usz cursor_prev(PieceTable* table, usz cursor)
{
	if (cursor == 0) return 0;
	return table.prev_boundary(cursor - 1);
}

fn usz cursor_next(PieceTable* table, usz cursor)
{
	if (cursor >= table.length()) return table.length();
	return table.next_boundary(cursor);
}

fn usz cursor_word_left(PieceTable* table, usz cursor)
{
	usz length = table.length();
	if (cursor > length) cursor = length;
	usz pos = cursor;
	while (pos > 0)
	{
		usz prev = table.prev_boundary(pos - 1);
		if (input::word_class(table.byte_at(prev)) != input::WordClass.SPACE) break;
		pos = prev;
	}
	if (pos == 0) return 0;
	usz prev             = table.prev_boundary(pos - 1);
	input::WordClass cls = input::word_class(table.byte_at(prev));
	while (pos > 0)
	{
		prev = table.prev_boundary(pos - 1);
		if (input::word_class(table.byte_at(prev)) != cls) break;
		pos = prev;
	}
	return pos;
}

fn usz cursor_word_right(PieceTable* table, usz cursor)
{
	usz length = table.length();
	if (cursor >= length) return length;
	input::WordClass cls = input::word_class(table.byte_at(cursor));
	usz pos              = cursor;
	while (pos < length && input::word_class(table.byte_at(pos)) == cls)
	{
		pos = table.next_boundary(pos);
	}
	return pos;
}

fn void word_delete_range(PieceTable* table, usz cursor, bool back, usz* start, usz* length)
{
	if (back)
	{
		*start = cursor_word_left(table, cursor);
		*length = cursor - *start;
	}
	else
	{
		*start = cursor;
		*length = cursor_word_right(table, cursor) - cursor;
	}
}

fn usz cursor_home(PieceTable* table, usz cursor)
{
	return table.line_start(table.line_of(cursor));
}

fn usz cursor_end(PieceTable* table, usz cursor)
{
	usz line = table.line_of(cursor);
	return table.line_start(line) + line_length_bytes(table, line);
}

fn usz offset_for_column(PieceTable* table, usz line, usz column)
{
	usz start = table.line_start(line);
	usz end   = start + line_length_bytes(table, line);
	usz pos   = start;
	usz col   = 0;
	int tabs  = tab_columns();
	while (pos < end)
	{
		if (col >= column) break;
		if (table.byte_at(pos) == '\t')
		{
			if (col + (usz)tabs > column) break;
			col += (usz)tabs;
		}
		else
		{
			col++;
		}
		pos = table.next_boundary(pos);
	}
	return pos;
}

fn usz cursor_up(PieceTable* table, usz cursor, usz desired_column, usz* out_column)
{
	usz line = table.line_of(cursor);
	if (line == 0)
	{
		*out_column = column_for_offset(table, line, cursor);
		return cursor;
	}
	usz target = offset_for_column(table, line - 1, desired_column);
	*out_column = column_for_offset(table, line - 1, target);
	return target;
}

fn usz cursor_down(PieceTable* table, usz cursor, usz desired_column, usz* out_column)
{
	usz line       = table.line_of(cursor);
	usz line_count = table.line_count();
	if (line + 1 >= line_count)
	{
		*out_column = column_for_offset(table, line, cursor);
		return cursor;
	}
	usz target = offset_for_column(table, line + 1, desired_column);
	*out_column = column_for_offset(table, line + 1, target);
	return target;
}

fn usz cursor_page(PieceTable* table, usz cursor, sz delta_lines, usz desired_column, usz* out_column)
{
	usz line       = table.line_of(cursor);
	usz line_count = table.line_count();
	sz target      = (sz)line + delta_lines;
	if (target < 0) target = 0;
	if ((usz)target >= line_count) target = (sz)(line_count - 1);
	usz offset = offset_for_column(table, (usz)target, desired_column);
	*out_column = column_for_offset(table, (usz)target, offset);
	return offset;
}

fn usz insert_text(PieceTable* table, usz cursor, String text)
{
	(void)table.insert(cursor, text);
	return cursor + text.len;
}

fn usz backspace(PieceTable* table, usz cursor)
{
	if (cursor == 0) return 0;
	usz prev = cursor_prev(table, cursor);
	(void)table.delete(prev, cursor - prev);
	return prev;
}

fn usz delete_forward(PieceTable* table, usz cursor)
{
	if (cursor >= table.length()) return cursor;
	usz next = cursor_next(table, cursor);
	(void)table.delete(cursor, next - cursor);
	return cursor;
}

fn Rect caret_rect(
	PieceTable* table,
	Rect area,
	float scroll_y,
	float scroll_x,
	EditorMetrics metrics,
	usz cursor,
	lsp::InlayHint[] hints
)
{
	usz line    = table.line_of(cursor);
	usz column  = visual_column_for_offset(table, line, cursor, hints);
	float x     = area.x + (float)column * metrics.char_width - scroll_x;
	float y     = area.y + (float)line * metrics.line_height - scroll_y;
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
	lsp::InlayHint[] hints
)
{
	usz line        = table.line_of(start);
	usz col         = visual_column_for_offset(table, line, start, hints);
	usz line_end    = table.line_start(line) + line_length_bytes(table, line);
	usz end_clamped = end > line_end ? line_end : end;
	usz end_col     = end_clamped > start ? visual_column_for_offset(table, line, end_clamped, hints) : col;
	float x         = area.x + (float)col * metrics.char_width - scroll_x;
	float y         = area.y + (float)line * metrics.line_height - scroll_y;
	float width     = (float)(end_col - col) * metrics.char_width;
	if (width <= 0.0f) width = metrics.char_width;
	return { .x = x, .y = y, .width = width, .height = metrics.line_height };
}

fn void draw_matches(
	PieceTable* table,
	Rect area,
	float scroll_y,
	float scroll_x,
	EditorMetrics metrics,
	RLCamera2D camera,
	usz[] starts,
	usz count,
	usz query_len,
	usz current,
	lsp::InlayHint[] hints,
	RLColor normal,
	RLColor selected
)
{
	if (count == 0 || query_len == 0 || metrics.line_height <= 0.0f) return;
	apply_scissor(area, camera);
	VisibleRange range = visible_lines(table.line_count(), scroll_y, area.height, metrics.line_height);
	for (usz i = 0; i < count; i++)
	{
		usz start = starts[i];
		usz line  = table.line_of(start);
		if (line < range.first || line >= range.last) continue;
		Rect r = match_rect(table, area, scroll_y, scroll_x, metrics, start, start + query_len, hints);
		rl::draw_rectangle_rec(r, i == current ? selected : normal);
	}
	rl::end_scissor_mode();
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

fn void draw_selection(
	PieceTable* table,
	Rect area,
	float scroll_y,
	float scroll_x,
	EditorMetrics metrics,
	RLCamera2D camera,
	usz start,
	usz end,
	lsp::InlayHint[] hints,
	RLColor color
)
{
	if (start >= end || metrics.line_height <= 0.0f) return;
	apply_scissor(area, camera);
	usz first_line     = table.line_of(start);
	usz last_line      = table.line_of(end);
	VisibleRange range = visible_lines(table.line_count(), scroll_y, area.height, metrics.line_height);
	for (usz line = first_line; line <= last_line; line++)
	{
		if (line < range.first || line >= range.last) continue;
		usz line_start = table.line_start(line);
		usz line_end   = line_start + line_length_bytes(table, line);
		usz s          = start > line_start ? start : line_start;
		usz e          = end < line_end ? end : line_end;
		usz start_col  = visual_column_for_offset(table, line, s, hints);
		usz end_col    = visual_column_for_offset(table, line, e, hints);
		Rect r         = selection_rect_for_line(start_col, end_col, line, area, scroll_y, scroll_x, metrics);
		if (end > line_end) r.width = area.x + area.width - r.x;
		rl::draw_rectangle_rec(r, color);
	}
	rl::end_scissor_mode();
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

fn RLColor diagnostic_color(int severity)
{
	switch (severity)
	{
		case lsp::DIAGNOSTIC_ERROR:
			return theme::current().diag_error;
		case lsp::DIAGNOSTIC_WARNING:
			return theme::current().diag_warning;
		case lsp::DIAGNOSTIC_INFO:
			return theme::current().diag_info;
		default:
			return theme::current().diag_hint;
	}
}

fn void draw_squiggle(float x0, float x1, float y, float zoom, RLColor color)
{
	if (x1 <= x0) return;
	float amplitude = 2.0f / zoom;
	float step      = 4.0f / zoom;
	float thickness = 1.0f / zoom;
	float x         = x0;
	bool up         = true;
	while (x < x1)
	{
		float next = x + step;
		if (next > x1) next = x1;
		float ay = y + (up ? -amplitude : amplitude);
		float by = y + (up ? amplitude : -amplitude);
		rl::draw_line_ex({ x, ay }, { next, by }, thickness, color);
		x = next;
		up = !up;
	}
}

fn void draw_diagnostics(
	PieceTable* table,
	Rect area,
	float scroll_y,
	float scroll_x,
	EditorMetrics metrics,
	RLCamera2D camera,
	lsp::InlayHint[] hints,
	lsp::LspDiagnostic[] diags
)
{
	if (diags.len == 0 || metrics.line_height <= 0.0f || metrics.char_width <= 0.0f) return;
	apply_scissor(area, camera);
	VisibleRange range = visible_lines(table.line_count(), scroll_y, area.height, metrics.line_height);
	int segments       = 0;
	int segment_limit  = g_editor_settings.diagnostic_segments > 0 ? g_editor_settings.diagnostic_segments
		: MAX_DIAGNOSTIC_SEGMENTS;
	for (usz i = 0; i < diags.len && segments < segment_limit; i++)
	{
		usz start = 0;
		usz end   = 0;
		diagnostic_offsets(table, diags[i], &start, &end);
		usz first_line = table.line_of(start);
		usz last_line  = table.line_of(end);
		for (usz line = first_line; line <= last_line && segments < segment_limit; line++)
		{
			if (line < range.first || line >= range.last) continue;
			usz line_start = table.line_start(line);
			usz line_end   = line_start + line_length_bytes(table, line);
			usz s          = start > line_start ? start : line_start;
			usz e          = end < line_end ? end : line_end;
			usz start_col  = visual_column_for_offset(table, line, s, hints);
			usz end_col    = visual_column_for_offset(table, line, e, hints);
			float x0       = area.x + (float)start_col * metrics.char_width - scroll_x;
			float x1       = area.x + (float)end_col * metrics.char_width - scroll_x;
			if (e >= line_end || end_col <= start_col) x1 = x0 + metrics.char_width;
			if (x1 < area.x || x0 > area.x + area.width) continue;
			if (x0 < area.x) x0 = area.x;
			if (x1 > area.x + area.width) x1 = area.x + area.width;
			float y = area.y + (float)line * metrics.line_height - scroll_y + metrics.line_height - 2.0f;
			draw_squiggle(x0, x1, y, camera.zoom, diagnostic_color(diags[i].severity));
			segments++;
		}
	}
	rl::end_scissor_mode();
}

fn float scroll_to_reveal(PieceTable* table, EditorMetrics metrics, float area_height, usz cursor, float current_scroll)
{
	usz line     = table.line_of(cursor);
	float top    = (float)line * metrics.line_height;
	float bottom = top + metrics.line_height;
	float margin = (float)g_editor_settings.scroll_margin_lines * metrics.line_height;
	float scroll = current_scroll;
	if (top < scroll + margin) scroll = top - margin;
	if (bottom > scroll + area_height - margin) scroll = bottom - area_height + margin;
	if (scroll < 0.0f) scroll = 0.0f;
	float max = max_scroll(table.line_count(), metrics, area_height);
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

fn void draw_caret(
	PieceTable* table,
	Rect area,
	float scroll_y,
	float scroll_x,
	EditorMetrics metrics,
	RLCamera2D camera,
	usz cursor,
	lsp::InlayHint[] hints,
	RLColor color
)
{
	apply_scissor(area, camera);
	rl::draw_rectangle_rec(caret_rect(table, area, scroll_y, scroll_x, metrics, cursor, hints), color);
	rl::end_scissor_mode();
}
fn Rect gutter_rect(Rect card_rect, EditorMetrics metrics, usz line_count)
{
	Rect inner = inner_rect(card_rect, metrics);
	inner.width = gutter_width(line_count, metrics);
	return inner;
}

fn Rect text_rect(Rect card_rect, EditorMetrics metrics, usz line_count)
{
	Rect inner   = inner_rect(card_rect, metrics);
	float gutter = gutter_width(line_count, metrics);
	inner.x += gutter;
	inner.width -= gutter;
	return inner;
}

fn Rect current_line_rect(PieceTable* table, Rect area, float scroll_y, EditorMetrics metrics, usz cursor)
{
	usz line = table.line_of(cursor);
	float y  = area.y + (float)line * metrics.line_height - scroll_y;
	return { .x = area.x, .y = y, .width = area.width, .height = metrics.line_height };
}

fn Rect scrollbar_thumb(Rect area, float content_height, float scroll_y)
{
	Rect track = { .x = area.x + area.width - 4.0f, .y = area.y, .width = 4.0f, .height = area.height };
	return ui::scrollbar_thumb(track, content_height, area.height, scroll_y, false);
}

fn void draw_current_line(
	PieceTable* table,
	Rect area,
	float scroll_y,
	EditorMetrics metrics,
	RLCamera2D camera,
	usz cursor,
	RLColor color
)
{
	apply_scissor(area, camera);
	rl::draw_rectangle_rec(current_line_rect(table, area, scroll_y, metrics, cursor), color);
	rl::end_scissor_mode();
}

fn void draw_gutter(
	PieceTable* table,
	Rect area,
	float scroll_y,
	EditorMetrics metrics,
	RLCamera2D camera,
	RLFont font,
	float font_size,
	RLColor text_color,
	RLColor bg_color
)
{
	if (!g_editor_settings.show_line_numbers) return;
	apply_scissor(area, camera);
	rl::draw_rectangle_rec(area, bg_color);
	char[24] buffer;
	VisibleRange range = visible_lines(table.line_count(), scroll_y, area.height, metrics.line_height);
	for (usz line = range.first; line < range.last; line++)
	{
		usz value  = line + 1;
		usz digits = 1;
		for (usz probe = value; probe >= 10; probe /= 10) digits++;
		usz end = digits;
		buffer[end] = 0;
		usz rest = value;
		for (usz k = end; k > 0; k--)
		{
			buffer[k - 1] = (char)('0' + (char)(rest % 10));
			rest /= 10;
		}
		float x = area.x + area.width - metrics.padding_x - (float)digits * metrics.char_width;
		float y = area.y + (float)line * metrics.line_height - scroll_y;
		rl::draw_text_ex(font, (ZString)&buffer[0], { x, y }, font_size, 0.0f, text_color);
	}
	rl::end_scissor_mode();
}

fn void draw_scrollbar(Rect area, float content_height, float scroll_y, RLCamera2D camera, RLColor color)
{
	if (content_height <= area.height) return;
	apply_scissor(area, camera);
	ui::rounded_rect(scrollbar_thumb(area, content_height, scroll_y), ui::row_radius(), color);
	rl::end_scissor_mode();
}