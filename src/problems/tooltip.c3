module yun::problems;

import raylib6::rl;
import std::collections::list;
import std::core::dstring;
import std::math;
import yun::theme;
import yun::ui;

fn float text_width(RLFont font, String text)
{
	return ui::measure_text(font, text, 14.0f * ui::text_scale());
}

fn void wrap_text(Allocator allocator, RLFont font, float max_width, String text, List{String}* out)
{
	DString line;
	line.init(allocator, 64);
	usz i = 0;
	while (i < text.len)
	{
		if (text[i] == '\n')
		{
			out.push(line.str_view().copy(allocator));
			line.clear();
			i++;
			continue;
		}
		usz start = i;
		while (i < text.len && text[i] != ' ' && text[i] != '\n') i++;
		String word = text[start:i - start];
		if (i < text.len && text[i] == ' ') i++;

		bool fits = false;
		@pool()
		{
			if (line.len() == 0)
			{
				fits = text_width(font, word) <= max_width;
			}
			else
			{
				String candidate = string::format(tmem, "%s %s", line.str_view(), word);
				fits = text_width(font, candidate) <= max_width;
			}
		};
		if (fits)
		{
			if (line.len() > 0) line.append_char(' ');
			line.append_string(word);
		}
		else
		{
			if (line.len() > 0)
			{
				out.push(line.str_view().copy(allocator));
				line.clear();
			}
			line.append_string(word);
		}
	}
	out.push(line.str_view().copy(allocator));
	line.free();
}

fn void draw_tooltip(String message, RLVector2 screen_pos, RLFont font)
{
	if (message.len == 0) return;
	@pool()
	{
		float s      = ui::scale();
		float ts     = ui::text_scale();
		float line_h = 18.0f * ts;
		List{String} lines;
		lines.init(tmem);
		wrap_text(tmem, font, 420.0f * s, message, &lines);

		int count = (int)lines.len();
		if (count > 12) count = 12;
		float width = 0.0f;
		for (int i = 0; i < count; i++)
		{
			float w = text_width(font, lines[(sz)i]);
			if (w > width) width = w;
		}
		float height = (float)count * line_h + 12.0f * s;
		Rect panel = {
			.x = screen_pos[0] + 14.0f * s,
			.y = screen_pos[1] + 14.0f * s,
			.width = width + 16.0f * s,
			.height = height,
		};
		if (panel.x + panel.width > (float)rl::get_screen_width()) panel.x = screen_pos[0] - panel.width - 8.0f * s;
		if (panel.y + panel.height > (float)rl::get_screen_height()) panel.y = screen_pos[1] - panel.height - 8.0f * s;
		if (panel.x < 4.0f) panel.x = 4.0f;
		if (panel.y < 4.0f) panel.y = 4.0f;

		ui::PanelStyle style = ui::panel_style();
		style.fill = theme::current().tooltip_bg;
		style.border = theme::current().tooltip_border;
		ui::panel_draw(panel, style);
		for (int i = 0; i < count; i++)
		{
			ui::text_draw(
				font,
				lines[(sz)i],
				panel.x + 8.0f * s,
				panel.y + 6.0f * s + (float)i * line_h,
				14.0f * ts,
				theme::current().tooltip_text
			);
		}
	};
}