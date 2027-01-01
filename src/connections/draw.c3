module yun::connections;
import raylib6::rl;
import std::math;
import yun::connection_details;
import yun::icons;
import yun::imports;
import yun::language;
import yun::project;
import yun::symbols;
import yun::theme;
import yun::ui;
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

	float scale          = ui::scale();
	Rect panel           = self.content_panel_rect();
	ui::PanelStyle style = ui::modal_style();
	ui::panel_draw(panel, style);
	float list_w     = LIST_WIDTH * scale;
	float icon_px    = icons::icon_size(ui::ICON_ACTION);
	Rect header_rect = ui::panel_header_rect(panel, HEADER_HEIGHT * scale);
	Rect body        = ui::panel_body_rect(panel, HEADER_HEIGHT * scale);
	float list_y     = body.y;
	ui::panel_header_surface(header_rect, style);
	ui::HeaderIconLayout header_layout = ui::header_icon_layout(
		header_rect,
		(float)ui::px(ui::SPACE_12),
		(float)ui::px(ui::SPACE_8),
		icon_px,
		(float)ui::px(ui::SPACE_8)
	);
	Theme* t = theme::current();
	icons::draw(icons::IconKind.CONNECTIONS, header_layout.icon, style.header_text);
	float header_size = ui::type_label();
	@pool()
	{
		String title = self.active_label.len > 0
			? string::format(tmem, "Connections - %s", self.active_label)
			: "Connections".copy(tmem);
		ui::text_draw(
			font,
			ui::elide_text(font, title, header_size, header_layout.title.width),
			header_layout.title.x,
			ui::text_center_y(header_layout.title, header_size),
			header_size,
			style.header_text
		);
	};
	ui::separator_h(
		{
			.x = header_rect.x + 2.0f,
			.y = header_rect.y + header_rect.height - ui::BORDER_HAIRLINE,
			.width = header_rect.width - 4.0f,
			.height = ui::BORDER_HAIRLINE,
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
	Rect list_clip      = self.list_clip_rect(panel);
	rl::begin_scissor_mode((int)list_clip.x, (int)list_clip.y, (int)list_clip.width, (int)list_clip.height);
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
				row_rect.x + (float)ui::px(ui::SPACE_12),
				row_rect.y + (float)ui::px(ui::SPACE_12),
				ui::type_small(),
				section_color
			);
			continue;
		}
		ConnectionRow row = kind_row;
		float y           = row_rect.y;
		bool row_hovered  = row_index != self.selected && ui::interaction_is_hovered(connections_row_widget(row_index));
		bool row_pressed  = row_hovered && ui::interaction_is_pressed(connections_row_widget(row_index));
		ui::ControlState row_state = ui::control_state_from(
			{
				.hovered = row_hovered,
				.pressed = row_pressed,
				.selected = row_index == self.selected,
			}
		);
		RLColor row_fill = ui::list_row_fill(row_state, row_style);
		if (row_fill[3] != 0) ui::row(row_rect, row_fill);
		if (row_index == self.selected)
		{
			RLColor border = theme::ensure_contrast(t.focus_ring, row_fill, 3.0f);
			if (self.focused && self.focus_level == ConnectionFocusLevel.MODULES)
			{
				ui::rounded_rect_lines(
					{
						.x = row_rect.x + 3.0f,
						.y = row_rect.y + 3.0f,
						.width = row_rect.width - 6.0f,
						.height = row_rect.height - 6.0f,
					},
					ui::row_radius(),
					ui::BORDER_HAIRLINE,
					border
				);
			}
			rl::draw_rectangle_rec(
				{
					.x = row_rect.x + 3.0f,
					.y = row_rect.y + ui::pxf((float)ui::SPACE_8),
					.width = ui::pxf(2.0f),
					.height = row_rect.height - ui::pxf((float)ui::SPACE_16),
				},
				border
			);
		}
		RLColor title_base     = row.incoming
			? theme::ensure_contrast(t.focus_ring, t.panel_bg, 3.0f)
			: theme::ensure_contrast(t.import_solid, t.panel_bg, 3.0f);
		RLColor title_color    = theme::ensure_contrast(title_base, row_fill, 4.5f);
		RLColor subtitle_color = theme::ensure_contrast(t.panel_dim, row_fill, 3.2f);
		float x                = row_rect.x + (float)ui::px(14);
		float max_x            = row_rect.x + list_w - (float)ui::px(ui::SPACE_12);
		@pool()
		{
			ui::text_draw(
				font,
				ui::elide_text(font, row.title, ui::type_body(), max_x - x),
				x,
				y + (float)ui::px(7),
				ui::type_body(),
				title_color
			);
			ui::text_draw(
				font,
				ui::elide_text(font, row.subtitle, ui::type_caption(), max_x - x),
				x,
				y + (float)ui::px(25),
				ui::type_caption(),
				subtitle_color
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

	ConnectionDetailLayout layout = self.detail_layout(panel);
	Rect card                     = layout.card;
	float card_radius             = card.width > 0.0f ? ui::row_radius() : 0.0f;
	bool detail_active            = self.focused && self.focus_level == ConnectionFocusLevel.DETAIL;
	RLColor card_fill             = theme::mix(t.panel_bg_alt, t.panel_bg, 0.35f);
	ui::panel_shadow_styled(card, card_radius, t.shadow, ui::PanelElevation.LOW);
	ui::rounded_rect(card, card_radius, card_fill);
	RLColor focus_color = theme::ensure_contrast(t.focus_ring, card_fill, 3.0f);
	RLColor card_border = detail_active ? focus_color : t.panel_border;
	ui::rounded_rect_lines(card, card_radius, ui::BORDER_HAIRLINE, card_border);
	if (detail_active)
	{
		rl::draw_rectangle_rec(
			{
				.x = card.x + 3.0f,
				.y = card.y + ui::pxf(9.0f),
				.width = ui::pxf(2.0f),
				.height = math::max(0.0f, card.height - ui::pxf(18.0f)),
			},
			focus_color
		);
	}
	float detail_x      = layout.detail_x;
	float detail_y      = layout.detail_y;
	float inner_w       = layout.inner_w;
	ConnectionRow row   = self.rows.get((sz)self.selected);
	RLColor title_base  = row.incoming
		? theme::ensure_contrast(t.focus_ring, t.panel_bg, 3.0f)
		: theme::ensure_contrast(t.import_solid, t.panel_bg, 3.0f);
	RLColor title_color = theme::ensure_contrast(title_base, card_fill, 4.5f);
	RLColor detail_dim  = theme::ensure_contrast(t.panel_dim, card_fill, 3.2f);
	@pool()
	{
		ui::text_draw(
			font,
			ui::elide_text(font, row.title, ui::type_title(), inner_w),
			detail_x,
			detail_y,
			ui::type_title(),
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
			ui::elide_text(font, subtitle, ui::type_small(), inner_w),
			detail_x,
			detail_y + (float)ui::px(23),
			ui::type_small(),
			detail_dim
		);
	};
	RLColor accent_color = theme::ensure_contrast(t.focus_ring, card_fill, 3.0f);
	float content_top    = layout.content_top;
	float available_h    = layout.available_h;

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
	Rect detail_clip                  = self.detail_clip_rect(panel);
	rl::begin_scissor_mode((int)detail_clip.x, (int)detail_clip.y, (int)detail_clip.width, (int)detail_clip.height);
	float y              = content_top - self.detail_scroll * USAGE_ROW * scale;
	int detail_row_index = 0;
	for (sz i = 0; i < self.details.symbols.len(); i++)
	{
		connection_details::DetailSymbol symbol = self.details.symbols.get(i);
		if (!symbol.module_fallback)
		{
			if (y + DETAIL_ROW * scale >= content_top && y <= content_top + available_h)
			{
				@pool()
				{
					String kind_text = string::format(tmem, "%s", symbol.kind);
					ui::text_draw(
						font,
						kind_text,
						detail_x + (float)ui::px(ui::SPACE_4),
						y + (float)ui::px(5),
						ui::type_caption(),
						detail_dim
					);
					float kind_w   = ui::measure_text_ex(font, kind_text.zstr_tcopy(), ui::type_caption(), 0.0f)[0];
					String display = symbol.alias_name.len > 0
						? string::format(tmem, "%s as %s", symbol.name, symbol.alias_name)
						: symbol.name;
					float name_x   = detail_x + (float)ui::px(ui::SPACE_8) + kind_w;
					ui::text_draw(
						font,
						ui::elide_text(
							font,
							display,
							ui::type_body(),
							math::max(0.0f, inner_w - (name_x - detail_x) - (float)ui::px(70))
						),
						name_x,
						y + (float)ui::px(1),
						ui::type_body(),
						accent_color
					);
					String where = symbol.has_target
						? string::format(tmem, "%d:%d", (long)(symbol.line + 1), (long)(symbol.column + 1))
						: "";
					if (where.len > 0)
					{
						float where_w = ui::measure_text_ex(font, where.zstr_tcopy(), ui::type_caption(), 0.0f)[0];
						ui::text_draw(
							font,
							where,
							detail_x + inner_w - where_w - (float)ui::px(ui::SPACE_6),
							y + (float)ui::px(4),
							ui::type_caption(),
							detail_dim
						);
					}
				};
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
				bool selected              = current_detail_row == self.detail_selected;
				bool selected_active       = selected && self.focused
					&& self.focus_level == ConnectionFocusLevel.DETAIL;
				ui::WidgetId detail_widget = connections_detail_row_widget(current_detail_row);
				bool hovered               = !selected && ui::interaction_is_hovered(detail_widget);
				bool detail_pressed        = hovered && ui::interaction_is_pressed(detail_widget);
				ui::ControlState detail_state = ui::control_state_from(
					{ .hovered = hovered, .pressed = detail_pressed, .selected = selected }
				);
				RLColor detail_fill = ui::list_row_fill(detail_state, detail_row_style);
				if (detail_fill[3] != 0) ui::row(usage_rect, detail_fill);
				if (selected)
				{
					RLColor row_border = selected_active
						? focus_color
						: theme::ensure_contrast(focus_color, detail_fill, 3.0f);
					if (selected_active)
					{
						ui::rounded_rect_lines(
							{
								.x = usage_rect.x + 1.0f,
								.y = usage_rect.y + 2.0f,
								.width = usage_rect.width - 2.0f,
								.height = usage_rect.height - 4.0f,
							},
							ui::row_radius(),
							ui::BORDER_HAIRLINE,
							row_border
						);
					}
					rl::draw_rectangle_rec(
						{
							.x = usage_rect.x + 1.0f,
							.y = usage_rect.y + 5.0f,
							.width = ui::pxf(2.0f),
							.height = usage_rect.height - 10.0f,
						},
						row_border
					);
				}
				@pool()
				{
					String loc     = string::format(tmem, "%d:%d", (long)(usage.line + 1), (long)(usage.column + 1));
					float loc_size = ui::type_small();
					ui::text_draw(
						font,
						loc,
						detail_x + (float)ui::px(ui::SPACE_12),
						y + (float)ui::px(3),
						loc_size,
						theme::ensure_contrast(t.panel_dim, detail_fill, 3.2f)
					);
					float loc_w             = ui::measure_text_ex(font, loc.zstr_tcopy(), loc_size, 0.0f)[0];
					String emphasis         = symbol.alias_name.len > 0 ? symbol.alias_name : symbol.name;
					language::Language lang = usage.source_path.len > 0
						? language::language_for_path(usage.source_path)
						: language::Language.NONE;
					float snippet_x         = detail_x + (float)ui::px(18) + loc_w;
					draw_code_snippet(
						font,
						snippet_x,
						y + (float)ui::px(3),
						ui::type_small(),
						detail_x + inner_w - (float)ui::px(ui::SPACE_4) - snippet_x,
						usage.preview,
						self.snippet_spans(lang, usage.preview),
						emphasis,
						usage.token_offset,
						usage.token_len,
						accent_color,
						theme::ensure_contrast(t.panel_text, detail_fill, 4.5f)
					);
				};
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