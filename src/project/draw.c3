module yun::project;

import raylib6::rl;
import std::collections::list;
import std::math;
import yun::canvas;
import yun::card;
import yun::editor;
import yun::findbar;
import yun::git;
import yun::icons;
import yun::lsp;
import yun::markdown;
import yun::skin;
import yun::theme;
import yun::ui;

struct FolderLook
{
	skin::StyleProfile profile;
	skin::FolderStyle style;
	RLColor body;
	RLColor panel;
	RLColor inset;
	RLColor front;
	RLColor border;
	RLColor text;
	RLColor label;
	RLColor label_text;
	RLColor accent;
	RLColor shadow;
	float radius;
	float wall;
	bool tab;
	bool rails;
	bool lip;
	bool lid;
	bool paper;
	bool glass;
	bool clay;
	bool blueprint;
	bool terminal;
	bool minimal;
}

fn FolderLook folder_look(skin::StyleProfile profile, skin::FolderStyle style, Theme* t)
{
	FolderLook look = {
		.profile = profile,
		.style = style,
		.body = t.cluster_body,
		.panel = t.cluster_title,
		.inset = theme::mix(t.cluster_body, t.window_bg, 0.35f),
		.front = t.cluster_title,
		.border = t.cluster_border,
		.text = t.cluster_text,
		.label = t.cluster_title,
		.label_text = t.cluster_text,
		.accent = t.card_focus,
		.shadow = { 0, 0, 0, 60 },
		.radius = 6.0f,
		.wall = 10.0f,
		.tab = true,
		.rails = false,
		.lip = false,
		.lid = false,
		.paper = false,
		.glass = false,
		.clay = false,
		.blueprint = false,
		.terminal = false,
		.minimal = false,
	};
	if (profile == skin::StyleProfile.PAPER)
	{
		look.paper = true;
		look.radius = 3.0f;
		look.shadow = { 0, 0, 0, 95 };
		if (style == skin::FolderStyle.TRAY)
		{
			look.body = { 92, 68, 46, 255 };
			look.panel = { 118, 88, 56, 255 };
			look.inset = { 67, 49, 33, 255 };
			look.front = { 138, 103, 64, 255 };
			look.border = { 48, 34, 22, 255 };
			look.text = { 238, 222, 190, 255 };
			look.label = { 224, 204, 164, 255 };
			look.label_text = { 62, 44, 28, 255 };
			look.tab = false;
			look.rails = true;
			look.lip = true;
		}
		else if (style == skin::FolderStyle.BOX)
		{
			look.body = { 172, 132, 86, 255 };
			look.panel = { 154, 115, 71, 255 };
			look.inset = { 112, 83, 52, 255 };
			look.front = { 184, 143, 94, 255 };
			look.border = { 86, 61, 36, 255 };
			look.text = { 55, 40, 26, 255 };
			look.label = { 241, 231, 208, 255 };
			look.label_text = { 62, 45, 28, 255 };
			look.tab = false;
			look.lid = true;
			look.lip = true;
		}
		else
		{
			look.body = { 203, 174, 122, 255 };
			look.panel = { 186, 153, 100, 255 };
			look.inset = { 164, 132, 86, 255 };
			look.front = { 218, 190, 140, 255 };
			look.border = { 112, 83, 44, 255 };
			look.text = { 56, 41, 26, 255 };
			look.label = { 245, 238, 219, 255 };
			look.label_text = { 56, 41, 26, 255 };
			look.lip = true;
		}
		look.accent = { 174, 72, 48, 255 };
	}
	else if (profile == skin::StyleProfile.CLAY)
	{
		look.clay = true;
		look.radius = 22.0f;
		look.wall = 14.0f;
		look.shadow = { 8, 10, 18, 110 };
		look.body = { 214, 216, 228, 255 };
		look.panel = { 229, 231, 241, 255 };
		look.inset = { 188, 191, 207, 255 };
		look.front = { 224, 226, 237, 255 };
		look.border = { 255, 255, 255, 170 };
		look.text = { 52, 56, 70, 255 };
		look.label = { 238, 240, 248, 255 };
		look.label_text = { 52, 56, 70, 255 };
		look.accent = { 84, 114, 224, 255 };
		if (style == skin::FolderStyle.TRAY || style == skin::FolderStyle.BOX)
		{
			look.tab = false;
			look.rails = style == skin::FolderStyle.TRAY;
			look.lip = true;
			look.lid = style == skin::FolderStyle.BOX;
		}
	}
	else if (profile == skin::StyleProfile.GLASS)
	{
		look.glass = true;
		look.radius = 16.0f;
		look.shadow = { 0, 0, 0, 55 };
		look.body = { 110, 145, 220, 64 };
		look.panel = { 170, 200, 255, 80 };
		look.inset = { 100, 132, 210, 38 };
		look.front = { 160, 195, 255, 74 };
		look.border = { 214, 238, 255, 190 };
		look.text = { 236, 246, 255, 255 };
		look.label = { 190, 224, 255, 150 };
		look.label_text = { 18, 32, 58, 255 };
		look.accent = { 150, 214, 255, 255 };
		if (style == skin::FolderStyle.TRAY || style == skin::FolderStyle.BOX)
		{
			look.tab = false;
			look.rails = style == skin::FolderStyle.TRAY;
			look.lip = true;
			look.lid = style == skin::FolderStyle.BOX;
		}
	}
	else if (profile == skin::StyleProfile.BLUEPRINT)
	{
		look.blueprint = true;
		look.radius = 0.0f;
		look.shadow = { 0, 0, 0, 65 };
		look.body = { 14, 48, 98, 255 };
		look.panel = { 20, 68, 130, 255 };
		look.inset = { 10, 38, 80, 255 };
		look.front = { 23, 74, 138, 255 };
		look.border = { 142, 206, 255, 235 };
		look.text = { 230, 242, 255, 255 };
		look.label = { 20, 68, 130, 255 };
		look.label_text = { 230, 242, 255, 255 };
		look.accent = { 168, 220, 255, 255 };
		if (style == skin::FolderStyle.TRAY || style == skin::FolderStyle.BOX)
		{
			look.tab = false;
			look.rails = style == skin::FolderStyle.TRAY;
			look.lip = true;
			look.lid = style == skin::FolderStyle.BOX;
		}
	}
	else if (profile == skin::StyleProfile.TERMINAL)
	{
		look.terminal = true;
		look.radius = 0.0f;
		look.wall = 12.0f;
		look.shadow = { 0, 0, 0, 70 };
		look.body = { 10, 24, 15, 255 };
		look.panel = { 16, 38, 24, 255 };
		look.inset = { 6, 16, 10, 255 };
		look.front = { 18, 44, 28, 255 };
		look.border = { 74, 214, 118, 215 };
		look.text = { 132, 248, 164, 255 };
		look.label = { 12, 30, 19, 255 };
		look.label_text = { 132, 248, 164, 255 };
		look.accent = { 96, 244, 136, 255 };
		if (style == skin::FolderStyle.TRAY || style == skin::FolderStyle.BOX)
		{
			look.tab = false;
			look.rails = true;
			look.lip = true;
			look.lid = style == skin::FolderStyle.BOX;
		}
	}
	else
	{
		look.minimal = true;
		look.radius = 2.0f;
		look.shadow = { 0, 0, 0, 0 };
		look.body = t.cluster_body;
		look.panel = theme::mix(t.cluster_title, t.window_bg, 0.25f);
		look.inset = theme::mix(t.cluster_body, t.window_bg, 0.5f);
		look.front = t.cluster_title;
		look.border = t.cluster_border;
		look.text = t.card_text;
		look.label = t.card_focus;
		look.label_text = t.window_bg;
		look.accent = t.card_focus;
		if (style == skin::FolderStyle.TRAY || style == skin::FolderStyle.BOX)
		{
			look.tab = false;
			look.rails = style == skin::FolderStyle.TRAY;
			look.lip = true;
			look.lid = style == skin::FolderStyle.BOX;
		}
	}
	return look;
}

fn void draw_folder_kind_icon(skin::FolderStyle style, bool open, Rect box, RLColor color)
{
	if (style == skin::FolderStyle.TRAY)
	{
		float stroke = math::max(1.0f, box.width * 0.075f);
		rl::draw_rectangle_lines_ex(
			{ box.x + box.width * 0.10f, box.y + box.height * 0.24f, box.width * 0.80f, box.height * 0.58f },
			stroke,
			color
		);
		rl::draw_line_ex(
			{ box.x + box.width * 0.24f, box.y + box.height * 0.42f },
			{ box.x + box.width * 0.76f, box.y + box.height * 0.42f },
			stroke * 0.8f,
			color
		);
		rl::draw_line_ex(
			{ box.x + box.width * 0.14f, box.y + box.height * 0.74f },
			{ box.x + box.width * 0.86f, box.y + box.height * 0.74f },
			stroke,
			color
		);
		return;
	}
	if (style == skin::FolderStyle.BOX)
	{
		float stroke = math::max(1.0f, box.width * 0.075f);
		rl::draw_rectangle_lines_ex(
			{ box.x + box.width * 0.12f, box.y + box.height * 0.22f, box.width * 0.76f, box.height * 0.62f },
			stroke,
			color
		);
		rl::draw_line_ex(
			{ box.x + box.width * 0.12f, box.y + box.height * 0.40f },
			{ box.x + box.width * 0.88f, box.y + box.height * 0.40f },
			stroke,
			color
		);
		rl::draw_rectangle_lines_ex(
			{ box.x + box.width * 0.34f, box.y + box.height * 0.48f, box.width * 0.32f, box.height * 0.16f },
			stroke * 0.75f,
			color
		);
		return;
	}
	icons::draw_folder(open, box, color);
}

fn void Project.draw_cluster(&self, int index, float zoom)
{
	self.draw_cluster_at(index, self.cluster_visual_bounds(index), zoom);
}

fn void Project.draw_cluster_at(&self, int index, Rect bounds, float zoom)
{
	FolderCluster cluster = self.folders[index];
	Theme* t              = theme::current();
	FolderLook look       = folder_look(skin::style_profile(), skin::folder_style(), t);
	float title_h         = ui::pxf(CLUSTER_TITLE_HEIGHT);
	Rect title            = { .x = bounds.x, .y = bounds.y, .width = bounds.width, .height = title_h };
	float radius          = zoom > 0.0f ? look.radius / zoom : look.radius;
	bool image_selected   = (int)index == self.selected_cluster || (int)index == self.current_folder;
	bool images           = skin::show_image(
		image_selected
	) && (skin::has_image(skin::SurfaceId.FOLDER) || skin::has_image(skin::SurfaceId.FOLDER_TITLE));
	if (look.shadow.a != 0)
	{
		float off = zoom > 0.0f ? (float)ui::px(5) / zoom : (float)ui::px(5);
		ui::rounded_rect(
			{ .x = bounds.x + off, .y = bounds.y + off, .width = bounds.width, .height = bounds.height },
			radius,
			look.shadow
		);
	}
	if (cluster.collapsed)
	{
		Rect body = bounds;
		body.y = bounds.y + title.height * 0.42f;
		body.height = bounds.height - title.height * 0.42f;
		if (look.glass)
		{
			ui::rounded_rect(body, radius, look.inset);
			ui::rounded_rect_lines(body, radius, card::screen_thickness(1.2f, zoom), look.border);
		}
		else if (look.clay)
		{
			RLColor hi = { 255, 255, 255, 90 };
			ui::rounded_rect(body, radius, look.body);
			ui::rounded_rect_lines(
				{ body.x + 3.0f, body.y + 3.0f, body.width - 6.0f, body.height - 6.0f },
				radius * 0.8f,
				1.0f,
				hi
			);
		}
		else
		{
			ui::rounded_rect(body, radius, look.inset.a != 0 ? look.body : look.body);
			ui::rounded_rect_lines(
				body,
				radius,
				card::screen_thickness(look.blueprint ? 1.5f : 1.0f, zoom),
				look.border
			);
			if (look.paper)
			{
				RLColor lip = theme::with_alpha(look.border, 120);
				rl::draw_rectangle_rec(
					{
						.x = body.x + radius,
						.y = body.y + body.height * 0.50f,
						.width = body.width - radius * 2.0f,
						.height = 2.0f
					},
					lip
				);
			}
		}
		if (look.tab)
		{
			float tab_w = math::min(bounds.width - ui::pxf(18.0f), (float)ui::px(220));
			Rect tab    = { .x = bounds.x + 2.0f, .y = bounds.y, .width = tab_w, .height = title.height * 0.9f };
			ui::rounded_top(tab, radius, look.panel);
			ui::rounded_rect_lines(tab, radius, card::screen_thickness(1.0f, zoom), look.border);
		}
		else if (look.lid)
		{
			Rect lid = { .x = bounds.x, .y = bounds.y, .width = bounds.width, .height = title.height * 0.78f };
			ui::rounded_top(lid, radius, look.panel);
			ui::rounded_rect_lines(lid, radius, card::screen_thickness(1.0f, zoom), look.border);
			Rect tag = {
				.x = bounds.x + bounds.width * 0.50f - (float)ui::px(52),
				.y = bounds.y + (lid.height - ui::pxf(18.0f)) * 0.5f,
				.width = (float)ui::px(104),
				.height = ui::pxf(18.0f),
			};
			ui::rounded_rect(tag, math::min(radius, ui::pxf(3.0f)), look.label);
			ui::rounded_rect_lines(tag, math::min(radius, ui::pxf(3.0f)), 1.0f, look.border);
		}
		else if (look.rails)
		{
			Rect back = { .x = bounds.x, .y = bounds.y, .width = bounds.width, .height = title.height * 0.95f };
			ui::rounded_rect(back, radius, look.panel);
			ui::rounded_rect_lines(back, radius, card::screen_thickness(1.0f, zoom), look.border);
			Rect tag = {
				.x = bounds.x + (float)ui::px(12),
				.y = bounds.y + (back.height - ui::pxf(18.0f)) * 0.5f,
				.width = math::min(bounds.width - (float)ui::px(24), (float)ui::px(150)),
				.height = ui::pxf(18.0f),
			};
			ui::rounded_rect(tag, math::min(radius, ui::pxf(3.0f)), look.label);
			ui::rounded_rect_lines(tag, math::min(radius, ui::pxf(3.0f)), 1.0f, look.border);
		}
		if (look.paper)
		{
			float sheet_w = (float)ui::px(34);
			RLColor sheet = { 236, 226, 204, 210 };
			for (int s = 0; s < 3; s++)
			{
				Rect page = {
					.x = bounds.x + bounds.width - ui::pxf(22.0f) - (float)(s + 1) * sheet_w,
					.y = bounds.y + bounds.height - (float)ui::px(44) - (float)s * (float)ui::px(5),
					.width = sheet_w,
					.height = (float)ui::px(28),
				};
				ui::rounded_rect(page, math::min(radius, ui::pxf(2.0f)), sheet);
				ui::rounded_rect_lines(
					page,
					math::min(radius, ui::pxf(2.0f)),
					1.0f / (zoom > 0.0f ? zoom : 1.0f),
					look.border
				);
			}
		}
		if (look.glass)
		{
			RLColor hi = { 235, 248, 255, 110 };
			rl::draw_rectangle_rec(
				{
					.x = body.x + radius + 2.0f,
					.y = body.y + 2.0f,
					.width = body.width - radius * 2.0f - 4.0f,
					.height = 1.0f
				},
				hi
			);
		}
		if (look.terminal)
		{
			RLColor led = { 112, 246, 146, 255 };
			rl::draw_circle_v(
				{ bounds.x + bounds.width - ui::pxf(18.0f), bounds.y + (float)ui::px(16) },
				ui::pxf(3.5f) / (zoom > 0.0f ? zoom : 1.0f),
				led
			);
			for (int scan = 0; scan < 4; scan++)
			{
				float y = body.y + (float)ui::px(18 + scan * 18);
				if (y > bounds.y + bounds.height - (float)ui::px(26)) break;
				rl::draw_rectangle_rec(
					{
						.x = body.x + (float)ui::px(8),
						.y = y,
						.width = body.width - (float)ui::px(16),
						.height = 1.0f
					},
					theme::with_alpha(look.accent, 26)
				);
			}
		}
		if (look.blueprint)
		{
			Rect inset = {
				bounds.x + (float)ui::px(5),
				bounds.y + (float)ui::px(5),
				bounds.width - (float)ui::px(10),
				bounds.height - (float)ui::px(10)
			};
			ui::rounded_rect_lines(inset, 0.0f, 1.0f, theme::with_alpha(look.border, 130));
		}
		if (zoom >= CLUSTER_TEXT_MIN_ZOOM)
		{
			@pool()
			{
				String count = string::format(
					tmem,
					"%d %s",
					cluster.card_count,
					cluster.card_count == 1 ? "file" : "files"
				);
				rl::draw_text_ex(
					ui::font(),
					count.zstr_tcopy(),
					{ bounds.x + (float)ui::px(12), bounds.y + bounds.height - (float)ui::px(24) },
					(float)ui::tpx(13),
					0.0f,
					look.text
				);
			};
		}
		if (zoom < CLUSTER_TEXT_MIN_ZOOM) return;
		float icon_size = ui::pxf(18.0f);
		draw_folder_kind_icon(
			look.style,
			false,
			{
				.x = bounds.x + (float)ui::px(8),
				.y = bounds.y + (float)ui::px(8),
				.width = icon_size,
				.height = icon_size,
			},
			look.text
		);
		String name    = rl::get_file_name((ZString)cluster.path.ptr).str_view();
		float name_x   = bounds.x + (float)ui::px(10) + icon_size + (float)ui::px(4);
		float name_max = math::max(0.0f, bounds.x + bounds.width - name_x - (float)ui::px(26));
		if (look.tab && look.style != skin::FolderStyle.CLASSIC)
		{
			name_max = math::min(name_max, bounds.x + (float)ui::px(220) - name_x - (float)ui::px(8));
		}
		@pool()
		{
			String shown = ui::elide_text(ui::font(), name, (float)ui::tpx(18), name_max);
			if (shown.len > 0)
			{
				rl::draw_text_ex(
					ui::font(),
					shown.zstr_tcopy(),
					{ name_x, bounds.y + (float)ui::px(10) },
					(float)ui::tpx(18),
					0.0f,
					look.text
				);
			}
		};
		rl::draw_text_ex(
			ui::font(),
			"+",
			{ bounds.x + bounds.width - ui::pxf(22.0f), bounds.y + (float)ui::px(10) },
			(float)ui::tpx(18),
			0.0f,
			look.text
		);
		if ((int)index == self.selected_cluster)
		{
			ui::rounded_rect_lines(bounds, radius, card::screen_thickness(2.0f, zoom), look.accent);
		}
		return;
	}
	Rect body = bounds;
	if (look.tab)
	{
		float tab_w = math::min(bounds.width * 0.46f, (float)ui::px(230));
		if (tab_w < (float)ui::px(90)) tab_w = bounds.width - (float)ui::px(16);
		Rect tab = { .x = bounds.x + 2.0f, .y = bounds.y, .width = tab_w, .height = title.height * 0.86f };
		body.y = bounds.y + title.height * 0.42f;
		body.height = bounds.height - title.height * 0.42f;
		if (!look.glass && !look.clay && !look.blueprint && !look.terminal)
		{
			ui::rounded_rect(body, radius, look.body);
			if (look.paper)
			{
				ui::rounded_rect_lines(body, radius, card::screen_thickness(1.5f, zoom), look.border);
			}
		}
		else if (look.clay)
		{
			ui::rounded_rect({ body.x, body.y, body.width, body.height }, radius, look.body);
			ui::rounded_rect_lines(
				{ body.x + 2.0f, body.y + 2.0f, body.width - 4.0f, body.height - 4.0f },
				radius * 0.9f,
				1.0f,
				look.border
			);
		}
		else if (look.glass)
		{
			ui::rounded_rect(body, radius, look.body);
			ui::rounded_rect_lines(body, radius, card::screen_thickness(1.2f, zoom), look.border);
		}
		else
		{
			ui::rounded_rect(body, radius, look.body);
			ui::rounded_rect_lines(body, radius, card::screen_thickness(1.5f, zoom), look.border);
		}
		if (skin::show_image(
			image_selected
		)) skin::draw_world(skin::SurfaceId.FOLDER, bounds, zoom, ui::corner_radius());
		Rect well = {
			.x = bounds.x + ui::pxf(18.0f),
			.y = bounds.y + title.height + (float)ui::px(4),
			.width = bounds.width - (float)ui::px(36),
			.height = bounds.height - title.height - (float)ui::px(38),
		};
		if (well.width > 0.0f && well.height > 0.0f)
		{
			ui::rounded_rect(well, radius, look.inset);
			ui::rounded_rect_lines(well, radius, 1.0f, theme::with_alpha(look.border, look.paper ? 110 : 80));
		}
		ui::rounded_top(tab, radius, look.panel);
		ui::rounded_rect_lines(tab, radius, card::screen_thickness(1.4f, zoom), look.border);
		if (skin::show_image(
			image_selected
		)) skin::draw_world(skin::SurfaceId.FOLDER_TITLE, tab, zoom, ui::corner_radius());
		if (look.paper)
		{
			Rect sticker = {
				.x = tab.x + (float)ui::px(34),
				.y = tab.y + (float)ui::px(5),
				.width = math::min(tab.width - (float)ui::px(44), (float)ui::px(160)),
				.height = tab.height - (float)ui::px(10),
			};
			if (sticker.width > (float)ui::px(30))
			{
				ui::rounded_rect(sticker, math::min(radius, ui::pxf(2.0f)), look.label);
				ui::rounded_rect_lines(sticker, math::min(radius, ui::pxf(2.0f)), 1.0f, look.border);
			}
		}
	}
	else
	{
		body.y = bounds.y + title.height * 0.25f;
		body.height = bounds.height - title.height * 0.25f;
		if (look.rails)
		{
			Rect back = { .x = bounds.x, .y = bounds.y, .width = bounds.width, .height = title.height * 0.96f };
			ui::rounded_rect(back, radius, look.panel);
			ui::rounded_rect_lines(back, radius, card::screen_thickness(1.4f, zoom), look.border);
			Rect tag = {
				.x = bounds.x + (float)ui::px(12),
				.y = bounds.y + (back.height - (float)ui::px(20)) * 0.5f,
				.width = math::min(bounds.width - (float)ui::px(24), (float)ui::px(160)),
				.height = (float)ui::px(20),
			};
			ui::rounded_rect(tag, math::min(radius, ui::pxf(3.0f)), look.label);
			ui::rounded_rect_lines(tag, math::min(radius, ui::pxf(3.0f)), 1.0f, look.border);
			ui::rounded_rect(body, radius, look.inset);
			RLColor rail_fill = look.panel;
			float rail_w      = (float)ui::px(12);
			ui::rounded_rect(
				{
					.x = bounds.x + (float)ui::px(4),
					.y = bounds.y + title.height * 0.55f,
					.width = rail_w,
					.height = bounds.height - title.height * 0.55f - (float)ui::px(4)
				},
				math::min(radius, ui::pxf(3.0f)),
				rail_fill
			);
			ui::rounded_rect(
				{
					.x = bounds.x + bounds.width - (float)ui::px(4) - rail_w,
					.y = bounds.y + title.height * 0.55f,
					.width = rail_w,
					.height = bounds.height - title.height * 0.55f - (float)ui::px(4)
				},
				math::min(radius, ui::pxf(3.0f)),
				rail_fill
			);
		}
		else if (look.lid)
		{
			Rect lid = { .x = bounds.x, .y = bounds.y, .width = bounds.width, .height = title.height * 0.86f };
			ui::rounded_rect(body, radius, look.body);
			ui::rounded_rect_lines(body, radius, card::screen_thickness(1.4f, zoom), look.border);
			ui::rounded_top(lid, radius, look.panel);
			ui::rounded_rect_lines(lid, radius, card::screen_thickness(1.4f, zoom), look.border);
			Rect tag = {
				.x = bounds.x + bounds.width * 0.50f - (float)ui::px(60),
				.y = bounds.y + (lid.height - (float)ui::px(20)) * 0.5f,
				.width = (float)ui::px(120),
				.height = (float)ui::px(20),
			};
			ui::rounded_rect(tag, math::min(radius, ui::pxf(3.0f)), look.label);
			ui::rounded_rect_lines(tag, math::min(radius, ui::pxf(3.0f)), 1.0f, look.border);
		}
	}
	if (look.blueprint)
	{
		Rect inset = {
			bounds.x + (float)ui::px(4),
			bounds.y + (float)ui::px(4),
			bounds.width - (float)ui::px(8),
			bounds.height - (float)ui::px(8)
		};
		ui::rounded_rect_lines(inset, 0.0f, 1.0f, theme::with_alpha(look.border, 130));
		RLColor tick = look.accent;
		float len    = (float)ui::px(10);
		float thick  = 2.0f / (zoom > 0.0f ? zoom : 1.0f);
		rl::draw_rectangle_rec({ .x = bounds.x + 8.0f, .y = bounds.y + 8.0f, .width = len, .height = thick }, tick);
		rl::draw_rectangle_rec({ .x = bounds.x + 8.0f, .y = bounds.y + 8.0f, .width = thick, .height = len }, tick);
		rl::draw_rectangle_rec(
			{ .x = bounds.x + bounds.width - 8.0f - len, .y = bounds.y + 8.0f, .width = len, .height = thick },
			tick
		);
		rl::draw_rectangle_rec(
			{ .x = bounds.x + bounds.width - 8.0f - thick, .y = bounds.y + 8.0f, .width = thick, .height = len },
			tick
		);
	}
	if (look.clay)
	{
		RLColor hi  = { 255, 255, 255, 95 };
		float inset = 3.0f / (zoom > 0.0f ? zoom : 1.0f);
		ui::rounded_rect_lines(
			{ bounds.x + inset, bounds.y + inset, bounds.width - inset * 2.0f, bounds.height - inset * 2.0f },
			radius,
			card::screen_thickness(1.2f, zoom),
			hi
		);
	}
	if (look.glass)
	{
		RLColor hi = { 235, 248, 255, 115 };
		rl::draw_rectangle_rec(
			{ .x = bounds.x + 16.0f, .y = bounds.y + 2.0f, .width = bounds.width - 32.0f, .height = 1.0f },
			hi
		);
	}
	if (look.terminal)
	{
		RLColor led = look.accent;
		rl::draw_circle_v(
			{ bounds.x + bounds.width - ui::pxf(18.0f), bounds.y + ui::pxf(18.0f) },
			ui::pxf(3.5f) / (zoom > 0.0f ? zoom : 1.0f),
			led
		);
		for (int scan = 0; scan < 8; scan++)
		{
			float y = body.y + (float)ui::px(22 + scan * 26);
			if (y > bounds.y + bounds.height - (float)ui::px(30)) break;
			rl::draw_rectangle_rec(
				{
					.x = bounds.x + (float)ui::px(8),
					.y = y,
					.width = bounds.width - (float)ui::px(16),
					.height = 1.0f
				},
				theme::with_alpha(look.accent, 18)
			);
		}
	}
	if (zoom >= CLUSTER_TEXT_MIN_ZOOM)
	{
		float icon_size = ui::pxf(18.0f);
		float icon_y    = look.tab ? bounds.y + (float)ui::px(10) : bounds.y + (float)ui::px(10);
		draw_folder_kind_icon(
			look.style,
			true,
			{
				.x = bounds.x + (float)ui::px(10),
				.y = icon_y,
				.width = icon_size,
				.height = icon_size,
			},
			look.text
		);
		String name    = rl::get_file_name((ZString)cluster.path.ptr).str_view();
		float name_x   = bounds.x + (float)ui::px(12) + icon_size + (float)ui::px(4);
		float name_max = bounds.width - (name_x - bounds.x) - (float)ui::px(30);
		@pool()
		{
			String shown = ui::elide_text(ui::font(), name, (float)ui::tpx(18), name_max);
			if (shown.len > 0)
			{
				rl::draw_text_ex(
					ui::font(),
					shown.zstr_tcopy(),
					{ name_x, bounds.y + (float)ui::px(10) },
					(float)ui::tpx(18),
					0.0f,
					look.text
				);
			}
		};
		rl::draw_text_ex(
			ui::font(),
			"-",
			{ bounds.x + bounds.width - ui::pxf(22.0f), bounds.y + (float)ui::px(10) },
			(float)ui::tpx(18),
			0.0f,
			look.text
		);
		@pool()
		{
			String count = string::format(tmem, "%d", cluster.card_count);
			rl::draw_text_ex(
				ui::font(),
				count.zstr_tcopy(),
				{ bounds.x + bounds.width - (float)ui::px(46), bounds.y + (float)ui::px(12) },
				(float)ui::tpx(13),
				0.0f,
				look.label_text
			);
		};
	}
	if ((int)index == self.current_folder)
	{
		ui::rounded_rect_lines(bounds, radius, card::screen_thickness(1.0f, zoom), look.accent);
	}
	if ((int)index == self.selected_cluster)
	{
		float thickness = card::screen_thickness(self.grabbing ? 3.0f : 2.0f, zoom);
		ui::rounded_rect_lines(bounds, radius, thickness, look.accent);
	}
}

fn void Project.draw_folder_front_at(&self, int index, Rect bounds, float zoom)
{
	FolderCluster cluster = self.folders[index];
	if (cluster.collapsed) return;
	Theme* t        = theme::current();
	FolderLook look = folder_look(skin::style_profile(), skin::folder_style(), t);
	float radius    = zoom > 0.0f ? look.radius / zoom : look.radius;
	if (look.style == skin::FolderStyle.EXPLORER || (look.tab && look.lip))
	{
		float lip_h   = (float)ui::px(24);
		float left    = bounds.x + (float)ui::px(6);
		float right   = bounds.x + bounds.width - (float)ui::px(6);
		float top     = bounds.y + bounds.height - (float)ui::px(32);
		RLColor front = look.front;
		rl::draw_rectangle_rec(
			{ .x = left, .y = top + (float)ui::px(4), .width = right - left, .height = lip_h },
			front
		);
		rl::draw_triangle(
			{ left, top + (float)ui::px(4) },
			{ left + (right - left) * 0.18f, top },
			{ left, top },
			front
		);
		rl::draw_triangle(
			{ right, top + (float)ui::px(4) },
			{ right, top },
			{ right - (right - left) * 0.12f, top },
			front
		);
		RLColor edge = look.border;
		float thick  = 1.0f / (zoom > 0.0f ? zoom : 1.0f);
		rl::draw_line_ex({ left, top + (float)ui::px(4) }, { right, top + (float)ui::px(4) }, thick, edge);
		rl::draw_line_ex(
			{ left, top + (float)ui::px(4) + lip_h },
			{ right, top + (float)ui::px(4) + lip_h },
			thick,
			edge
		);
		if (look.paper)
		{
			rl::draw_line_ex(
				{ left + (float)ui::px(10), top + (float)ui::px(13) },
				{ right - (float)ui::px(10), top + (float)ui::px(13) },
				thick,
				theme::with_alpha(look.border, 90)
			);
		}
	}
	else if (look.rails)
	{
		float lip_h = ui::pxf(22.0f);
		float top   = bounds.y + bounds.height - (float)ui::px(28);
		float x0    = bounds.x + (float)ui::px(4);
		float w     = bounds.width - (float)ui::px(8);
		ui::rounded_rect(
			{ .x = x0, .y = top, .width = w, .height = lip_h },
			math::min(radius, ui::pxf(4.0f)),
			look.front
		);
		ui::rounded_rect_lines(
			{ .x = x0, .y = top, .width = w, .height = lip_h },
			math::min(radius, ui::pxf(4.0f)),
			card::screen_thickness(1.2f, zoom),
			look.border
		);
		if (!look.terminal)
		{
			Rect handle = {
				.x = bounds.x + bounds.width * 0.5f - (float)ui::px(30),
				.y = top + (float)ui::px(7),
				.width = (float)ui::px(60),
				.height = (float)ui::px(6),
			};
			ui::rounded_rect(handle, 3.0f, theme::with_alpha(look.border, 140));
		}
	}
	else if (look.lid)
	{
		float lip_h = (float)ui::px(24);
		float top   = bounds.y + bounds.height - (float)ui::px(30);
		float x0    = bounds.x + (float)ui::px(4);
		float w     = bounds.width - (float)ui::px(8);
		ui::rounded_rect(
			{ .x = x0, .y = top, .width = w, .height = lip_h },
			math::min(radius, ui::pxf(3.0f)),
			look.front
		);
		ui::rounded_rect_lines(
			{ .x = x0, .y = top, .width = w, .height = lip_h },
			math::min(radius, ui::pxf(3.0f)),
			card::screen_thickness(1.3f, zoom),
			look.border
		);
		Rect plate = {
			.x = bounds.x + bounds.width * 0.5f - (float)ui::px(42),
			.y = top + (float)ui::px(5),
			.width = (float)ui::px(84),
			.height = (float)ui::px(14),
		};
		ui::rounded_rect(plate, math::min(radius, ui::pxf(2.0f)), look.label);
		ui::rounded_rect_lines(plate, math::min(radius, ui::pxf(2.0f)), 1.0f, look.border);
	}
	if ((int)index == self.current_folder)
	{
		ui::rounded_rect_lines(bounds, radius, card::screen_thickness(1.0f, zoom), look.accent);
	}
	if ((int)index == self.selected_cluster)
	{
		float thickness = card::screen_thickness(self.grabbing ? 3.0f : 2.0f, zoom);
		ui::rounded_rect_lines(bounds, radius, thickness, look.accent);
	}
}

fn void Project.draw_folders(&self, RLCamera2D camera)
{
	Rect visible = expand_rect(visible_world_rect(camera), DRAW_CULL_MARGIN);
	@pool()
	{
		List{int} order;
		order.init(tmem);
		self.visible_folders_in_draw_order(&order);
		for (sz i = 0; i < order.len(); i++)
		{
			int folder = order[i];
			if (!rect_intersects(self.cluster_visual_bounds(folder), visible)) continue;
			self.draw_cluster(folder, camera.zoom);
		}
	};
}

fn void Project.draw_folder_fronts(&self, RLCamera2D camera)
{
	Rect visible = expand_rect(visible_world_rect(camera), DRAW_CULL_MARGIN);
	@pool()
	{
		List{int} order;
		order.init(tmem);
		self.visible_folders_in_draw_order(&order);
		for (sz i = 0; i < order.len(); i++)
		{
			int folder = order[i];
			if (!rect_intersects(self.cluster_visual_bounds(folder), visible)) continue;
			self.draw_folder_front_at(folder, self.cluster_visual_bounds(folder), camera.zoom);
		}
	};
}

fn void Project.draw_snap_guides(&self, RLCamera2D camera)
{
	if (!canvas::settings().snap_to_grid || alt_down()) return;
	if (!self.drag_card && !self.drag_cluster && !self.resizing && !self.grabbing) return;
	Rect r;
	if (self.resizing)
	{
		if (self.resize_card < 0 || self.resize_card >= (int)self.cards.len()) return;
		r = self.cards[self.resize_card].rect;
	}
	else if (self.drag_card)
	{
		if (self.drag_index < 0 || self.drag_index >= (int)self.cards.len()) return;
		r = self.cards[self.drag_index].rect;
	}
	else if (self.drag_cluster)
	{
		if (self.drag_cluster_index < 0 || self.drag_cluster_index >= (int)self.folders.len()) return;
		r = self.cluster_visual_bounds(self.drag_cluster_index);
	}
	else
	{
		r = self.selected_item_rect();
		if (r.width <= 0.0f) return;
	}
	Rect view       = visible_world_rect(camera);
	float thickness = card::screen_thickness(1.0f, camera.zoom);
	RLColor base    = theme::current().card_focus;
	RLColor guide   = { base[0], base[1], base[2], 150 };
	rl::draw_line_ex({ r.x, view.y }, { r.x, view.y + view.height }, thickness, guide);
	rl::draw_line_ex({ r.x + r.width, view.y }, { r.x + r.width, view.y + view.height }, thickness, guide);
	rl::draw_line_ex({ view.x, r.y }, { view.x + view.width, r.y }, thickness, guide);
	rl::draw_line_ex({ view.x, r.y + r.height }, { view.x + view.width, r.y + r.height }, thickness, guide);
}

fn void Project.draw_cards(
	&self,
	RLCamera2D camera,
	RLFont font,
	RLFont editor_font,
	EditorMetrics metrics,
	findbar::FindBar* find_bar,
	int only_card,
	bool editing,
	git::GitStatus* git_status
)
{
	double elapsed        = rl::get_time() - self.last_input_time;
	bool caret_on         = ui::caret_visible(elapsed, editor::settings().caret_blink_ms);
	Rect visible          = expand_rect(visible_world_rect(camera), DRAW_CULL_MARGIN);
	RLVector2 mouse_world = canvas::screen_to_world_camera(camera, rl::get_mouse_position());

	@pool()
	{
		List{int} draw_list;
		draw_list.init(tmem);
		if (only_card >= 0)
		{
			draw_list.push(only_card);
		}
		else
		{
			self.visible_cards(visible, &draw_list);
		}
		List{int} ordered;
		ordered.init(tmem);
		sz draw_count =  draw_list.len();
		int jump_card = -1;
		if (self.jump_path.len > 0)
		{
			if (rl::get_time() < self.jump_until)
			{
				jump_card = self.find_card(self.jump_path);
			}
			else
			{
				self.clear_jump();
			}
		}
		if (only_card < 0)
		{
			bool stack      = self.card_layout != CardLayout.GRID;
			bool focus_live = editing || self.focus_card >= 0;
			int[5] raised = {
				stack ? (self.grabbing ? self.selected : -1) : self.selected,
				focus_live ? self.focused : -1,
				self.drag_card ? self.drag_index : -1,
				self.resizing ? self.resize_card : -1,
				jump_card,
			};
			for (sz c = 0; c < draw_list.len(); c++)
			{
				int index = draw_list[c];
				bool skip = false;
				for (int r = 0; r < 5; r++)
				{
					if (raised[r] == index)
					{
						skip = true;
						break;
					}
				}
				if (!skip) ordered.push(index);
			}
			for (int r = 0; r < 5; r++)
			{
				int index = raised[r];
				if (index < 0) continue;
				bool duplicate = false;
				for (int p = 0; p < r; p++)
				{
					if (raised[p] == index)
					{
						duplicate = true;
						break;
					}
				}
				if (!duplicate) ordered.push(index);
			}
			draw_count = ordered.len();
		}
		List{int}* order = only_card < 0 ? &ordered : &draw_list;
		for (sz c = 0; c < draw_count; c++)
		{
			sz i = (sz)(*order)[c];
			if (only_card < 0 && !self.card_visible((int)i)) continue;
			FileCard* card      = &self.cards[i];
			bool stack          = self.card_layout != CardLayout.GRID;
			bool focus_live     = editing || self.focus_card >= 0;
			bool is_focused     = (int)i == self.focused && (!stack || focus_live);
			bool is_editing     = is_focused && editing;
			bool image_selected = is_focused || (int)i == self.selected || only_card >= 0;
			if (is_focused) editor::ensure_buffer(card, self.allocator);
			if (!rect_intersects(card.rect, visible)) continue;
			float on_screen_w = card.rect.width * camera.zoom;
			if (!is_focused && on_screen_w < CARD_MIN_DRAW_PX) continue;
			bool simple_lod = !is_focused && on_screen_w < CARD_LOD_MIN_PX;
			bool title_lod  = !is_focused && !simple_lod && on_screen_w < CARD_DETAIL_MIN_PX && (int)i != self.selected
				&& (int)i != self.hover_card;
			if (simple_lod)
			{
				card.draw_lod(camera.zoom);
			}
			else if (title_lod)
			{
				card.draw_lod_title(font, camera.zoom, image_selected);
			}
			else
			{
				card.draw(is_focused, image_selected, camera, mouse_world, self.focus_card >= 0, git_status);
			}
			if (!is_focused && (int)i == self.selected)
			{
				ui::rounded_rect_lines(
					card.effective_rect(),
					camera.zoom > 0.0f ? ui::corner_radius() / camera.zoom : ui::corner_radius(),
					card::screen_thickness(2.0f, camera.zoom),
					theme::current().card_focus
				);
			}
			else if (!is_focused && self.selected != (int)i && (int)i == self.hover_card)
			{
				RLColor base  = theme::current().card_focus;
				RLColor hover = { base[0], base[1], base[2], (char)140 };
				ui::rounded_rect_lines(
					card.effective_rect(),
					camera.zoom > 0.0f ? ui::corner_radius() / camera.zoom : ui::corner_radius(),
					card::screen_thickness(1.0f, camera.zoom),
					hover
				);
			}
			if (!card.open || simple_lod || title_lod) continue;

			if (card.preview && markdown::is_markdown_path((String)card.path))
			{
				editor::ensure_buffer(card, self.allocator);
				Rect area = editor::inner_rect(card.rect, metrics);
				if (skin::show_image(image_selected))
				{
					skin::draw_world(skin::SurfaceId.CARD_EDITOR, area, camera.zoom, 0.0f);
				}
				float max = 0.0f;
				if (card.buffer && card.view)
				{
					ui::style_apply_ink();
					max = markdown::view_draw(
						card.view,
						card.buffer,
						area,
						card.preview_scroll,
						camera,
						editor_font,
						metrics.font_size,
						metrics.char_width,
						metrics.line_height,
						card.highlight
					);
					if (card.preview_scroll > max) card.preview_scroll = max;
					editor::draw_scrollbar(
						area,
						area.height + max,
						card.preview_scroll,
						camera,
						theme::current().editor_scrollbar
					);
				}
				if (is_focused && self.focus_card < 0) card.draw_handles(camera, theme::current().editor_handle);
				continue;
			}

			if (!card.buffer)
			{
				Rect area = editor::inner_rect(card.rect, metrics);
				if (skin::show_image(image_selected))
				{
					skin::draw_world(skin::SurfaceId.CARD_EDITOR, area, camera.zoom, 0.0f);
				}
				editor::draw_placeholder(area, metrics, camera, ui::style_editor_placeholder());
				continue;
			}

			usz line_count = card.buffer.line_count();
			if (skin::show_image(image_selected))
			{
				skin::draw_world(
					skin::SurfaceId.CARD_EDITOR,
					editor::inner_rect(card.rect, metrics),
					camera.zoom,
					0.0f
				);
			}
			Rect gutter = editor::gutter_rect(card.rect, metrics, line_count);
			Rect text   = editor::text_rect(card.rect, metrics, line_count);
			ui::style_apply_ink();

			if (is_editing) editor::draw_current_line(
				card.buffer,
				text,
				card.scroll,
				metrics,
				camera,
				card.cursor,
				ui::style_editor_current_line()
			);
			lsp::InlayHint[] inlay_hints = lsp::lsp_inlay_hints_for((String)card.path);
			if (is_editing && editor::has_selection(card.selection_anchor, card.cursor))
			{
				usz sel_start = 0;
				usz sel_end   = 0;
				editor::selection_range(card.selection_anchor, card.cursor, &sel_start, &sel_end);
				editor::draw_selection(
					card.buffer,
					text,
					card.scroll,
					card.scroll_x,
					metrics,
					camera,
					sel_start,
					sel_end,
					inlay_hints,
					ui::style_editor_selection()
				);
			}
			if (is_editing && find_bar) find_bar.draw_matches(
				card.rect,
				card.buffer,
				card.scroll,
				card.scroll_x,
				metrics,
				camera,
				inlay_hints
			);
			editor::draw_gutter(
				card.buffer,
				gutter,
				card.scroll,
				metrics,
				camera,
				editor_font,
				metrics.font_size,
				ui::style_editor_gutter_text(),
				ui::style_editor_gutter_bg()
			);
			if (self.jump_path.len > 0 && self.jump_path.compare_to((String)card.path) == 0)
			{
				double now = rl::get_time();
				if (now < self.jump_until)
				{
					float fade = jump_fade_for(now, self.jump_until, self.jump_highlight_seconds, ui::reduced_motion());
					RLColor base = theme::current().card_focus;
					RLColor color = { base[0], base[1], base[2], (char)(fade * (float)JUMP_HIGHLIGHT_ALPHA) };
					editor::draw_line_highlight(text, self.jump_line, card.scroll, metrics, camera, color);
				}
			}
			editor::draw_text_highlighted(
				card.highlight,
				card.buffer,
				text,
				card.scroll,
				card.scroll_x,
				metrics,
				camera,
				editor_font,
				metrics.font_size,
				inlay_hints,
				ui::style_editor_text()
			);
			if (is_focused)
			{
				lsp::LspDiagnostic[] diags = lsp::lsp_diagnostics_for((String)card.path);
				if (diags.len > 0)
				{
					editor::draw_diagnostics(
						card.buffer,
						text,
						card.scroll,
						card.scroll_x,
						metrics,
						camera,
						inlay_hints,
						diags
					);
				}
			}
			if (is_editing && caret_on)
			{
				editor::draw_caret(
					card.buffer,
					text,
					card.scroll,
					card.scroll_x,
					metrics,
					camera,
					card.cursor,
					inlay_hints,
					ui::style_editor_caret()
				);
			}
			float content_height = (float)line_count * metrics.line_height + metrics.padding_y * 2.0f;
			editor::draw_scrollbar(text, content_height, card.scroll, camera, ui::style_editor_scrollbar());
			if (is_editing && find_bar) find_bar.draw(card.rect, metrics, font, null);
			if (is_focused && self.focus_card < 0) card.draw_handles(camera, theme::current().editor_handle);
		}
	};
	theme::set_ink_mode(theme::InkMode.NORMAL);
	self.draw_snap_guides(camera);
}