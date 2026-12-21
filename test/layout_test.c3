module yun::project @test;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::settings;
import yun::skin;
import yun::style;
import yun::test_support;
import yun::theme;
import yun::ui;

const skin::FolderStyle[] FL_FOLDER_STYLES = {
	skin::FolderStyle.CLASSIC,
	skin::FolderStyle.EXPLORER,
	skin::FolderStyle.TRAY,
	skin::FolderStyle.BOX,
};

macro bool fl_rects_overlap(a, b)
{
	float eps = 0.001f;
	return a.x + a.width > b.x + eps && b.x + b.width > a.x + eps && a.y + a.height > b.y + eps
		&& b.y + b.height > a.y + eps;
}

macro void fl_assert_inside(inner, outer)
{
	float eps = 0.01f;
	assert(inner.width >= -eps && inner.height >= -eps);
	assert(inner.x >= outer.x - eps && inner.y >= outer.y - eps);
	assert(inner.x + inner.width <= outer.x + outer.width + eps);
	assert(inner.y + inner.height <= outer.y + outer.height + eps);
}

fn void test_folder_header_band_shapes()
{
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		skin::set_preset("paper", settings::SettingLayer.PROJECT);
		float[] zooms   = { 0.05f, 0.34f, 0.45f, 0.65f, 1.0f };
		float[] widths  = { 20.0f, 90.0f, 240.0f, 600.0f, 1000.0f };
		float[] heights = { 80.0f, 140.0f, 500.0f };
		float title_h   = ui::pxf(CLUSTER_TITLE_HEIGHT);
		for (usz si = 0; si < FL_FOLDER_STYLES.len; si++)
		{
			skin::set_folder_style(FL_FOLDER_STYLES[si], settings::SettingLayer.PROJECT);
			style::FolderLook look = style::folder_look();
			for (usz zi = 0; zi < zooms.len; zi++)
			{
				for (usz wi = 0; wi < widths.len; wi++)
				{
					for (usz hi = 0; hi < heights.len; hi++)
					{
						for (int c = 0; c < 2; c++)
						{
							bool collapsed = c == 1;
							Rect bounds    = { .x = 20.0f, .y = 30.0f, .width = widths[wi], .height = heights[hi] };
							Rect title = {
								.x = bounds.x,
								.y = bounds.y,
								.width = bounds.width,
								.height = title_h,
							};
							Rect band = folder_header_band(bounds, title, look, zooms[zi], collapsed);
							fl_assert_inside(band, bounds);
							if (look.tab)
							{
								assert(math::is_approx(band.x, bounds.x, 0.001f));
								assert(band.width <= bounds.width + 0.001f);
								assert(math::is_approx(band.height, title.height * 0.90f, 0.001f));
							}
							else if (look.lid)
							{
								assert(math::is_approx(band.width, bounds.width, 0.001f));
								assert(math::is_approx(band.height, title.height * 0.86f, 0.001f));
							}
							else if (look.rails)
							{
								assert(math::is_approx(band.width, bounds.width, 0.001f));
								assert(math::is_approx(band.height, title.height * 0.96f, 0.001f));
							}
						}
					}
				}
			}
		}
	};
}

fn void test_folder_header_layout_slots()
{
	float[] widths        = { 0.0f, 8.0f, 30.0f, 60.0f, 88.0f, 120.0f, 134.4f, 168.0f, 220.0f, 280.0f, 600.0f };
	float[] action_widths = { 0.0f, 18.0f, 28.0f };
	float[] count_widths  = { 0.0f, 7.0f, 14.0f, 25.0f, 40.0f };
	float icon_size       = 18.0f;
	float pad             = 10.0f;
	float gap             = 5.0f;
	for (usz wi = 0; wi < widths.len; wi++)
	{
		for (usz ai = 0; ai < action_widths.len; ai++)
		{
			for (usz ci = 0; ci < count_widths.len; ci++)
			{
				Rect band = { .x = 40.0f, .y = 10.0f, .width = widths[wi], .height = 34.0f };
				FolderHeaderLayout l = folder_header_layout(
					band,
					icon_size,
					pad,
					gap,
					action_widths[ai],
					count_widths[ci]
				);
				Rect[4] rects = { l.icon, l.label, l.count, l.action };
				bool[4] shown = { l.icon_visible, l.label_visible, l.count_visible, l.action_visible };
				for (int a = 0; a < 4; a++)
				{
					if (!shown[a]) continue;
					fl_assert_inside(rects[a], band);
					for (int b = a + 1; b < 4; b++)
					{
						if (shown[b]) assert(!fl_rects_overlap(rects[a], rects[b]));
					}
				}
				if (l.icon_visible && l.label_visible) assert(l.icon.x + l.icon.width <= l.label.x + 0.001f);
				if (l.label_visible && l.count_visible) assert(l.label.x + l.label.width <= l.count.x + 0.001f);
				if (l.count_visible && l.action_visible) assert(l.count.x + l.count.width <= l.action.x + 0.001f);
				if (l.label_visible && !l.count_visible && l.action_visible)
				{
					assert(l.label.x + l.label.width <= l.action.x + 0.001f);
				}
				if (widths[wi] >= 600.0f && action_widths[ai] == 18.0f && count_widths[ci] == 25.0f)
				{
					assert(l.icon_visible && l.label_visible && l.count_visible && l.action_visible);
					assert(l.label.width > 0.0f);
				}
				if (widths[wi] <= 60.0f)
				{
					assert(!l.count_visible);
				}
			}
		}
	}
	Rect narrow                     = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 34.0f };
	FolderHeaderLayout hidden_count = folder_header_layout(narrow, icon_size, pad, gap, 18.0f, 24.0f);
	assert(!hidden_count.count_visible);
	assert(hidden_count.label_visible && hidden_count.action_visible);
	Rect tab_band                = { .x = 0.0f, .y = 0.0f, .width = 134.4f, .height = 34.0f };
	FolderHeaderLayout count_100 = folder_header_layout(tab_band, icon_size, pad, gap, 28.0f, 25.0f);
	assert(count_100.icon_visible && count_100.label_visible && count_100.count_visible && count_100.action_visible);
	assert(count_100.label.width > 0.0f);
	Rect zero                = { .x = 0.0f, .y = 0.0f, .width = 0.0f, .height = 0.0f };
	FolderHeaderLayout empty = folder_header_layout(zero, icon_size, pad, gap, 18.0f, 24.0f);
	assert(!empty.icon_visible && !empty.label_visible && !empty.count_visible && !empty.action_visible);
}

fn void test_folder_count_text()
{
	@pool()
	{
		assert(folder_count_text(0).compare_to("0") == 0);
		assert(folder_count_text(1).compare_to("1") == 0);
		assert(folder_count_text(9).compare_to("9") == 0);
		assert(folder_count_text(99).compare_to("99") == 0);
		assert(folder_count_text(100).compare_to("100") == 0);
		assert(folder_count_text(1234).compare_to("1234") == 0);
		assert(folder_count_text(-3).compare_to("0") == 0);
	};
}

fn void test_folder_geometry_card_padding_and_front_layers()
{
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		skin::set_preset("paper", settings::SettingLayer.PROJECT);
		float[] zooms = { 0.05f, 0.34f, 0.45f, 0.65f, 1.0f };
		float pad     = ui::pxf(CLUSTER_PADDING);
		float title_h = ui::pxf(CLUSTER_TITLE_HEIGHT);
		for (usz si = 0; si < FL_FOLDER_STYLES.len; si++)
		{
			skin::set_folder_style(FL_FOLDER_STYLES[si], settings::SettingLayer.PROJECT);
			style::FolderLook look = style::folder_look();
			for (usz zi = 0; zi < zooms.len; zi++)
			{
				float zoom       = zooms[zi];
				Rect bounds      = { .x = 10.0f, .y = 20.0f, .width = 700.0f, .height = 500.0f };
				FolderGeometry g = folder_geometry(bounds, look, zoom, false);
				fl_assert_inside(g.body, bounds);
				fl_assert_inside(g.header, bounds);
				if (g.well_visible) fl_assert_inside(g.well, bounds);
				bool well_expected = look.style != skin::FolderStyle.CLASSIC;
				assert(g.well_visible == well_expected);
				Rect cards = {
					.x = bounds.x + pad,
					.y = bounds.y + title_h + pad,
					.width = bounds.width - pad * 2.0f,
					.height = bounds.height - title_h - pad * 2.0f,
				};
				assert(cards.x >= g.body.x && cards.x + cards.width <= g.body.x + g.body.width + 0.001f);
				assert(cards.y >= g.body.y && cards.y >= g.header.y + g.header.height - 0.001f);
				assert(cards.y + cards.height <= g.body.y + g.body.height + 0.001f);
				if (g.well_visible)
				{
					assert(cards.x >= g.well.x && cards.x + cards.width <= g.well.x + g.well.width + 0.001f);
					assert(cards.y >= g.well.y && cards.y + cards.height <= g.well.y + g.well.height + 0.001f);
				}
				if (g.front_visible)
				{
					fl_assert_inside(g.front, bounds);
					assert(g.front.y >= cards.y + cards.height - 0.001f);
				}
				if (g.plate_visible)
				{
					fl_assert_inside(g.plate, g.front);
				}
				if (g.handle_visible)
				{
					fl_assert_inside(g.handle, g.front);
				}
				Rect collapsed_bounds = { .x = 10.0f, .y = 20.0f, .width = 240.0f, .height = 140.0f };
				FolderGeometry cg     = folder_geometry(collapsed_bounds, look, zoom, true);
				fl_assert_inside(cg.body, collapsed_bounds);
				fl_assert_inside(cg.header, collapsed_bounds);
				if (cg.front_visible) fl_assert_inside(cg.front, collapsed_bounds);
				if (cg.plate_visible) fl_assert_inside(cg.plate, cg.front);
				if (cg.handle_visible) fl_assert_inside(cg.handle, cg.front);
			}
		}
	};
}

fn void test_folder_draw_visible_preserves_ring_owner()
{
	Rect visible = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f };
	Rect inside  = { .x = 10.0f, .y = 10.0f, .width = 20.0f, .height = 20.0f };
	Rect outside = { .x = 500.0f, .y = 500.0f, .width = 240.0f, .height = 140.0f };
	assert(folder_draw_visible(inside, visible, false));
	assert(!folder_draw_visible(outside, visible, false));
	assert(folder_draw_visible(outside, visible, true));
}
fn void test_folder_geometry_honors_corner_radius_setting()
{
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		skin::set_preset("paper", settings::SettingLayer.PROJECT);
		style::FolderLook look = style::folder_look();
		Rect bounds            = { .x = 0.0f, .y = 0.0f, .width = 400.0f, .height = 260.0f };
		ui::set_corner_radius(6.0f);
		assert(math::is_approx(folder_geometry(bounds, look, 1.0f, false).radius, look.radius, 0.001f));
		ui::set_corner_radius(10.0f);
		assert(math::is_approx(folder_geometry(bounds, look, 1.0f, false).radius, look.radius + 4.0f, 0.001f));
		ui::set_corner_radius(16.0f);
		assert(math::is_approx(folder_geometry(bounds, look, 1.0f, false).radius, look.radius + 10.0f, 0.001f));
		ui::set_ui_scale(2.0f);
		ui::set_dpi(1.0f, 1.0f);
		assert(math::is_approx(
			folder_geometry(bounds, look, 1.0f, false).radius,
			(look.radius + 10.0f) * 2.0f,
			0.001f
		));
		ui::set_ui_scale(1.0f);
		ui::set_dpi(1.0f, 1.0f);
		ui::set_corner_radius(0.0f);
		assert(folder_geometry(bounds, look, 1.0f, false).radius == 0.0f);
		ui::set_corner_radius(6.0f);
	};
}
fn void test_folder_shadow_shape_follows_geometry_silhouette() @test
{
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		String[4] presets = { "classic", "paper", "blueprint", "terminal" };
		float[4] zooms    = { 0.1f, 0.34f, 0.65f, 1.0f };
		Rect bounds       = { .x = 20.0f, .y = 30.0f, .width = 600.0f, .height = 400.0f };
		for (usz pi = 0; pi < presets.len; pi++)
		{
			skin::set_preset(presets[pi], settings::SettingLayer.PROJECT);
			for (usz si = 0; si < FL_FOLDER_STYLES.len; si++)
			{
				skin::set_folder_style(FL_FOLDER_STYLES[si], settings::SettingLayer.PROJECT);
				style::FolderLook look = style::folder_look();
				for (usz zi = 0; zi < zooms.len; zi++)
				{
					for (int ci = 0; ci < 2; ci++)
					{
						FolderGeometry g         = folder_geometry(bounds, look, zooms[zi], ci == 1);
						FolderShadowShape shadow = folder_shadow_shape(g, look);
						assert(shadow.has_body && shadow.has_header);
						assert(math::is_approx(shadow.body.x, g.body.x, 0.001f));
						assert(math::is_approx(shadow.body.y, g.body.y, 0.001f));
						assert(math::is_approx(shadow.body.width, g.body.width, 0.001f));
						assert(math::is_approx(shadow.body.height, g.body.height, 0.001f));
						assert(math::is_approx(shadow.header.x, g.header.x, 0.001f));
						assert(math::is_approx(shadow.header.y, g.header.y, 0.001f));
						assert(math::is_approx(shadow.header.width, g.header.width, 0.001f));
						assert(math::is_approx(shadow.header.height, g.header.height, 0.001f));
						fl_assert_inside(shadow.body, bounds);
						fl_assert_inside(shadow.header, bounds);
						assert(shadow.body.y >= bounds.y && shadow.header.y >= bounds.y);
						if (shadow.header.width < bounds.width - 0.001f)
						{
							Rect notch = {
								.x = shadow.header.x + shadow.header.width,
								.y = bounds.y,
								.width = bounds.x + bounds.width - (shadow.header.x + shadow.header.width),
								.height = shadow.body.y - bounds.y,
							};
							if (notch.width > 0.0f && notch.height > 0.0f)
							{
								assert(!fl_rects_overlap(shadow.body, notch));
								assert(!fl_rects_overlap(shadow.header, notch));
							}
						}
						RLColor inner = folder_inner_shadow_color(look.shadow);
						int base      = ((int)look.shadow[3]) & 0xFF;
						int shaded    = ((int)inner[3]) & 0xFF;
						assert(inner[0] == look.shadow[0] && inner[1] == look.shadow[1] && inner[2] == look.shadow[2]);
						assert(shaded <= base);
						if (base > 0) assert(shaded > 0 && shaded < base);
					}
				}
			}
		}
	};
}

fn void test_folder_surface_layers_stay_inside_geometry() @test
{
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		String[4] presets = { "classic", "paper", "blueprint", "terminal" };
		float[6] zooms    = { 0.05f, 0.1f, 0.34f, 0.65f, 1.0f, 2.0f };
		Rect[4] sizes = {
			{ .x = 20.0f, .y = 30.0f, .width = 600.0f, .height = 400.0f },
			{ .x = -40.0f, .y = 10.0f, .width = 240.0f, .height = 140.0f },
			{ .x = 10.0f, .y = 20.0f, .width = 20.0f, .height = 80.0f },
			{ .x = 6.0f, .y = 8.0f, .width = 800.0f, .height = 120.0f },
		};
		for (usz pi = 0; pi < presets.len; pi++)
		{
			skin::set_preset(presets[pi], settings::SettingLayer.PROJECT);
			for (usz si = 0; si < FL_FOLDER_STYLES.len; si++)
			{
				skin::set_folder_style(FL_FOLDER_STYLES[si], settings::SettingLayer.PROJECT);
				style::FolderLook look = style::folder_look();
				for (usz bi = 0; bi < sizes.len; bi++)
				{
					Rect bounds = sizes[bi];
					for (usz zi = 0; zi < zooms.len; zi++)
					{
						float zoom = zooms[zi];
						for (int ci = 0; ci < 2; ci++)
						{
							bool collapsed             = ci == 1;
							FolderGeometry g           = folder_geometry(bounds, look, zoom, collapsed);
							FolderSurfaceLayers layers = folder_surface_layers(g, look, zoom);
							fl_assert_inside(g.body, bounds);
							fl_assert_inside(g.header, bounds);
							fl_assert_inside(layers.body, bounds);
							fl_assert_inside(layers.title, bounds);
							assert(math::is_approx(layers.body.x, g.body.x, 0.001f));
							assert(math::is_approx(layers.body.y, g.body.y, 0.001f));
							assert(math::is_approx(layers.body.width, g.body.width, 0.001f));
							assert(math::is_approx(layers.body.height, g.body.height, 0.001f));
							assert(math::is_approx(layers.title.x, g.header.x, 0.001f));
							assert(math::is_approx(layers.title.y, bounds.y, 0.001f));
							assert(math::is_approx(layers.title.width, g.header.width, 0.001f));
							assert(math::is_approx(layers.title.height, g.header.height, 0.001f));
							assert(layers.body.y >= bounds.y);
							assert(layers.title.y >= bounds.y);
							assert(layers.body_radius >= 0.0f && layers.title_radius >= 0.0f);
							assert(layers.body_radius / zoom <= math::min(
								layers.body.width,
								layers.body.height
							) * 0.5f + 0.001f);
							assert(layers.title_radius / zoom <= math::min(
								layers.title.width * 0.5f,
								layers.title.height
							) + 0.001f);
							if (look.tab)
							{
								assert(math::is_approx(g.header.x, bounds.x, 0.001f));
							}
							else
							{
								assert(math::is_approx(g.header.width, bounds.width, 0.001f));
							}
							if (g.header.width < bounds.width - 0.001f)
							{
								Rect notch = {
									.x = g.header.x + g.header.width,
									.y = bounds.y,
									.width = bounds.x + bounds.width - (g.header.x + g.header.width),
									.height = g.body.y - bounds.y,
								};
								if (notch.width > 0.0f && notch.height > 0.0f)
								{
									assert(!fl_rects_overlap(layers.body, notch));
									assert(!fl_rects_overlap(layers.title, notch));
								}
							}
							if (g.well_visible) fl_assert_inside(g.well, g.body);
							if (g.front_visible) fl_assert_inside(g.front, bounds);
							if (g.plate_visible) fl_assert_inside(g.plate, g.front);
							if (g.handle_visible) fl_assert_inside(g.handle, g.front);
							FolderShadowShape shadow = folder_shadow_shape(g, look);
							if (shadow.has_body)
							{
								fl_assert_inside(shadow.body, bounds);
								assert(shadow.body.y >= bounds.y);
							}
							if (shadow.has_header)
							{
								fl_assert_inside(shadow.header, bounds);
								assert(shadow.header.y >= bounds.y);
							}
						}
					}
				}
			}
		}
	};
}

fn void test_folder_surface_layers_with_images() @test
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "folder-surface-layers");
		defer test_support::temp_dir_cleanup(&tmp);
		String folder_image = (String)tmp.write_small_png(tmem, "folder.png");
		String title_image  = (String)tmp.write_small_png(tmem, "folder_title.png");
		test_support::reset_ui();
		defer test_support::reset_ui();
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		skin::set_preset("paper", settings::SettingLayer.PROJECT);
		skin::set_surface_image(skin::SurfaceId.FOLDER, folder_image, settings::SettingLayer.PROJECT);
		skin::set_surface_image(skin::SurfaceId.FOLDER_TITLE, title_image, settings::SettingLayer.PROJECT);
		assert(skin::surface_ready(skin::SurfaceId.FOLDER));
		assert(skin::surface_ready(skin::SurfaceId.FOLDER_TITLE));
		assert(!skin::show_image(false));
		assert(skin::show_image(true));
		skin::set_image_scope(skin::ImageScope.ALL, settings::SettingLayer.PROJECT);
		assert(skin::show_image(false) && skin::show_image(true));
		float[2] zooms = { 0.1f, 0.65f };
		Rect bounds    = { .x = 24.0f, .y = 16.0f, .width = 520.0f, .height = 360.0f };
		for (usz si = 0; si < FL_FOLDER_STYLES.len; si++)
		{
			skin::set_folder_style(FL_FOLDER_STYLES[si], settings::SettingLayer.PROJECT);
			style::FolderLook look = style::folder_look();
			for (usz zi = 0; zi < zooms.len; zi++)
			{
				float zoom = zooms[zi];
				for (int ci = 0; ci < 2; ci++)
				{
					bool collapsed             = ci == 1;
					FolderGeometry g           = folder_geometry(bounds, look, zoom, collapsed);
					FolderSurfaceLayers layers = folder_surface_layers(g, look, zoom);
					fl_assert_inside(layers.body, bounds);
					fl_assert_inside(layers.title, bounds);
					assert(math::is_approx(layers.body.height, g.body.height, 0.001f));
					assert(layers.body.y >= bounds.y);
					assert(layers.body.y + layers.body.height <= bounds.y + bounds.height + 0.001f);
					assert(layers.title.y >= bounds.y);
					assert(layers.title.y + layers.title.height <= bounds.y + bounds.height + 0.001f);
					assert(layers.body_radius >= 0.0f && layers.title_radius >= 0.0f);
				}
			}
		}
	};
}