module yun;

import raylib6::rl;
import std::math;
import yun::card;
import yun::icons;
import yun::project;
import yun::theme;
import yun::ui;

fn void Explorer.draw(&self, App* app, RLFont font)
{
	if (!self.open) return;
	project::Project* project = app.project;
	ui::ScrollList list       = self.list_for(project);
	self.scroll = list.scroll;
	Rect panel           = self.panel_rect();
	ui::PanelStyle style = ui::panel_style();
	ui::panel_draw(panel, style);
	float scale = ui::scale();
	float ts    = ui::text_scale();
	Rect header = ui::panel_header_rect(panel, EXPLORER_HEADER_HEIGHT * scale);
	ui::panel_header_surface(header, style);
	icons::draw(
		icons::IconKind.EXPLORER,
		{
			.x = header.x + ui::pxf(10.0f),
			.y = header.y + (header.height - ui::pxf(16.0f)) * 0.5f,
			.width = ui::pxf(16.0f),
			.height = ui::pxf(16.0f)
		},
		theme::current().panel_header
	);
	@pool()
	{
		String title = string::format(tmem, "Explorer (%d)", (long)project.cards.len());
		ui::text_draw(
			font,
			title,
			header.x + ui::pxf(34.0f),
			header.y + (header.height - 14.0f * ts) * 0.5f,
			14.0f * ts,
			theme::current().panel_header
		);
	};
	ui::separator_h(
		{
			.x = header.x + 2.0f,
			.y = header.y + header.height - 1.0f,
			.width = header.width - 4.0f,
			.height = 1.0f,
		}
	);
	Rect list_area = list.bounds;
	if (list_area.width <= 0.0f || list_area.height <= 0.0f) return;
	if (self.rows.len() == 0)
	{
		ui::empty_state(font, list_area, "No files", "Open a project to browse folders and files");
		return;
	}
	int visible = list.visible_rows();
	rl::begin_scissor_mode((int)list_area.x, (int)list_area.y, (int)list_area.width, (int)list_area.height);
	Theme* t = theme::current();
	for (int slot = 0; slot < visible; slot++)
	{
		int row_index = list.scroll + slot;
		if (row_index >= (int)self.rows.len()) break;
		ExplorerRow row = self.rows[(sz)row_index];
		Rect row_rect   = list.row_rect(row_index);
		bool selected   = row_index == self.selected_row;
		bool hovered    = ui::interaction_is_hovered(explorer_row_widget(row_index));
		bool is_canvas  = row.kind == ExplorerRowKind.FILE
			&& (row.index == project.selected || row.index == project.focused);
		RLColor row_bg  = selected
			? t.panel_selected
			: (hovered ? t.control_hover : (is_canvas ? t.control_hover : (RLColor) { }));
		if (row_bg[3] != 0)
		{
			RLColor fill = row_bg;
			if (selected) fill = t.panel_selected;
			ui::row(row_rect, fill);
		}
		RLColor text_color = selected ? t.selection_text : t.panel_text;
		float base_x       = row_rect.x + ui::pxf(5.0f) + (float)row.depth * ui::pxf(EXPLORER_INDENT);
		float icon_size    = icons::icon_size(16);
		float row_mid_y    = row_rect.y + (row_rect.height - icon_size) * 0.5f;
		if (row.kind == ExplorerRowKind.FOLDER)
		{
			Rect chev = explorer_disclosure_rect(row_rect, row);
			if (row.has_children)
			{
				icons::draw(
					row.expanded ? icons::IconKind.CHEVRON_DOWN : icons::IconKind.CHEVRON_RIGHT,
					{
						.x = chev.x + ui::pxf(3.0f),
						.y = chev.y + ui::pxf(3.0f),
						.width = ui::pxf(10.0f),
						.height = ui::pxf(10.0f)
					},
					selected ? text_color : t.panel_dim
				);
			}
			Rect folder_icon = {
				.x = base_x + ui::pxf(18.0f),
				.y = row_mid_y,
				.width = icon_size,
				.height = icon_size
			};
			card::ColorTag tag = project.folders[(sz)row.index].color;
			RLColor icon_color = tag != card::ColorTag.NONE
				? theme::ensure_contrast(card::color_tag_color(tag), selected ? t.panel_selected : t.panel_bg, 2.5f)
				: (selected ? text_color : t.icon_tint);
			icons::draw_folder(row.expanded, folder_icon, icon_color);
			String name  = rl::get_file_name((ZString)project.folders[(sz)row.index].path.ptr).str_view();
			float text_x = base_x + ui::pxf(18.0f) + icon_size + ui::pxf(6.0f);
			float max_w  = list_area.x + list_area.width - ui::pxf(14.0f) - text_x;
			if (max_w > 0.0f)
			{
				String shown = ui::elide_text(font, name, 13.0f * ts, max_w);
				if (shown.len > 0) ui::text_draw(
					font,
					shown,
					text_x,
					row_rect.y + (row_rect.height - 13.0f * ts) * 0.5f,
					13.0f * ts,
					text_color
				);
			}
			if (tag != card::ColorTag.NONE)
			{
				RLColor dot_color = theme::ensure_contrast(
					card::color_tag_color(tag),
					selected ? t.panel_selected : t.panel_bg,
					2.0f
				);
				rl::draw_circle_v(
					{ list_area.x + list_area.width - ui::pxf(10.0f), row_rect.y + row_rect.height * 0.5f },
					ui::pxf(3.2f),
					dot_color
				);
			}
		}
		else
		{
			Rect file_icon = { .x = base_x + ui::pxf(18.0f), .y = row_mid_y, .width = icon_size, .height = icon_size };

			FileCard* fc       = &project.cards[(sz)row.index];
			card::ColorTag tag = fc.color;
			RLColor icon_color = tag != card::ColorTag.NONE
				? theme::ensure_contrast(card::color_tag_color(tag), selected ? t.panel_selected : t.panel_bg, 2.5f)
				: (selected ? text_color : t.icon_tint);
			(void)icons::draw_file((String)fc.path, file_icon, icon_color);
			float text_x = base_x + ui::pxf(18.0f) + icon_size + ui::pxf(6.0f);
			float max_w  = list_area.x + list_area.width - ui::pxf(14.0f) - text_x;
			if (max_w > 0.0f)
			{
				String shown = ui::elide_text(font, fc.name, 13.0f * ts, max_w);
				if (shown.len > 0) ui::text_draw(
					font,
					shown,
					text_x,
					row_rect.y + (row_rect.height - 13.0f * ts) * 0.5f,
					13.0f * ts,
					fc.missing ? t.panel_dim : text_color
				);
			}
			if (fc.dirty)
			{
				rl::draw_circle_v(
					{ list_area.x + list_area.width - ui::pxf(10.0f), row_rect.y + row_rect.height * 0.5f },
					ui::pxf(2.5f),
					theme::ensure_contrast(t.card_dirty, selected ? t.panel_selected : t.panel_bg, 2.0f)
				);
			}
			else if (tag != card::ColorTag.NONE)
			{
				RLColor dot_color = theme::ensure_contrast(
					card::color_tag_color(tag),
					selected ? t.panel_selected : t.panel_bg,
					2.0f
				);
				rl::draw_circle_v(
					{ list_area.x + list_area.width - ui::pxf(10.0f), row_rect.y + row_rect.height * 0.5f },
					ui::pxf(3.2f),
					dot_color
				);
			}
		}
	}
	rl::end_scissor_mode();
	if ((int)self.rows.len() > visible)
	{
		Rect track = {
			.x = list_area.x + list_area.width - ui::pxf(5.0f),
			.y = list_area.y,
			.width = ui::pxf(3.0f),
			.height = list_area.height,
		};
		list.draw_scrollbar(track);
	}
}