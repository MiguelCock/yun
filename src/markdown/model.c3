module yun::markdown;

import raylib6::rl;
import std::collections::list;
import std::core::mem::alloc;
import std::math::geometry;
import yun::highlight;
import yun::language;

const float[] HEADING_SCALE = { 1.7f, 1.45f, 1.25f, 1.12f, 1.05f, 1.0f };
const float BLOCK_GAP       = 0.5f;
const float CODE_PAD        = 8.0f;
const float QUOTE_INDENT    = 14.0f;
const float LIST_INDENT     = 16.0f;
const float TABLE_GAP_COLS  = 2.0f;
const float TABLE_PAD_COLS  = 0.5f;

enum MdBlockKind : int
{
	HEADING,
	PARAGRAPH,
	LIST_ITEM,
	CODE,
	QUOTE,
	RULE,
	TABLE,
}

enum MdAlign : int
{
	LEFT,
	CENTER,
	RIGHT,
}

enum MdStyle : int
{
	TEXT,
	HEADING,
	STRONG,
	EM,
	CODE,
	LINK,
	QUOTE,
}

enum MdRectKind : int
{
	CODE_BG,
	QUOTE_BAR,
	BULLET,
	RULE,
	TABLE_HEADER,
	TABLE_BORDER,
}

struct MdBlock
{
	MdBlockKind kind;
	int level;
	bool ordered;
	int index;
	String text;
	String language;
	uint start;
	uint end;
}

struct MdDocument
{
	Allocator allocator;
	List{MdBlock} blocks;
}

struct MdTableRow
{
	List{String} cells;
}

struct MdInline
{
	String text;
	MdStyle style;
}

struct MdRun
{
	String text;
	float x;
	float y;
	float size;
	MdStyle style;
	bool bold;
	uint src_start;
	uint src_end;
	bool list_marker;
}

struct MdRect
{
	Rect rect;
	MdRectKind kind;
}

struct MdAnchor
{
	float y;
	uint offset;
}

struct MdLayout
{
	Allocator allocator;
	List{MdRun} runs;
	List{MdRect} rects;
	List{MdAnchor} anchors;
	List{String} owned_text;
	float height;
	float max_rect_height;
	float max_run_size;
	bool runs_sorted;
	bool rects_sorted;
}

struct View
{
	Allocator allocator;
	MdDocument* doc;
	MdLayout* layout;
	List{highlight::Span} code_spans;
	usz doc_table_id;
	usz doc_edit_count;
	float layout_width;
	float layout_char_width;
	float layout_font_size;
	float layout_line_height;
	bool dirty;
	MdViewSelection selection;
}

fn bool is_markdown_path(String path)
{
	return language::language_for_path(path) == language::Language.MARKDOWN;
}

fn usz line_end_at(String text, usz start)
{
	usz i = start;
	while (i < text.len && text[i] != '\n') i++;
	return i;
}

fn usz utf8_next(String text, usz i)
{
	i++;
	while (i < text.len && ((int)text[i] & 0xC0) == 0x80) i++;
	return i;
}

fn usz utf8_columns(String text)
{
	usz columns = 0;
	for (usz i = 0; i < text.len; i++)
	{
		if (((int)text[i] & 0xC0) != 0x80) columns++;
	}
	return columns;
}

fn String trim_view(String s)
{
	usz start = 0;
	usz end   = s.len;
	while (start < end && (s[start] == ' ' || s[start] == '\t' || s[start] == '\r')) start++;
	while (end > start && (s[end - 1] == ' ' || s[end - 1] == '\t' || s[end - 1] == '\r')) end--;
	return s[start:end - start];
}

fn bool is_blank(String s)
{
	for (usz i = 0; i < s.len; i++)
	{
		char c = s[i];
		if (c != ' ' && c != '\t' && c != '\r') return false;
	}
	return true;
}

fn int heading_level(String line, usz* content_start)
{
	usz i = 0;
	while (i < line.len && line[i] == '#') i++;
	if (i == 0 || i > 6) return 0;
	if (i < line.len && line[i] != ' ' && line[i] != '\t') return 0;
	usz c = i;
	while (c < line.len && (line[c] == ' ' || line[c] == '\t')) c++;
	*content_start = c;
	return (int)i;
}