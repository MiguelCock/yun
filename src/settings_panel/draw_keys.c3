module yun::settings_panel;

import raylib6::rl;
import std::math;
import yun::commands;
import yun::config;
import yun::input;
import yun::keymap;
import yun::settings;
import yun::icons;
import yun::theme;
import yun::ui;

fn String Panel.binding_source(&self, commands::CommandId id, config::Config* config)
{
	if (config == null) return "default";
	String chord;
	settings::SettingLayer layer;
	if (!config.keymap_override(commands::command_name(id), &chord, &layer)) return "default";
	return layer == settings::SettingLayer.PROJECT ? "project" : "global";
}

fn String Panel.key_empty_title(&self)
{
	if (self.query_len > 0) return "No matching keybindings";
	switch (self.key_filter)
	{
		case KeyFilter.CONFLICTS:
			return "No shortcut conflicts";
		case KeyFilter.MODIFIED:
			return "No modified bindings";
		case KeyFilter.UNBOUND:
			return "No unbound commands";
		case KeyFilter.ALL:
		case KeyFilter.COUNT:
			return "No keybindings";
	}
}

fn String Panel.key_empty_hint(&self)
{
	if (self.query_len > 0) return "Try another search or filter.";
	switch (self.key_filter)
	{
		case KeyFilter.CONFLICTS:
			return "Every shortcut is unique in its context.";
		case KeyFilter.MODIFIED:
			return "Every shortcut is at its default.";
		case KeyFilter.UNBOUND:
			return "Every command has a shortcut.";
		case KeyFilter.ALL:
		case KeyFilter.COUNT:
			return "";
	}
}

fn void Panel.draw_key_filters(&self, RLFont font)
{
	RLVector2 mouse = input::mouse_position();
	bool mouse_down = input::mouse_button_down(rl::RLMouseButton.LEFT);
	for (int i = 0; i < (int)KEY_FILTER_LABELS.len; i++)
	{
		Rect r                 = self.filter_rect(i);
		bool active            = (int)self.key_filter == i;
		ui::ControlState state = ui::control_state_full(r, mouse, mouse_down, true, false, active, false);
		ui::ChipStyle style    = key_filter_chip_style(active);
		ui::chip_draw(font, r, key_filter_label((KeyFilter)i), (float)ui::tpx(14), state, style);
	}
}

fn void Panel.draw_key_card(
	&self,
	RLFont font,
	Rect card,
	int index,
	bool selected,
	bool hovered,
	bool mouse_down,
	keymap::Keymap* keymap,
	config::Config* config
)
{
	Row row                = self.rows[index];
	commands::CommandId id = row.command;
	Theme* t               = theme::current();
	ui::ControlState state = row_control_state(selected, hovered, mouse_down);
	RLColor card_fill      = key_card_fill(state);
	ui::ButtonStyle button = ui::button_style();
	ui::rounded_rect(card, ui::row_radius(), card_fill);
	if (selected)
	{
		ui::focus_ring(card);
	}
	else if (button.border_enabled)
	{
		ui::rounded_rect_lines(card, ui::row_radius(), 1.0f, button.border);
	}
	RLColor primary   = key_card_text_color(state, card_fill, t);
	RLColor secondary = key_card_secondary_color(state, card_fill, t);

	String source        = self.binding_source(id, config);
	float source_size    = (float)ui::tpx(13);
	float source_width   = ui::measure_text(font, source, source_size);
	float pad            = (float)ui::px(10);
	RLColor source_color = key_card_source_color(state, card_fill, source, t);
	ui::text_draw(
		font,
		source,
		card.x + card.width - pad - source_width,
		card.y + (float)ui::px(8),
		source_size,
		source_color
	);
	ui::text_draw_elided(
		font,
		commands::command_def(id).label,
		card.x + pad,
		card.y + (float)ui::px(5),
		(float)ui::tpx(19),
		card.width - pad * 2.0f - source_width - (float)ui::px(8),
		primary
	);
	ui::text_draw_elided(
		font,
		commands::command_description(id),
		card.x + pad,
		card.y + (float)ui::px(26),
		(float)ui::tpx(14),
		card.width - pad * 2.0f,
		secondary
	);

	Rect chip                = self.key_chip_rect(index, keymap);
	bool capturing           = self.capturing && (int)id == (int)self.capture_id;
	bool unbound             = !capturing && keymap != null && keymap.shortcut(id).len == 0;
	ui::ChipStyle chip_style = ui::chip_style();
	ui::rounded_rect(chip, chip_style.radius, chip_style.bg);
	if (chip_style.border_enabled)
	{
		ui::rounded_rect_lines(chip, chip_style.radius, 1.0f, chip_style.border);
	}
	RLColor chip_text = capturing
		? theme::ensure_contrast(t.panel_match, chip_style.bg, 4.5f)
		: (unbound ? theme::ensure_contrast(t.panel_dim, chip_style.bg, 4.5f) : chip_style.text);
	ui::text_draw(
		font,
		self.key_chip_text(id, keymap),
		chip.x + (float)ui::px(8),
		chip.y + (chip.height - (float)ui::tpx(15)) * 0.5f,
		(float)ui::tpx(15),
		chip_text
	);

	if (self.command_conflict(id))
	{
		String marker     = "conflict";
		float marker_size = (float)ui::tpx(12);
		float marker_w    = ui::measure_text(font, marker, marker_size);
		ui::text_draw(
			font,
			marker,
			card.x + card.width - pad - marker_w,
			card.y + (float)ui::px(50),
			marker_size,
			key_card_accent_color(card_fill, t)
		);
	}
}

fn void Panel.draw_key_grid(&self, RLFont font, keymap::Keymap* keymap, config::Config* config)
{
	Rect panel   = self.panel_rect();
	float top    = self.list_top();
	float limit  = self.list_limit();
	bool has_any = false;
	for (sz i = 0; i < self.rows.len(); i++)
	{
		if (self.rows[i].kind == RowKind.COMMAND)
		{
			has_any = true;
			break;
		}
	}
	if (!has_any)
	{
		ui::empty_state(
			font,
			{
				.x = panel.x + (float)ui::px(PADDING),
				.y = top,
				.width = panel.width - (float)ui::px(PADDING * 2),
				.height = limit - top,
			},
			self.key_empty_title(),
			self.key_empty_hint()
		);
		return;
	}

	RLVector2 mouse = input::mouse_position();
	bool mouse_down = input::mouse_button_down(rl::RLMouseButton.LEFT);
	int hover       = self.row_at(mouse);
	Theme* t        = theme::current();
	rl::begin_scissor_mode((int)panel.x, (int)top, (int)panel.width, (int)(limit - top));
	for (int i = 0; i < (int)self.rows.len(); i++)
	{
		Rect r  = self.key_rect(i);
		Row row = self.rows[i];
		if (r.y + r.height >= top && r.y <= limit)
		{
			if (row.kind == RowKind.HEADER)
			{
				draw_section_header(font, r, row.section, icons::IconKind.KEYBOARD, false);
			}
			else
			{
				bool selected = i == self.selected;
				bool hovered  = i == hover;
				if (row.kind == RowKind.ACTION)
				{
					ui::ControlState state = row_control_state(selected, hovered, mouse_down);
					RLColor fill           = key_card_fill(state);
					ui::ButtonStyle button = ui::button_style();
					ui::rounded_rect(r, ui::row_radius(), fill);
					if (selected)
					{
						ui::focus_ring(r);
					}
					else if (button.border_enabled)
					{
						ui::rounded_rect_lines(r, ui::row_radius(), 1.0f, button.border);
					}
					ui::text_draw(
						font,
						"Reset all keybindings in this scope",
						r.x + (float)ui::px(10),
						r.y + (float)ui::px(9),
						(float)ui::tpx(17),
						key_card_text_color(state, fill, t)
					);
				}
				else
				{
					self.draw_key_card(font, r, i, selected, hovered, mouse_down, keymap, config);
				}
			}
		}
		if (row.section_end)
		{
			float line_y = top + row.divider_y - self.scroll_px;
			if (line_y >= top && line_y <= limit) draw_section_divider(panel, line_y);
		}
	}
	rl::end_scissor_mode();
}