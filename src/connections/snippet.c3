module yun::connections;
import raylib6::rl;
import std::collections::list;
import yun::highlight;
import yun::language;
import yun::theme;
import yun::ui;
fn List{highlight::Span}* Connections.snippet_spans(&self, language::Language language, String text)
{
	for (sz i = 0; i < self.snippet_cache.len(); i++)
	{
		SnippetCacheEntry* entry = self.snippet_cache.get_ref(i);
		if (entry.language == language && entry.text.compare_to(text) == 0) return &entry.spans;
	}
	if (self.snippet_cache.len() >= 128) self.clear_snippet_cache();
	SnippetCacheEntry entry;
	entry.language = language;
	entry.text = text.copy(self.allocator);
	entry.spans.init(self.allocator);
	highlight::highlight_text(self.allocator, language, text, &entry.spans);
	self.snippet_cache.push(entry);
	SnippetCacheEntry* added = self.snippet_cache.get_ref(self.snippet_cache.len() - 1);
	return &added.spans;
}

fn void draw_code_snippet(
	RLFont font,
	float x,
	float y,
	float base_size,
	float max_width,
	String text,
	List{highlight::Span}* spans,
	String emphasis,
	usz emphasis_offset,
	usz emphasis_len,
	RLColor emphasis_color,
	RLColor base_color
)
{
	if (text.len == 0 || max_width <= 0.0f) return;
	if (!spans || spans.len() == 0)
	{
		String shown = ui::elide_text(font, text, base_size, max_width);
		if (shown.len > 0) ui::text_draw(font, shown, x, y, base_size, base_color);
		return;
	}
	{
		usz em_start = emphasis.len > 0 && emphasis_len > 0 ? emphasis_offset : text.len;
		usz em_end   = em_start + emphasis_len;
		if (em_end > text.len) em_end = text.len;
		if (em_start > em_end) em_start = text.len;
		float right    = x + max_width;
		float cursor_x = x;
		float em_size  = base_size * 1.17f;
		float em_dy    = (em_size - base_size) * 0.45f;
		usz pos        = 0;
		sz span_index  = 0;
		bool clipped   = false;
		while (pos < text.len && !clipped && cursor_x < right)
		{
			while (span_index < spans.len() && (usz)spans.get(span_index).end <= pos) span_index++;
			highlight::SyntaxRole role = highlight::SyntaxRole.TEXT;
			usz next                   = text.len;
			if (span_index < spans.len())
			{
				highlight::Span span = spans.get(span_index);
				if ((usz)span.start <= pos && (usz)span.end > pos)
				{
					role = span.role;
					next = span.end;
				}
				else if ((usz)span.start > pos)
				{
					next = span.start;
				}
			}
			if (next > text.len) next = text.len;
			if (next <= pos) next = pos + 1;
			if (pos < em_start && next > em_start) next = em_start;
			if (pos < em_end && next > em_end) next = em_end;
			bool emph     = pos >= em_start && pos < em_end;
			float size    = emph ? em_size : base_size;
			RLColor color = emph
				? emphasis_color
				: (role == highlight::SyntaxRole.TEXT || role == highlight::SyntaxRole.NONE
					? base_color
					: highlight::role_color(role));
			String piece  = text[pos:next - pos];
			float width   = ui::measure_text_ex(font, piece.zstr_tcopy(), size, 0.0f)[0];
			float avail   = right - cursor_x;
			String shown  = piece;
			if (width > avail)
			{
				shown = ui::elide_text(font, piece, size, avail);
				clipped = true;
			}
			if (shown.len > 0)
			{
				float shown_w = width > avail ? ui::measure_text_ex(font, shown.zstr_tcopy(), size, 0.0f)[0] : width;
				float draw_y  = emph ? y - em_dy : y;
				if (emph)
				{
					ui::rounded_rect(
						{
							.x = cursor_x - 2.0f,
							.y = draw_y - 1.0f,
							.width = shown_w + 4.0f,
							.height = em_size + 3.0f,
						},
						3.0f,
						theme::with_alpha(emphasis_color, 38)
					);
				}
				ui::text_draw(font, shown, cursor_x, draw_y, size, color);
				if (emph)
				{
					rl::draw_rectangle_rec(
						{
							.x = cursor_x,
							.y = draw_y + em_size + 1.0f,
							.width = shown_w,
							.height = 1.5f,
						},
						theme::with_alpha(emphasis_color, 210)
					);
				}
				cursor_x += shown_w;
			}
			if (!clipped) pos = next;
		}
	}
}