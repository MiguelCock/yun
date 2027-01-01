module yun::image_picker;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::icons;
import yun::theme;
import yun::ui;

fn void ImagePicker.draw_preview(&self, Rect panel, RLFont font)
{
	Rect area = preview_area(panel);
	float pad = (float)ui::px(10);
	Theme* t  = theme::current();
	ui::rounded_rect(area, ui::row_radius(), t.panel_bg_alt);
	Rect inner = {
		.x = area.x + pad,
		.y = area.y + pad,
		.width = area.width - pad * 2.0f,
		.height = area.height - pad * 2.0f,
	};
	switch (self.preview.kind)
	{
		case PreviewKind.EMPTY:
			ui::text_draw(font, "Select a file", inner.x, inner.y, ui::type_body(), t.panel_dim);
		case PreviewKind.PARENT:
			ui::text_draw(font, "..", inner.x, inner.y, ui::type_heading(), t.panel_text);
			ui::text_draw(font, "Parent folder", inner.x, inner.y + (float)ui::px(34), ui::type_small(), t.panel_dim);
		case PreviewKind.FOLDER:
			icons::draw_folder(
				false,
				{
					.x = inner.x,
					.y = inner.y,
					.width = (float)ui::px(42),
					.height = (float)ui::px(42),
				},
				t.icon_tint
			);
			ui::text_draw(
				font,
				file_name(self.preview.path),
				inner.x,
				inner.y + (float)ui::px(50),
				ui::type_label(),
				t.panel_text
			);
			ui::text_draw(font, "Folder", inner.x, inner.y + (float)ui::px(74), ui::type_small(), t.panel_dim);
		case PreviewKind.LOADING:
			ui::text_draw(font, "Loading preview…", inner.x, inner.y, ui::type_body(), t.panel_dim);
		case PreviewKind.FAILED:
			ui::text_draw(font, "No preview", inner.x, inner.y, ui::type_label(), t.panel_text);
			ui::text_draw(
				font,
				"Unsupported or unreadable image",
				inner.x,
				inner.y + (float)ui::px(24),
				ui::type_small(),
				t.panel_dim
			);
		case PreviewKind.IMAGE:
			Rect image_area = inner;
			image_area.height -= (float)ui::px(54);
			float square = (float)ui::px(16);
			RLColor dark = t.panel_bg;
			RLColor light = t.panel_bg_alt;
			for (float y = image_area.y; y < image_area.y + image_area.height; y += square)
			{
				for (float x = image_area.x; x < image_area.x + image_area.width; x += square)
				{
					bool alt = ((int)((x - image_area.x) / square) + (int)((y - image_area.y) / square)) % 2 == 1;
					rl::draw_rectangle(
						(int)x,
						(int)y,
						(int)math::min(square, image_area.x + image_area.width - x),
						(int)math::min(square, image_area.y + image_area.height - y),
						alt ? light : dark
					);
				}
			}
			Rect dest = contain_rect(self.preview.width, self.preview.height, image_area);
			float source_width = self.preview.texture.width > 0
				? (float)self.preview.texture.width
				: (float)self.preview.width;
			float source_height = self.preview.texture.height > 0
				? (float)self.preview.texture.height
				: (float)self.preview.height;
			rl::draw_texture_pro(
				self.preview.texture,
				{ 0.0f, 0.0f, source_width, source_height },
				dest,
				{ 0.0f, 0.0f },
				0.0f,
				rl::WHITE
			);
			float info_y = inner.y + inner.height - (float)ui::px(44);
			ui::text_draw(font, file_name(self.preview.path), inner.x, info_y, ui::type_label(), t.panel_text);
			@pool()
			{
				String size = string::format(tmem, "%dx%d", self.preview.width, self.preview.height);
				ui::text_draw(font, size, inner.x, info_y + (float)ui::px(18), ui::type_caption(), t.panel_dim);
			};
	}
}

fn void ImagePicker.draw(&self)
{
	if (!self.open) return;
	Rect panel           = self.panel_rect();
	RLFont font          = ui::font();
	ui::PanelStyle style = ui::modal_style();
	ui::panel_draw(panel, style);
	Rect header = ui::panel_header_rect(panel, (float)ui::px(HEADER_HEIGHT));
	@pool()
	{
		String title = self.dir.len > 0 ? self.dir : "Select an image";
		String shown = ui::elide_text(font, title, ui::type_label(), list_width(panel) - (float)ui::px(20));
		ui::panel_header_draw(font, header, shown, ui::type_label(), style);
	};

	int top      = (int)panel.y + ui::px(HEADER_HEIGHT) + ui::px(8);
	int last     = math::min(self.scroll + VISIBLE_ROWS, (int)self.entries.len());
	int row_h    = ui::px(ROW_HEIGHT);
	float rows_w = list_width(panel);
	if (self.entries.len() == 0)
	{
		ui::text_draw(
			font,
			"No images or folders here",
			panel.x + (float)ui::px(12),
			(float)top,
			ui::type_body(),
			theme::current().panel_dim
		);
	}
	bool mouse_down            = ui::interaction_pointer_down(rl::RLMouseButton.LEFT);
	Rect list                  = self.list_bounds(panel);
	ui::ListRowStyle row_style = ui::list_row_style();
	rl::begin_scissor_mode((int)list.x, (int)list.y, (int)list.width, (int)list.height);
	for (int i = self.scroll; i < last; i++)
	{
		int row_y = top + (i - self.scroll) * row_h;
		Rect row_rect = {
			.x = panel.x + (float)ui::px(4),
			.y = (float)(row_y - ui::px(2)),
			.width = rows_w - (float)ui::px(8),
			.height = (float)row_h,
		};
		bool hovered = ui::interaction_is_hovered(self.row_widget(i)) && i != self.selected;
		ui::ControlState row_state = ui::control_state_from(
			{
				.hovered = hovered,
				.pressed = hovered && mouse_down,
				.selected = i == self.selected,
			}
		);
		RLColor row_fill = ui::list_row_fill(row_state, row_style);
		if (row_fill[3] != 0) ui::row(row_rect, row_fill);
		Entry entry = self.entries[i];
		ui::ListRowLeadingLayout leading = ui::list_row_leading_layout(
			row_rect,
			(float)ui::px(6),
			(float)ui::px(4),
			icons::icon_size(ui::ICON_BODY),
			(float)ui::px(8),
			(float)ui::px(4),
			true
		);
		bool selected     = i == self.selected;
		RLColor icon_tint = selected ? row_style.text_selected : theme::current().icon_tint;
		bool has_icon     = entry.dir
			? icons::draw_folder(false, leading.leading, icon_tint)
			: icons::draw_file(entry.path, leading.leading, icon_tint);
		if (!has_icon)
		{
			leading = ui::list_row_leading_layout(
				row_rect,
				(float)ui::px(6),
				(float)ui::px(4),
				icons::icon_size(ui::ICON_BODY),
				(float)ui::px(8),
				(float)ui::px(4),
				false
			);
		}
		ui::text_draw(
			font,
			entry.parent ? ".." : file_name(entry.path),
			leading.label.x,
			ui::text_center_y(row_rect, ui::type_label()),
			ui::type_label(),
			ui::list_row_text_color(row_state, row_style)
		);
	}
	rl::end_scissor_mode();

	if (preview_visible(panel)) self.draw_preview(panel, font);
	ui::footer_draw(
		font,
		ui::footer_rect(panel, (float)ui::px(FOOTER_HEIGHT)),
		"Enter/double-click: select    Backspace/..: up    Esc: cancel",
		ui::type_small()
	);
}