module yun::editor;

import raylib6::rl;
import std::math;
import yun::card;
import yun::text;
import yun::theme;
import yun::ui;

fn void draw_gutter(
	PieceTable* table,
	Rect area,
	float scroll_y,
	EditorMetrics metrics,
	RLCamera2D camera,
	RLFont font,
	float font_size,
	RLColor text_color,
	FoldSet* folds = null
)
{
	if (!g_editor_settings.show_line_numbers) return;
	apply_scissor(area, camera);
	char[24] buffer;
	usz line_count     = table.line_count();
	usz visible        = folds ? folds.visible_count(line_count) : line_count;
	VisibleRange range = visible_lines(visible, scroll_y, area.height, metrics.line_height);
	for (usz row = range.first; row < range.last; row++)
	{
		usz line   = folds ? folds.doc_line_for_row(line_count, row) : row;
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
		float x = area.x + area.width - metrics.padding_x * 0.5f - (float)digits * metrics.char_width;
		float y = area.y + (float)row * metrics.line_height - scroll_y;
		if (folds)
		{
			FoldRange candidate;
			if (folds.candidate_for_line(line, &candidate))
			{
				bool folded          = folds.is_folded_range(candidate.start_line, candidate.end_line);
				float cx             = area.x + metrics.char_width * 0.55f;
				float cy             = y + metrics.line_height * 0.5f;
				float s              = metrics.char_width * 0.36f;
				RLColor marker_color = folded ? theme::current().card_focus : theme::current().editor_text;
				float thick          = math::max(metrics.char_width * 0.14f, 1.0f);
				if (folded)
				{
					// right-pointing chevron for a collapsed fold
					rl::draw_line_ex({ cx - s * 0.75f, cy - s }, { cx + s * 0.75f, cy }, thick, marker_color);
					rl::draw_line_ex({ cx + s * 0.75f, cy }, { cx - s * 0.75f, cy + s }, thick, marker_color);
				}
				else
				{
					rl::draw_line_ex({ cx - s, cy - s * 0.6f }, { cx, cy + s * 0.6f }, thick, marker_color);
					rl::draw_line_ex({ cx, cy + s * 0.6f }, { cx + s, cy - s * 0.6f }, thick, marker_color);
				}
			}
		}
		rl::draw_text_ex(font, (ZString)&buffer[0], { x, y }, font_size, 0.0f, text_color);
	}
	rl::end_scissor_mode();
}

fn void draw_gutter_separator(Rect area, RLCamera2D camera, RLColor color)
{
	if (!g_editor_settings.show_line_numbers) return;
	float zoom  = camera.zoom > 0.0f ? camera.zoom : 1.0f;
	float width = 1.0f / zoom;
	Rect line = {
		.x = area.x + area.width - width,
		.y = area.y,
		.width = width,
		.height = area.height,
	};
	apply_scissor(area, camera);
	rl::draw_rectangle_rec(line, color);
	rl::end_scissor_mode();
}

fn void draw_scrollbar(Rect area, float content_height, float scroll_y, RLCamera2D camera, RLColor color)
{
	if (content_height <= area.height) return;
	apply_scissor(area, camera);
	ui::rounded_rect(scrollbar_thumb(area, content_height, scroll_y), ui::row_radius(), color);
	rl::end_scissor_mode();
}