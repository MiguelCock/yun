module yun::ui;

import raylib6::rl;
import std::math;
import yun::skin;
import yun::theme;

fn Rect rect_inset(Rect r, float horizontal, float vertical)
{
	float width  = r.width - horizontal * 2.0f;
	float height = r.height - vertical * 2.0f;
	return {
		.x = r.x + horizontal,
		.y = r.y + vertical,
		.width = width > 0.0f ? width : 0.0f,
		.height = height > 0.0f ? height : 0.0f,
	};
}

fn Rect rect_centered_in(Rect outer, float width, float height)
{
	return {
		.x = outer.x + (outer.width - width) * 0.5f,
		.y = outer.y + (outer.height - height) * 0.5f,
		.width = width,
		.height = height,
	};
}

struct ScrollList
{
	Rect bounds;
	float row_height;
	int row_count;
	int scroll;
}

fn int ScrollList.visible_rows(&self)
{
	if (self.row_height <= 0.0f || self.bounds.height <= 0.0f) return 0;
	int rows = (int)(self.bounds.height / self.row_height);
	return rows > 0 ? rows : 0;
}

fn int ScrollList.max_scroll(&self)
{
	int visible = self.visible_rows();
	if (visible <= 0) return 0;
	int extra = self.row_count - visible;
	return extra > 0 ? extra : 0;
}

fn void ScrollList.clamp(&self)
{
	int max = self.max_scroll();
	if (self.scroll < 0) self.scroll = 0;
	if (self.scroll > max) self.scroll = max;
}

fn void ScrollList.scroll_by(&self, int delta)
{
	self.scroll += delta;
	self.clamp();
}

fn void ScrollList.ensure_visible(&self, int row)
{
	if (self.visible_rows() <= 0 || row < 0 || row >= self.row_count)
	{
		self.clamp();
		return;
	}
	if (row < self.scroll) self.scroll = row;
	if (row >= self.scroll + self.visible_rows()) self.scroll = row - self.visible_rows() + 1;
	self.clamp();
}

fn bool ScrollList.row_visible(&self, int row)
{
	if (row < 0 || row >= self.row_count) return false;
	if (row < self.scroll) return false;
	return row < self.scroll + self.visible_rows();
}

fn Rect ScrollList.row_rect(&self, int row)
{
	return {
		.x = self.bounds.x,
		.y = self.bounds.y + (float)(row - self.scroll) * self.row_height,
		.width = self.bounds.width,
		.height = self.row_height,
	};
}

fn int ScrollList.row_at(&self, RLVector2 point)
{
	if (!pointer_in(self.bounds, point) || self.row_height <= 0.0f) return -1;
	float offset = point[1] - self.bounds.y;
	if (offset < 0.0f) return -1;
	int slot = (int)(offset / self.row_height);
	if (slot < 0 || slot >= self.visible_rows()) return -1;
	int row = self.scroll + slot;
	if (row < 0 || row >= self.row_count) return -1;
	return row;
}

fn bool ScrollList.handle_wheel(&self, RLVector2 point, float wheel, int lines_per_notch = 3)
{
	if (!pointer_in(self.bounds, point) || wheel == 0.0f) return false;
	int notches = (int)wheel;
	if (notches != 0) self.scroll_by(-notches * lines_per_notch);
	return true;
}

fn void ScrollList.draw_scrollbar(&self, Rect track)
{
	draw_scrollbar(
		track,
		(float)self.row_count * self.row_height,
		self.bounds.height,
		(float)self.scroll * self.row_height,
		false,
		theme::current().editor_scrollbar,
		theme::current().panel_dim,
		theme::current().panel_text
	);
}

struct PanelStyle
{
	RLColor fill;
	RLColor border;
	RLColor header_bg;
	RLColor header_text;
	RLColor separator;
	RLColor shadow;
	float radius;
	skin::SurfaceId surface;
	bool shadow_enabled;
	bool docked_bottom;
}

fn PanelStyle panel_style()
{
	Theme* t = theme::current();
	return {
		.fill = style_panel_fill(t.panel_bg),
		.border = style_chrome_border(t.panel_border),
		.header_bg = style_panel_header_fill(t.header_bg),
		.header_text = t.header_text,
		.separator = style_chrome_border(t.separator),
		.shadow = t.shadow,
		.radius = style_panel_radius(),
		.surface = skin::SurfaceId.PANEL,
		.shadow_enabled = false,
		.docked_bottom = false,
	};
}

fn PanelStyle panel_style_for(skin::SurfaceId surface)
{
	PanelStyle style = panel_style();
	style.surface = surface;
	return style;
}

fn PanelStyle modal_style()
{
	PanelStyle style = panel_style();
	style.shadow_enabled = true;
	if (skin::style_profile() == skin::StyleProfile.GLASS)
	{
		style.fill = theme::with_alpha(style.fill, 238);
		style.header_bg = theme::with_alpha(style.header_bg, 228);
	}
	return style;
}

fn void panel_shadow_styled(Rect r, float radius, RLColor shadow)
{
	int base_alpha = (int)shadow.a & 0xFF;
	for (int i = 3; i >= 1; i--)
	{
		float offset  = pxf((float)i);
		RLColor color = shadow;
		color[3] = (char)(base_alpha * i / 3);
		rounded_rect(
			{
				.x = r.x - offset,
				.y = r.y - offset,
				.width = r.width + offset * 2.0f,
				.height = r.height + offset * 2.0f,
			},
			radius,
			color
		);
	}
}

fn void panel_draw(Rect r, PanelStyle style)
{
	skin::StyleProfile profile = skin::style_profile();
	bool paper                 = profile == skin::StyleProfile.PAPER;
	bool glass                 = profile == skin::StyleProfile.GLASS;
	bool blueprint             = profile == skin::StyleProfile.BLUEPRINT;
	bool clay                  = profile == skin::StyleProfile.CLAY;
	bool terminal              = profile == skin::StyleProfile.TERMINAL;
	if (style.shadow_enabled || (!style.docked_bottom && (paper || glass || clay || terminal)))
	{
		RLColor shadow = style.shadow;
		int alpha      = ((int)shadow[3] & 0xFF) + (paper ? 35 : 20);
		if (alpha > 140) alpha = 140;
		shadow[3] = (char)alpha;
		panel_shadow_styled(r, style.radius, shadow);
	}
	if (style.docked_bottom)
	{
		surface_draw_top(r, style.fill, style.radius, style.surface);
		rl::draw_rectangle_rec(
			{ .x = r.x + style.radius, .y = r.y, .width = r.width - style.radius * 2.0f, .height = 1.0f },
			style.border
		);
		rl::draw_rectangle_rec(
			{ .x = r.x, .y = r.y + style.radius, .width = 1.0f, .height = r.height - style.radius },
			style.border
		);
		rl::draw_rectangle_rec(
			{ .x = r.x + r.width - 1.0f, .y = r.y + style.radius, .width = 1.0f, .height = r.height - style.radius },
			style.border
		);
		return;
	}
	surface_draw(r, style.fill, style.radius, style.surface);
	if (glass)
	{
		RLColor hi = theme::with_alpha(theme::current().editor_text, 70);
		rl::draw_rectangle_rec(
			{
				.x = r.x + style.radius + 1.0f,
				.y = r.y + 1.0f,
				.width = r.width - style.radius * 2.0f - 2.0f,
				.height = 1.0f,
			},
			hi
		);
	}
	rounded_rect_lines(r, style.radius, blueprint ? 1.5f : 1.0f, style.border);
	if (paper)
	{
		Rect inset = rect_inset(r, 5.0f, 5.0f);
		rounded_rect_lines(inset, math::max(0.0f, style.radius - 2.0f), 1.0f, theme::with_alpha(style.border, 90));
		rl::draw_rectangle_rec(
			{
				.x = r.x + style.radius + 2.0f,
				.y = r.y + 5.0f,
				.width = r.width - style.radius * 2.0f - 4.0f,
				.height = 1.0f
			},
			{ 232, 220, 196, 38 }
		);
	}
	if (clay)
	{
		rl::draw_rectangle_rec(
			{
				.x = r.x + style.radius + 4.0f,
				.y = r.y + 3.0f,
				.width = r.width - style.radius * 2.0f - 8.0f,
				.height = 2.0f
			},
			{ 255, 255, 255, 45 }
		);
		Rect inset = rect_inset(r, 4.0f, 4.0f);
		rounded_rect_lines(inset, math::max(0.0f, style.radius - 3.0f), 1.0f, { 255, 255, 255, 42 });
	}
	if (terminal)
	{
		RLColor line = { 74, 214, 118, 120 };
		Rect inset   = rect_inset(r, 4.0f, 4.0f);
		rounded_rect_lines(inset, 0.0f, 1.0f, line);
		rl::draw_rectangle_rec(
			{ .x = r.x + 8.0f, .y = r.y + 8.0f, .width = 10.0f, .height = 2.0f },
			{ 132, 248, 164, 255 }
		);
		rl::draw_rectangle_rec(
			{ .x = r.x + 8.0f, .y = r.y + 8.0f, .width = 2.0f, .height = 10.0f },
			{ 132, 248, 164, 255 }
		);
	}
	if (blueprint)
	{
		RLColor inner = theme::with_alpha(style.border, 120);
		Rect inset    = rect_inset(r, 3.0f, 3.0f);
		rounded_rect_lines(inset, 0.0f, 1.0f, inner);
		RLColor tick = theme::current().card_focus;
		float len    = pxf(10.0f);
		float off    = 7.0f;
		float thick  = 2.0f;
		rl::draw_rectangle_rec({ .x = r.x + off, .y = r.y + off, .width = len, .height = thick }, tick);
		rl::draw_rectangle_rec({ .x = r.x + off, .y = r.y + off, .width = thick, .height = len }, tick);
		rl::draw_rectangle_rec({ .x = r.x + r.width - off - len, .y = r.y + off, .width = len, .height = thick }, tick);
		rl::draw_rectangle_rec(
			{ .x = r.x + r.width - off - thick, .y = r.y + off, .width = thick, .height = len },
			tick
		);
		rl::draw_rectangle_rec(
			{ .x = r.x + off, .y = r.y + r.height - off - thick, .width = len, .height = thick },
			tick
		);
		rl::draw_rectangle_rec(
			{ .x = r.x + off, .y = r.y + r.height - off - len, .width = thick, .height = len },
			tick
		);
		rl::draw_rectangle_rec(
			{ .x = r.x + r.width - off - len, .y = r.y + r.height - off - thick, .width = len, .height = thick },
			tick
		);
		rl::draw_rectangle_rec(
			{ .x = r.x + r.width - off - thick, .y = r.y + r.height - off - len, .width = thick, .height = len },
			tick
		);
	}
}

fn Rect panel_header_rect(Rect panel, float header_height)
{
	float height = math::min(header_height, panel.height);
	if (height < 0.0f) height = 0.0f;
	return { .x = panel.x, .y = panel.y, .width = panel.width, .height = height };
}

fn Rect panel_body_rect(Rect panel, float header_height)
{
	float height = math::min(header_height, panel.height);
	if (height < 0.0f) height = 0.0f;
	return {
		.x = panel.x,
		.y = panel.y + height,
		.width = panel.width,
		.height = panel.height - height,
	};
}

fn void panel_header_surface(Rect header, PanelStyle style)
{
	if (header.height <= 0.0f || header.width <= 0.0f) return;
	surface_draw_top(header, style.header_bg, style.radius, skin::SurfaceId.PANEL_HEADER);
}

struct HeaderIconLayout
{
	Rect icon;
	Rect title;
}

fn HeaderIconLayout header_icon_layout(Rect header, float pad_x, float pad_y, float icon_size, float gap)
{
	Rect icon = {
		.x = header.x + pad_x,
		.y = header.y + pad_y,
		.width = icon_size,
		.height = icon_size,
	};
	float title_x = icon.x + icon_size + gap;
	Rect title = {
		.x = title_x,
		.y = header.y + pad_y,
		.width = math::max(0.0f, header.x + header.width - title_x - pad_x),
		.height = math::max(0.0f, header.height - pad_y * 2.0f),
	};
	return { .icon = icon, .title = title };
}

fn void panel_header_draw(RLFont font, Rect header, String title, float text_size, PanelStyle style)
{
	if (header.height <= 0.0f || header.width <= 0.0f) return;
	panel_header_surface(header, style);
	RLColor separator = style.separator;
	float sep_h       = skin::style_profile() == skin::StyleProfile.PAPER ? 2.0f : 1.0f;
	rl::draw_rectangle_rec(
		{ .x = header.x, .y = header.y + header.height - sep_h, .width = header.width, .height = sep_h },
		separator
	);
	float pad = pxf(10.0f);
	@pool()
	{
		String shown = elide_text(font, title, text_size, header.width - pad * 2.0f);
		if (shown.len > 0)
		{
			RLVector2 measured = rl::measure_text_ex(font, shown.zstr_tcopy(), text_size, 0.0f);
			rl::draw_text_ex(
				font,
				shown.zstr_tcopy(),
				{ header.x + pad, header.y + (header.height - measured[1]) * 0.5f },
				text_size,
				0.0f,
				style.header_text
			);
		}
	};
}

fn void modal_scrim(Rect screen)
{
	rl::draw_rectangle_rec(screen, theme::current().scrim);
}

fn void modal_panel(Rect r)
{
	panel_draw(r, modal_style());
}

fn Rect popover_place(Rect anchor, float width, float height, float screen_w, float screen_h, float gap, float margin)
{
	float x = anchor.x;
	if (x + width > screen_w - margin) x = anchor.x + anchor.width - width;
	float max_x = screen_w - margin - width;
	if (max_x < margin)
	{
		x = margin;
	}
	else
	{
		if (x < margin) x = margin;
		if (x > max_x) x = max_x;
	}
	float y = anchor.y + anchor.height + gap;
	if (y + height > screen_h - margin)
	{
		float above = anchor.y - gap - height;
		if (above >= margin)
		{
			y = above;
		}
		else
		{
			y = screen_h - margin - height;
			if (y < margin) y = margin;
		}
	}
	return { .x = x, .y = y, .width = width, .height = height };
}

fn void popover_draw(Rect r)
{
	PanelStyle style = modal_style();
	panel_draw(r, style);
}

fn Rect footer_rect(Rect panel, float footer_height)
{
	float height = math::min(footer_height, panel.height);
	if (height < 0.0f) height = 0.0f;
	return {
		.x = panel.x,
		.y = panel.y + panel.height - height,
		.width = panel.width,
		.height = height,
	};
}

fn void footer_draw(RLFont font, Rect footer, String hint, float text_size)
{
	if (footer.height <= 0.0f || footer.width <= 0.0f) return;
	RLColor separator = theme::current().separator;
	rl::draw_rectangle_rec({ .x = footer.x, .y = footer.y, .width = footer.width, .height = 1.0f }, separator);
	if (hint.len == 0) return;
	float pad = pxf(10.0f);
	@pool()
	{
		String shown = elide_text(font, hint, text_size, footer.width - pad * 2.0f);
		if (shown.len > 0)
		{
			RLVector2 measured = rl::measure_text_ex(font, shown.zstr_tcopy(), text_size, 0.0f);
			rl::draw_text_ex(
				font,
				shown.zstr_tcopy(),
				{ footer.x + pad, footer.y + (footer.height - measured[1]) * 0.5f },
				text_size,
				0.0f,
				theme::current().panel_dim
			);
		}
	};
}

fn Rect section_rect(Rect area, float height)
{
	float h = math::min(height, area.height);
	if (h < 0.0f) h = 0.0f;
	return { .x = area.x, .y = area.y, .width = area.width, .height = h };
}

fn void section_draw(RLFont font, Rect r, String label, int count, float text_size)
{
	float pad = pxf(10.0f);
	@pool()
	{
		float count_w      = 0.0f;
		String shown_count = "";
		if (count >= 0)
		{
			shown_count = string::format(tmem, "%d", (long)count);
			count_w = measure_text(font, shown_count, text_size);
		}
		float max_label      = r.width - pad * 2.0f - (count_w > 0.0f ? count_w + pxf(8.0f) : 0.0f);
		String shown         = elide_text(font, label, text_size, max_label);
		RLVector2 label_size = measure_text_size(font, shown, text_size);
		float text_h         = label_size[1] > 0.0f ? label_size[1] : text_size;
		float y              = r.y + (r.height - text_h) * 0.5f;
		if (shown.len > 0)
		{
			rl::draw_text_ex(font, shown.zstr_tcopy(), { r.x + pad, y }, text_size, 0.0f, theme::current().header_text);
		}
		if (shown_count.len > 0)
		{
			RLVector2 count_size = measure_text_size(font, shown_count, text_size);
			float count_y        = r.y + (r.height - count_size[1]) * 0.5f;
			rl::draw_text_ex(
				font,
				shown_count.zstr_tcopy(),
				{ r.x + r.width - pad - count_w, count_y },
				text_size,
				0.0f,
				theme::current().panel_dim
			);
		}
	};
}