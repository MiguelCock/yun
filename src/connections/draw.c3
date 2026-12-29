module yun::connections;

import raylib6::rl;
import std::collections::list;
import std::math;
import yun::connection_details;
import yun::highlight;
import yun::icons;
import yun::imports;
import yun::language;
import yun::project;
import yun::symbols;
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

fn void Connections.draw(
	&self,
	RLFont font,
	project::Project* project,
	imports::ImportIndex* index,
	symbols::Symbols* symbols
)
{
	if (!self.open)
	{
		self.motion.update(false);
		return;
	}
	self.motion.update(true);
	self.refresh(project, index, symbols);
	self.ensure_details(project, symbols);

	float scale = ui::scale();
	float text  = ui::text_scale();
	Rect panel  = self.panel_rect();
	panel.x += self.motion.offset(ui::pxf(12.0f));
	ui::PanelStyle style = ui::modal_style();
	ui::panel_draw(panel, style);
	self.hits.clear();

	float list_w     = LIST_WIDTH * scale;
	float icon_px    = icons::icon_size(20);
	Rect header_rect = ui::panel_header_rect(panel, HEADER_HEIGHT * scale);
	Rect body        = ui::panel_body_rect(panel, HEADER_HEIGHT * scale);
	float list_y     = body.y;
	ui::panel_header_surface(header_rect, style);
	ui::HeaderIconLayout header_layout = ui::header_icon_layout(
		header_rect,
		(float)ui::px(12),
		(float)ui::px(9),
		icon_px,
		(float)ui::px(6)
	);
	Theme* t = theme::current();
	icons::draw(icons::IconKind.CONNECTIONS, header_layout.icon, t.panel_header);
	@pool()
	{
		String title = self.active_label.len > 0
			? string::format(tmem, "Connections - %s", self.active_label)
			: "Connections".copy(tmem);
		ui::text_draw(
			font,
			ui::elide_text(font, title, 17.0f * text, header_layout.title.width),
			header_layout.title.x,
			header_layout.title.y,
			17.0f * text,
			t.panel_text
		);
	};
	ui::separator_h(
		{
			.x = header_rect.x + 2.0f,
			.y = header_rect.y + header_rect.height - 1.0f,
			.width = header_rect.width - 4.0f,
			.height = 1.0f,
		}
	);
	ui::separator_v({ .x = panel.x + list_w, .y = list_y, .width = 1.0f, .height = body.height });
	if (self.rows.len() == 0)
	{
		ui::empty_state(
			font,
			{ .x = panel.x + 2.0f, .y = list_y, .width = list_w - 4.0f, .height = body.height },
			"No connections",
			"Open imports from a card or hover an arrow"
		);
		ui::empty_state(
			font,
			{
				.x = panel.x + list_w + 8.0f,
				.y = list_y,
				.width = panel.width - list_w - 16.0f,
				.height = body.height
			},
			"No module selected",
			"Only used imports and importers are listed"
		);
		return;
	}

	ui::ScrollList list = scroll_list_for(panel, (int)self.rows.len(), self.scroll);
	float row_h         = list.row_height;
	int visible         = self.visible_rows();
	int shown           = (int)self.rows.len() - self.scroll;
	if (shown > visible) shown = visible;
	rl::begin_scissor_mode((int)panel.x + 2, (int)list_y, (int)list_w - 4, (int)((float)shown * row_h));
	bool pressed               = rl::is_mouse_button_down(rl::RLMouseButton.LEFT);
	ui::ListRowStyle row_style = ui::list_row_style();
	for (int slot = 0; slot < visible; slot++)
	{
		int row_index = self.scroll + slot;
		if (row_index >= (int)self.rows.len()) break;
		ConnectionRow kind_row = self.rows.get((sz)row_index);
		Rect row_rect          = list.row_rect(row_index);
		if (kind_row.kind == ConnectionRowKind.SECTION)
		{
			RLColor section_color = theme::with_alpha(t.panel_header, 230);
			rl::draw_rectangle_rec(
				{
					.x = row_rect.x + (float)ui::px(8),
					.y = row_rect.y + row_rect.height - (float)ui::px(7),
					.width = math::max(0.0f, row_rect.width - (float)ui::px(16)),
					.height = 1.0f,
				},
				theme::with_alpha(t.panel_border, 140)
			);
			ui::text_draw(
				font,
				kind_row.title,
				row_rect.x + (float)ui::px(12),
				row_rect.y + (float)ui::px(12),
				12.0f * text,
				section_color
			);
			continue;
		}
		ConnectionRow row = kind_row;
		float y           = row_rect.y;
		ui::ControlState row_state = ui::control_state_from(
			{
				.hovered = row_index == self.hover && row_index != self.selected,
				.pressed = row_index == self.hover && row_index != self.selected && pressed,
				.selected = row_index == self.selected,
			}
		);
		RLColor row_fill = ui::list_row_fill(row_state, row_style);
		if (row_fill[3] != 0) ui::row(row_rect, row_fill);
		if (row_index == self.selected)
		{
			RLColor border = theme::ensure_contrast(t.focus_ring, t.panel_bg, 3.0f);
			if (self.focused && self.focus_level == ConnectionFocusLevel.DETAIL)
			{
				border = theme::mix(border, t.panel_border, 0.45f);
			}
			ui::rounded_rect_lines(
				{
					.x = row_rect.x + 3.0f,
					.y = row_rect.y + 3.0f,
					.width = row_rect.width - 6.0f,
					.height = row_rect.height - 6.0f
				},
				ui::row_radius(),
				1.5f,
				border
			);
			rl::draw_rectangle_rec(
				{
					.x = row_rect.x + 3.0f,
					.y = row_rect.y + 8.0f,
					.width = 3.0f,
					.height = row_rect.height - 16.0f,
				},
				border
			);
		}
		RLColor title_color = row.incoming
			? theme::ensure_contrast(t.focus_ring, t.panel_bg, 3.0f)
			: theme::ensure_contrast(t.import_solid, t.panel_bg, 3.0f);
		float x             = row_rect.x + (float)ui::px(14);
		float max_x         = row_rect.x + list_w - (float)ui::px(12);
		@pool()
		{
			ui::text_draw(
				font,
				ui::elide_text(font, row.title, 15.0f * text, max_x - x),
				x,
				y + (float)ui::px(5),
				15.0f * text,
				title_color
			);
			ui::text_draw(
				font,
				ui::elide_text(font, row.subtitle, 12.0f * text, max_x - x),
				x,
				y + (float)ui::px(25),
				12.0f * text,
				t.panel_dim
			);
		};
	}
	rl::end_scissor_mode();
	if ((int)self.rows.len() > visible)
	{
		Rect track = {
			.x = panel.x + list_w - (float)ui::px(5),
			.y = list_y + 2.0f,
			.width = (float)ui::px(3),
			.height = panel.y + panel.height - list_y - 4.0f,
		};
		list.draw_scrollbar(track);
	}

	float detail_left = panel.x + list_w + (float)ui::px(8);
	float detail_w    = panel.width - list_w - (float)ui::px(16);
	float detail_top  = list_y + (float)ui::px(8);
	float detail_h    = panel.y + panel.height - detail_top - (float)ui::px(8);
	Rect card = {
		.x = detail_left - 4.0f,
		.y = detail_top - 4.0f,
		.width = detail_w + 8.0f,
		.height = detail_h + 8.0f,
	};
	float card_radius    = card.width > 0.0f ? ui::row_radius() : 0.0f;
	bool detail_active   = self.focused && self.focus_level == ConnectionFocusLevel.DETAIL;
	float shadow_dx      = detail_active ? 4.0f : 3.0f;
	float shadow_dy      = detail_active ? 5.0f : 4.0f;
	RLColor shadow_color = theme::with_alpha(t.shadow, detail_active ? 195 : 150);
	ui::rounded_rect(
		{ .x = card.x + shadow_dx, .y = card.y + shadow_dy, .width = card.width, .height = card.height },
		card_radius,
		shadow_color
	);
	RLColor card_fill = theme::mix(t.panel_bg_alt, t.panel_bg, 0.35f);
	ui::rounded_rect(card, card_radius, card_fill);
	RLColor focus_color = theme::ensure_contrast(t.focus_ring, t.panel_bg, 3.0f);
	RLColor card_border = detail_active ? focus_color : theme::mix(focus_color, t.panel_border, 0.55f);
	ui::rounded_rect_lines(card, card_radius, detail_active ? 1.8f : 1.3f, card_border);
	rl::draw_rectangle_rec(
		{
			.x = card.x + 3.0f,
			.y = card.y + 9.0f,
			.width = 3.0f,
			.height = math::max(0.0f, card.height - 18.0f),
		},
		focus_color
	);
	float detail_x      = detail_left + (float)ui::px(4);
	float detail_y      = detail_top + (float)ui::px(4);
	float inner_w       = detail_w - (float)ui::px(8);
	ConnectionRow row   = self.rows.get((sz)self.selected);
	RLColor title_color = row.incoming
		? theme::ensure_contrast(t.focus_ring, t.panel_bg, 3.0f)
		: theme::ensure_contrast(t.import_solid, t.panel_bg, 3.0f);
	@pool()
	{
		ui::text_draw(
			font,
			ui::elide_text(font, row.title, 17.0f * text, inner_w),
			detail_x,
			detail_y,
			17.0f * text,
			title_color
		);
		String subtitle = string::format(
			tmem,
			"%s  -  %s",
			row.subtitle,
			row.members.len() == 1 ? "1 source" : string::format(tmem, "%d sources", (long)row.members.len())
		);
		ui::text_draw(
			font,
			ui::elide_text(font, subtitle, 12.0f * text, inner_w),
			detail_x,
			detail_y + (float)ui::px(23),
			12.0f * text,
			t.panel_dim
		);
	};
	RLColor accent_color = theme::ensure_contrast(t.focus_ring, t.panel_bg, 3.0f);
	float content_top    = detail_y + (float)ui::px(44);
	float available_h    = card.y + card.height - content_top - (float)ui::px(8);

	if (self.details.symbols.len() == 0)
	{
		if (symbols.scanning)
		{
			ui::empty_state(
				font,
				{ .x = detail_x, .y = content_top, .width = inner_w, .height = available_h },
				"Scanning symbols",
				"The target file is being indexed"
			);
		}
		else if (self.details.is_file_dependency())
		{
			ui::empty_state(
				font,
				{ .x = detail_x, .y = content_top, .width = inner_w, .height = available_h },
				"File or asset dependency",
				"This import references a file rather than named symbols"
			);
		}
		else
		{
			ui::empty_state(
				font,
				{ .x = detail_x, .y = content_top, .width = inner_w, .height = available_h },
				"No used symbols",
				"Only symbols referenced by this import are shown"
			);
		}
		return;
	}

	self.clamp_detail_scroll();
	float content_h                   = self.detail_content_height(scale);
	ui::ListRowStyle detail_row_style = ui::list_row_style();
	rl::begin_scissor_mode((int)detail_x, (int)content_top, (int)inner_w, (int)available_h);
	float y              = content_top - self.detail_scroll * USAGE_ROW * scale;
	int detail_row_index = 0;
	for (sz i = 0; i < self.details.symbols.len(); i++)
	{
		connection_details::DetailSymbol symbol = self.details.symbols.get(i);
		if (!symbol.module_fallback)
		{
			Rect def_rect = {
				.x = detail_x,
				.y = y,
				.width = inner_w - (float)ui::px(4),
				.height = DETAIL_ROW * scale,
			};
			if (y + DETAIL_ROW * scale >= content_top && y <= content_top + available_h)
			{
				@pool()
				{
					String kind_text = string::format(tmem, "%s", symbol.kind);
					ui::text_draw(
						font,
						kind_text,
						detail_x + (float)ui::px(4),
						y + (float)ui::px(5),
						11.0f * text,
						t.panel_dim
					);
					float kind_w   = ui::measure_text_ex(font, kind_text.zstr_tcopy(), 11.0f * text, 0.0f)[0];
					String display = symbol.alias_name.len > 0
						? string::format(tmem, "%s as %s", symbol.name, symbol.alias_name)
						: symbol.name;
					float name_x   = detail_x + (float)ui::px(8) + kind_w;
					ui::text_draw(
						font,
						ui::elide_text(
							font,
							display,
							15.0f * text,
							math::max(0.0f, inner_w - (name_x - detail_x) - (float)ui::px(70))
						),
						name_x,
						y + (float)ui::px(1),
						15.0f * text,
						accent_color
					);
					String where = symbol.has_target
						? string::format(tmem, "%d:%d", (long)(symbol.line + 1), (long)(symbol.column + 1))
						: "";
					if (where.len > 0)
					{
						float where_w = ui::measure_text_ex(font, where.zstr_tcopy(), 13.0f * text, 0.0f)[0];
						ui::text_draw(
							font,
							where,
							detail_x + inner_w - where_w - (float)ui::px(6),
							y + (float)ui::px(4),
							13.0f * text,
							t.panel_dim
						);
					}
				};
				if (symbol.has_target && symbol.target_path.len > 0)
				{
					self.hits.push(
						{
							.rect = def_rect,
							.path = symbol.target_path,
							.line = symbol.line,
							.column = symbol.column,
							.detail_row = -1,
						}
					);
				}
			}
			y += DETAIL_ROW * scale;
		}
		for (sz u = 0; u < symbol.usages.len(); u++)
		{
			connection_details::DetailUsage usage = symbol.usages.get(u);
			int current_detail_row                = detail_row_index;
			detail_row_index++;
			Rect usage_rect = {
				.x = detail_x + (float)ui::px(4),
				.y = y,
				.width = inner_w - (float)ui::px(8),
				.height = USAGE_ROW * scale,
			};
			if (y + USAGE_ROW * scale >= content_top && y <= content_top + available_h)
			{
				bool selected        = current_detail_row == self.detail_selected;
				bool selected_active = selected && self.focused && self.focus_level == ConnectionFocusLevel.DETAIL;
				bool hovered         = current_detail_row == self.detail_hover && !selected;
				ui::ControlState detail_state = ui::control_state_from(
					{ .hovered = hovered, .pressed = hovered && pressed, .selected = selected }
				);
				RLColor detail_fill = ui::list_row_fill(detail_state, detail_row_style);
				if (detail_fill[3] != 0) ui::row(usage_rect, detail_fill);
				if (selected)
				{
					RLColor row_border = selected_active ? focus_color : theme::mix(focus_color, t.panel_border, 0.55f);
					ui::rounded_rect_lines(
						{
							.x = usage_rect.x + 1.0f,
							.y = usage_rect.y + 2.0f,
							.width = usage_rect.width - 2.0f,
							.height = usage_rect.height - 4.0f,
						},
						ui::row_radius(),
						1.5f,
						row_border
					);
					rl::draw_rectangle_rec(
						{
							.x = usage_rect.x + 1.0f,
							.y = usage_rect.y + 5.0f,
							.width = 3.0f,
							.height = usage_rect.height - 10.0f,
						},
						row_border
					);
				}
				@pool()
				{
					String loc = string::format(tmem, "%d:%d", (long)(usage.line + 1), (long)(usage.column + 1));
					ui::text_draw(
						font,
						loc,
						detail_x + (float)ui::px(12),
						y + (float)ui::px(3),
						13.0f * text,
						t.panel_dim
					);
					float loc_w             = ui::measure_text_ex(font, loc.zstr_tcopy(), 13.0f * text, 0.0f)[0];
					String emphasis         = symbol.alias_name.len > 0 ? symbol.alias_name : symbol.name;
					language::Language lang = usage.source_path.len > 0
						? language::language_for_path(usage.source_path)
						: language::Language.NONE;
					float snippet_x         = detail_x + (float)ui::px(18) + loc_w;
					draw_code_snippet(
						font,
						snippet_x,
						y + (float)ui::px(3),
						12.0f * text,
						detail_x + inner_w - (float)ui::px(4) - snippet_x,
						usage.preview,
						self.snippet_spans(lang, usage.preview),
						emphasis,
						usage.token_offset,
						usage.token_len,
						accent_color,
						t.panel_text
					);
				};
				self.hits.push(
					{
						.rect = usage_rect,
						.path = usage.source_path,
						.line = usage.line,
						.column = usage.column,
						.detail_row = current_detail_row,
					}
				);
			}
			y += USAGE_ROW * scale;
		}
	}
	rl::end_scissor_mode();
	if (content_h > available_h)
	{
		Rect track = {
			.x = panel.x + panel.width - (float)ui::px(5),
			.y = content_top,
			.width = (float)ui::px(3),
			.height = available_h,
		};
		ui::draw_scrollbar(
			track,
			content_h / (USAGE_ROW * scale),
			available_h / (USAGE_ROW * scale),
			self.detail_scroll,
			false,
			t.editor_scrollbar,
			t.panel_dim,
			t.panel_text
		);
	}
}