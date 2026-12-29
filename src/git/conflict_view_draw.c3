module yun::git;

import raylib6::rl;
import std::math;
import yun::canvas;
import yun::highlight;
import yun::text;
import yun::theme;
import yun::ui;

fn void draw_conflict_pane(
	Rect rect,
	String label,
	String text,
	bool chosen,
	RLColor accent,
	float text_size,
	String path,
	int start_line
)
{
	Theme* t = theme::current();
	ui::row(rect, t.panel_bg_alt);
	if (chosen)
	{
		rl::draw_rectangle_rec({ .x = rect.x, .y = rect.y, .width = rect.width, .height = 2.0f }, accent);
	}
	ui::text_draw_ex(
		ui::font(),
		label.zstr_tcopy(),
		{ rect.x + ui::pxf(10.0f), rect.y + ui::pxf(8.0f) },
		(float)ui::tpx(12),
		0.0f,
		t.panel_header
	);
	text::PieceTable table;
	table.init_from_buffer(tmem, text);
	highlight::Highlighter* highlighter = highlight::create(tmem, &table, path);
	defer highlight::destroy(highlighter, tmem);
	defer table.destroy();
	if (highlighter)
	{
		highlighter.ensure_parsed();
		highlighter.begin_runs();
	}
	float char_w = ui::measure_text_ex(ui::font(), "M", text_size, 0.0f)[0];
	int digits   = 1;
	int max_line = start_line + (int)table.line_count();
	while (max_line >= 10)
	{
		digits++;
		max_line /= 10;
	}
	float gutter = (float)digits * char_w + ui::pxf(10.0f);
	float line_h = ui::tpxf(16.0f);
	float y      = rect.y + ui::pxf(28.0f);
	rl::begin_scissor_mode(
		(int)rect.x + 2,
		(int)(rect.y + ui::pxf(26.0f)),
		(int)rect.width - 4,
		(int)(rect.height - ui::pxf(30.0f))
	);
	usz pos   = 0;
	int lines = 0;
	while (pos < text.len && lines < 40)
	{
		usz end = pos;
		while (end < text.len && text[end] != '\n') end++;
		String line = text[pos:end - pos];
		@pool()
		{
			String number = string::format(tmem, "%d", (long)(start_line + lines));
			float width   = ui::measure_text_ex(ui::font(), number.zstr_tcopy(), text_size, 0.0f)[0];
			ui::text_draw_ex(
				ui::font(),
				number.zstr_tcopy(),
				{ rect.x + ui::pxf(10.0f) + gutter - ui::pxf(12.0f) - width, y },
				text_size,
				0.0f,
				theme::current().panel_dim
			);
		};
		if (highlighter)
		{
			draw_highlighted_line(
				highlighter,
				&table,
				lines,
				line,
				rect.x + gutter + ui::pxf(4.0f),
				y,
				char_w,
				text_size,
				0.0f
			);
		}
		else
		{
			@pool()
			{
				ui::text_draw_ex(
					ui::font(),
					line.zstr_tcopy(),
					{ rect.x + gutter + ui::pxf(4.0f), y },
					text_size,
					0.0f,
					theme::current().panel_text
				);
			};
		}
		y += line_h;
		lines++;
		if (end >= text.len) break;
		pos = end + 1;
	}
	rl::end_scissor_mode();
}

fn void ConflictView.draw(&self, Canvas* canvas)
{
	if (!self.open) return;
	Theme* t = theme::current();
	ui::modal_scrim(ui::screen_rect());
	Rect panel           = self.panel_rect(canvas);
	ui::PanelStyle style = ui::modal_style();
	ui::panel_draw(panel, style);
	Rect header = ui::panel_header_rect(panel, ui::pxf(42.0f));
	ui::panel_header_surface(header, style);
	@pool()
	{
		String title = string::format(
			tmem,
			"Resolve conflicts  %s  (%d/%d)",
			diff_basename(self.path_rel),
			(long)self.resolved_count(),
			(long)self.blocks.len()
		);
		ui::text_draw_ex(
			ui::font(),
			title.zstr_tcopy(),
			{ header.x + ui::pxf(14.0f), header.y + ui::pxf(11.0f) },
			(float)ui::tpx(15),
			0.0f,
			style.header_text
		);
	};
	rl::draw_rectangle_rec(
		{ .x = header.x, .y = header.y + header.height - 1.0f, .width = header.width, .height = 1.0f },
		style.separator
	);

	if (self.error.len > 0)
	{
		ui::text_draw_ex(
			ui::font(),
			self.error.zstr_tcopy(),
			{ panel.x + ui::pxf(16.0f), header.y + header.height + ui::pxf(12.0f) },
			(float)ui::tpx(13),
			0.0f,
			t.git_conflict
		);
	}
	if (self.blocks.len() == 0)
	{
		ui::text_draw_ex(
			ui::font(),
			"Esc: close",
			{ panel.x + ui::pxf(16.0f), panel.y + panel.height - ui::pxf(28.0f) },
			(float)ui::tpx(12),
			0.0f,
			t.panel_dim
		);
		return;
	}

	ConflictBlock* block  = &self.blocks[self.selected];
	ConflictChoice choice = self.choices.get(self.selected);
	float body_y          = header.y + header.height + ui::pxf(42.0f);
	float body_h          = panel.height - ui::pxf(42.0f) - ui::pxf(42.0f) - ui::pxf(104.0f);
	if (body_h < ui::pxf(80.0f)) body_h = ui::pxf(80.0f);
	float gap     = ui::pxf(10.0f);
	float pane_w  = (panel.width - ui::pxf(32.0f) - gap * 2.0f) / 3.0f;
	Rect current  = { .x = panel.x + ui::pxf(16.0f), .y = body_y, .width = pane_w, .height = body_h };
	Rect base     = { .x = current.x + pane_w + gap, .y = body_y, .width = pane_w, .height = body_h };
	Rect incoming = { .x = base.x + pane_w + gap, .y = body_y, .width = pane_w, .height = body_h };
	draw_conflict_pane(
		current,
		block.ours_label,
		block.ours,
		choice == ConflictChoice.CURRENT || choice == ConflictChoice.BOTH,
		t.git_added,
		(float)ui::tpx(12),
		self.path_rel,
		block.ours_line
	);
	draw_conflict_pane(
		base,
		"Base",
		block.base,
		false,
		t.separator,
		(float)ui::tpx(12),
		self.path_rel,
		block.ours_line
	);
	draw_conflict_pane(
		incoming,
		block.theirs_label,
		block.theirs,
		choice == ConflictChoice.INCOMING || choice == ConflictChoice.BOTH,
		t.git_deleted,
		(float)ui::tpx(12),
		self.path_rel,
		block.theirs_line
	);

	float button_y = panel.y + panel.height - ui::pxf(64.0f);
	float button_w = (panel.width - ui::pxf(48.0f)) / 3.0f;
	Rect current_button = {
		.x = panel.x + ui::pxf(16.0f),
		.y = button_y,
		.width = button_w,
		.height = ui::pxf(26.0f),
	};
	Rect incoming_button = {
		.x = current_button.x + button_w + ui::pxf(8.0f),
		.y = button_y,
		.width = button_w,
		.height = current_button.height,
	};
	Rect both_button = {
		.x = incoming_button.x + button_w + ui::pxf(8.0f),
		.y = button_y,
		.width = button_w,
		.height = current_button.height,
	};
	draw_button(current_button, "Use Current (1)", true, (float)ui::tpx(12));
	draw_button(incoming_button, "Use Incoming (2)", true, (float)ui::tpx(12));
	draw_button(both_button, "Use Both (3)", true, (float)ui::tpx(12));

	@pool()
	{
		String hint = string::format(tmem, "Up/Down: conflict    S: save + stage all    A: abort merge    Esc: close");
		ui::text_draw_ex(
			ui::font(),
			hint.zstr_tcopy(),
			{ panel.x + ui::pxf(16.0f), panel.y + panel.height - ui::pxf(28.0f) },
			(float)ui::tpx(12),
			0.0f,
			t.panel_dim
		);
	};

	if (self.confirm_abort)
	{
		ui::modal_scrim(ui::screen_rect());
		Rect modal = {
			.x = panel.x + panel.width / 2.0f - ui::pxf(170.0f),
			.y = panel.y + panel.height / 2.0f - ui::pxf(55.0f),
			.width = ui::pxf(340.0f),
			.height = ui::pxf(110.0f),
		};
		ui::modal_panel(modal);
		ui::text_draw_ex(
			ui::font(),
			"Abort the merge?",
			{ modal.x + ui::pxf(16.0f), modal.y + ui::pxf(18.0f) },
			(float)ui::tpx(15),
			0.0f,
			t.panel_text
		);
		ui::text_draw_ex(
			ui::font(),
			"Y: abort merge    Esc: cancel",
			{ modal.x + ui::pxf(16.0f), modal.y + ui::pxf(48.0f) },
			(float)ui::tpx(12),
			0.0f,
			t.panel_dim
		);
	}
}