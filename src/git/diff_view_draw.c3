module yun::git;

import raylib6::rl;
import std::collections::list;
import std::math;
import yun::canvas;
import yun::highlight;
import yun::text;
import yun::theme;
import yun::ui;
fn void draw_highlighted_line(
	highlight::Highlighter* highlighter,
	text::PieceTable* table,
	int line,
	String text,
	float x,
	float y,
	float char_w,
	float text_size,
	float h_scroll
)
{
	if (!highlighter || line < 0 || text.len == 0) return;
	usz line_start = table.line_start((usz)line);
	usz line_end   = line + 1 < (int)table.line_count() ? table.line_start((usz)(line + 1)) : table.length();
	while (line_end > line_start && (table.byte_at(
		line_end - 1
	) == '\n' || table.byte_at(line_end - 1) == '\r')) line_end--;
	@pool()
	{
		List{highlight::Span} runs;
		runs.init(tmem);
		highlighter.runs_for_line(line_start, line_end, &runs);
		if (runs.len() == 0)
		{
			ui::text_draw_ex(ui::font(), text.zstr_tcopy(), { x, y }, text_size, 0.0f, theme::current().panel_text);
			return;
		}
		foreach (highlight::Span run : runs)
		{
			usz start = run.start > line_start ? (usz)(run.start - line_start) : 0;
			usz end   = run.end > line_start ? (usz)(run.end - line_start) : 0;
			if (start >= text.len) continue;
			if (end > text.len) end = text.len;
			if (end <= start) continue;
			String part = text[start:end - start];
			ui::text_draw_ex(
				ui::font(),
				part.zstr_tcopy(),
				{ x + (float)start * char_w - h_scroll, y },
				text_size,
				0.0f,
				highlight::role_color(run.role)
			);
		}
	};
}

fn void draw_line_number(float x, float width, float y, int line, float text_size, RLColor color)
{
	if (line <= 0) return;
	@pool()
	{
		String text    = string::format(tmem, "%d", (long)line);
		float measured = ui::measure_text_ex(ui::font(), text.zstr_tcopy(), text_size, 0.0f)[0];
		ui::text_draw_ex(
			ui::font(),
			text.zstr_tcopy(),
			{ x + width - measured - ui::pxf(4.0f), y },
			text_size,
			0.0f,
			color
		);
	};
}

fn void draw_row_text(float x, float y, String text, float text_size, RLColor color)
{
	if (text.len == 0) return;
	@pool()
	{
		ui::text_draw_ex(ui::font(), text.zstr_tcopy(), { x, y }, text_size, 0.0f, color);
	};
}

fn RLColor diff_text_color(DiffLineKind kind)
{
	switch (kind)
	{
		case DiffLineKind.ADD:
			return theme::current().git_added;
		case DiffLineKind.DELETE:
			return theme::current().git_deleted;
		case DiffLineKind.META:
			return theme::current().panel_disabled;
		case DiffLineKind.CONTEXT:
			break;
	}
	return theme::current().panel_text;
}

fn void DiffView.draw(&self, Canvas* canvas)
{
	if (!self.open) return;
	Theme* t = theme::current();
	ui::modal_scrim(ui::screen_rect());
	Rect panel           = self.rect(canvas);
	ui::PanelStyle style = ui::modal_style();
	ui::panel_draw(panel, style);

	float text_size = (float)ui::tpx(ui::TYPE_LABEL);
	float char_w    = ui::measure_text_ex(ui::font(), "M", text_size, 0.0f)[0];
	float line_h    = self.line_height();
	float header_h  = ui::pxf(38.0f);
	float footer_h  = ui::pxf(38.0f);
	Rect header     = ui::panel_header_rect(panel, header_h);
	ui::panel_header_surface(header, style);
	@pool()
	{
		String title;
		if (self.rev.len > 0)
		{
			String short_rev = self.rev.len > 7 ? self.rev[0:7] : self.rev;
			title = string::format(tmem, "Commit %s  %s", short_rev, diff_basename(self.path));
		}
		else
		{
			title = string::format(tmem, "%s  %s", self.staged ? "Staged" : "Working tree", diff_basename(self.path));
		}
		ui::text_draw_ex(
			ui::font(),
			title.zstr_tcopy(),
			{ header.x + ui::pxf(12.0f), header.y + ui::pxf(9.0f) },
			(float)ui::tpx(ui::TYPE_TITLE),
			0.0f,
			style.header_text
		);
		String stats  = string::format(tmem, "+%d  -%d", (long)self.diff.additions, (long)self.diff.deletions);
		float stats_w = ui::measure_text_ex(ui::font(), stats.zstr_tcopy(), (float)ui::tpx(ui::TYPE_BODY), 0.0f)[0];
		ui::text_draw_ex(
			ui::font(),
			stats.zstr_tcopy(),
			{ header.x + header.width - stats_w - ui::pxf(14.0f), header.y + ui::pxf(12.0f) },
			(float)ui::tpx(ui::TYPE_BODY),
			0.0f,
			t.panel_dim
		);
	};
	rl::draw_rectangle_rec(
		{ .x = header.x, .y = header.y + header.height - 1.0f, .width = header.width, .height = 1.0f },
		style.separator
	);

	Rect body = {
		.x = panel.x,
		.y = header.y + header.height,
		.width = panel.width,
		.height = panel.height - header_h - footer_h,
	};
	if (body.height < line_h) body.height = line_h;

	if (self.error.len > 0)
	{
		draw_row_text(
			body.x + ui::pxf(16.0f),
			body.y + ui::pxf(16.0f),
			self.error,
			(float)ui::tpx(ui::TYPE_BODY),
			theme::current().git_conflict
		);
	}
	else if (self.diff.binary)
	{
		draw_row_text(
			body.x + ui::pxf(16.0f),
			body.y + ui::pxf(16.0f),
			"Binary file",
			(float)ui::tpx(ui::TYPE_BODY),
			theme::current().panel_dim
		);
	}
	else if (self.rows.len() == 0)
	{
		draw_row_text(
			body.x + ui::pxf(16.0f),
			body.y + ui::pxf(16.0f),
			"No changes",
			(float)ui::tpx(ui::TYPE_BODY),
			theme::current().panel_dim
		);
	}
	else
	{
		int visible = self.visible_rows(canvas);
		int last    = math::min(self.scroll + visible, (int)self.rows.len());
		int digits  = 1;
		int max_no  = self.max_line_no;
		while (max_no >= 10)
		{
			digits++;
			max_no /= 10;
		}
		float gutter    = (float)digits * char_w + ui::pxf(14.0f);
		bool side       = self.mode == DiffMode.SIDE_BY_SIDE;
		float half      = (body.width - 1.0f) / 2.0f;
		Rect left_rect  = { .x = body.x, .y = body.y, .width = half, .height = body.height };
		Rect right_rect = { .x = body.x + half + 1.0f, .y = body.y, .width = half, .height = body.height };

		rl::begin_scissor_mode((int)body.x, (int)body.y, (int)body.width, (int)body.height);
		for (int i = self.scroll; i < last; i++)
		{
			DiffRowView* row = &self.rows[i];
			float y          = body.y + (float)(i - self.scroll) * line_h;
			if (row.header)
			{
				bool hunk_selected = row.hunk_index == self.selected_hunk;
				rl::draw_rectangle_rec(
					{ .x = body.x, .y = y, .width = body.width, .height = line_h },
					hunk_selected ? t.panel_selected : t.panel_bg_alt
				);
				draw_row_text(
					body.x + ui::pxf(10.0f),
					y + ui::pxf(2.0f),
					row.header_text,
					(float)ui::tpx(ui::TYPE_BODY),
					hunk_selected ? t.selection_text : t.panel_header
				);
				if (hunk_selected && !self.untracked && self.rev.len == 0 && self.error.len == 0)
				{
					RLColor hint_color = self.patch_pending
						? theme::ensure_contrast(t.panel_disabled, t.panel_selected, 3.2f)
						: t.selection_text;
					String hint        = self.staged ? "U: unstage hunk" : "S: stage hunk";
					@pool()
					{
						float width = ui::measure_text_ex(
							ui::font(),
							hint.zstr_tcopy(),
							(float)ui::tpx(ui::TYPE_CAPTION),
							0.0f
						)[0];
						ui::text_draw_ex(
							ui::font(),
							hint.zstr_tcopy(),
							{ body.x + body.width - width - ui::pxf(10.0f), y + ui::pxf(3.0f) },
							(float)ui::tpx(ui::TYPE_CAPTION),
							0.0f,
							hint_color
						);
					};
				}
				continue;
			}
			if (!side)
			{
				if (row.left_kind == DiffLineKind.ADD)
				{
					rl::draw_rectangle_rec(
						{ .x = body.x, .y = y, .width = body.width, .height = line_h },
						theme::with_alpha(theme::current().git_added, 28)
					);
				}
				else if (row.left_kind == DiffLineKind.DELETE)
				{
					rl::draw_rectangle_rec(
						{ .x = body.x, .y = y, .width = body.width, .height = line_h },
						theme::with_alpha(theme::current().git_deleted, 28)
					);
				}
				draw_line_number(
					body.x,
					gutter,
					y + ui::pxf(1.0f),
					row.left_no,
					(float)ui::tpx(ui::TYPE_BODY),
					theme::current().panel_dim
				);
				if (row.left_kind == DiffLineKind.ADD)
				{
					draw_row_text(body.x + gutter, y + ui::pxf(1.0f), "+", text_size, theme::current().git_added);
				}
				else if (row.left_kind == DiffLineKind.DELETE)
				{
					draw_row_text(body.x + gutter, y + ui::pxf(1.0f), "-", text_size, theme::current().git_deleted);
				}
				continue;
			}
			if (row.has_left && row.left_kind == DiffLineKind.DELETE)
			{
				rl::draw_rectangle_rec(
					{ .x = left_rect.x, .y = y, .width = left_rect.width, .height = line_h },
					theme::with_alpha(theme::current().git_deleted, 28)
				);
			}
			if (row.has_right && row.right_kind == DiffLineKind.ADD)
			{
				rl::draw_rectangle_rec(
					{ .x = right_rect.x, .y = y, .width = right_rect.width, .height = line_h },
					theme::with_alpha(theme::current().git_added, 28)
				);
			}
			if (row.has_left)
			{
				draw_line_number(
					left_rect.x,
					gutter,
					y + ui::pxf(1.0f),
					row.left_no,
					(float)ui::tpx(ui::TYPE_BODY),
					theme::current().panel_dim
				);
			}
			if (row.has_right)
			{
				draw_line_number(
					right_rect.x,
					gutter,
					y + ui::pxf(1.0f),
					row.right_no,
					(float)ui::tpx(ui::TYPE_BODY),
					theme::current().panel_dim
				);
			}
		}
		rl::end_scissor_mode();

		if (side)
		{
			rl::draw_rectangle_rec(
				{ .x = body.x + half, .y = body.y, .width = 1.0f, .height = body.height },
				style.separator
			);
			if (self.left_highlighter)
			{
				self.left_highlighter.ensure_parsed();
				self.left_highlighter.begin_runs();
			}
			rl::begin_scissor_mode(
				(int)(left_rect.x + gutter),
				(int)body.y,
				(int)(left_rect.width - gutter),
				(int)body.height
			);
			for (int i = self.scroll; i < last; i++)
			{
				DiffRowView* row = &self.rows[i];
				if (!row.has_left || row.header) continue;
				float y = body.y + (float)(i - self.scroll) * line_h + ui::pxf(1.0f);
				if (self.left_highlighter)
				{
					draw_highlighted_line(
						self.left_highlighter,
						&self.left_table,
						row.left_line,
						row.left_text,
						left_rect.x + gutter,
						y,
						char_w,
						text_size,
						self.h_scroll
					);
				}
				else
				{
					draw_row_text(
						left_rect.x + gutter - self.h_scroll,
						y,
						row.left_text,
						text_size,
						diff_text_color(row.left_kind)
					);
				}
			}
			rl::end_scissor_mode();
			if (self.right_highlighter)
			{
				self.right_highlighter.ensure_parsed();
				self.right_highlighter.begin_runs();
			}
			rl::begin_scissor_mode(
				(int)(right_rect.x + gutter),
				(int)body.y,
				(int)(right_rect.width - gutter),
				(int)body.height
			);
			for (int i = self.scroll; i < last; i++)
			{
				DiffRowView* row = &self.rows[i];
				if (!row.has_right || row.header) continue;
				float y = body.y + (float)(i - self.scroll) * line_h + ui::pxf(1.0f);
				if (self.right_highlighter)
				{
					draw_highlighted_line(
						self.right_highlighter,
						&self.right_table,
						row.right_line,
						row.right_text,
						right_rect.x + gutter,
						y,
						char_w,
						text_size,
						self.h_scroll
					);
				}
				else
				{
					draw_row_text(
						right_rect.x + gutter - self.h_scroll,
						y,
						row.right_text,
						text_size,
						diff_text_color(row.right_kind)
					);
				}
			}
			rl::end_scissor_mode();
		}
		else
		{
			rl::begin_scissor_mode(
				(int)(body.x + gutter + char_w),
				(int)body.y,
				(int)(body.width - gutter - char_w),
				(int)body.height
			);
			for (int i = self.scroll; i < last; i++)
			{
				DiffRowView* row = &self.rows[i];
				if (row.header) continue;
				float y = body.y + (float)(i - self.scroll) * line_h + ui::pxf(1.0f);
				draw_row_text(
					body.x + gutter + char_w - self.h_scroll,
					y,
					row.left_text,
					text_size,
					diff_text_color(row.left_kind)
				);
			}
			rl::end_scissor_mode();
		}
	}

	Rect footer = ui::footer_rect(panel, footer_h);
	rl::draw_rectangle_rec({ .x = footer.x, .y = footer.y, .width = footer.width, .height = 1.0f }, style.separator);
	String mode_label = self.mode == DiffMode.INLINE ? "Inline" : "Side by side";
	@pool()
	{
		String hint = string::format(tmem, "%s    Tab: mode    [ ]: hunk    S/U: apply hunk    Esc: close", mode_label);
		ui::text_draw_ex(
			ui::font(),
			hint.zstr_tcopy(),
			{ footer.x + ui::pxf(12.0f), footer.y + ui::pxf(12.0f) },
			(float)ui::tpx(ui::TYPE_BODY),
			0.0f,
			t.panel_dim
		);
		if (self.diff.truncated)
		{
			String truncated = "truncated";
			float w          = ui::measure_text(ui::font(), truncated, (float)ui::tpx(ui::TYPE_BODY));
			ui::text_draw_ex(
				ui::font(),
				truncated.zstr_tcopy(),
				{ footer.x + footer.width - w - ui::pxf(12.0f), footer.y + ui::pxf(12.0f) },
				(float)ui::tpx(ui::TYPE_BODY),
				0.0f,
				t.panel_disabled
			);
		}
	};
}