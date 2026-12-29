module yun::style;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::settings;
import yun::skin;
import yun::test_support;
import yun::theme;

fn void test_card_fold_geometry_and_bounds() @test
{
	Rect r               = { .x = 10.0f, .y = 20.0f, .width = 260.0f, .height = 200.0f };
	Rect title           = { .x = 10.0f, .y = 20.0f, .width = 260.0f, .height = 34.0f };
	CardFrame open_frame = { .rect = r, .title = title, .px = 1.0f, .zoom = 1.0f, .open = true };
	assert(!card_fold_for(&open_frame, 18.0f).active);
	assert(!card_fold(&open_frame).active);

	CardFrame closed = { .rect = r, .title = title, .px = 1.0f, .zoom = 1.0f, .open = false };
	CardFold fold    = card_fold_for(&closed, 18.0f);
	assert(fold.active);
	assert(math::is_approx(fold.size, 18.0f, 0.001f));
	assert(fold.ear.x >= r.x - 0.001f);
	assert(fold.ear.y >= title.y + title.height - 0.001f);
	assert(fold.ear.x + fold.ear.width <= r.x + r.width + 0.001f);
	assert(fold.ear.y + fold.ear.height <= r.y + r.height + 0.001f);
	assert(math::is_approx(fold.ear.width, fold.size, 0.001f));
	assert(math::is_approx(fold.ear.height, fold.size, 0.001f));

	CardFrame lod_like = {
		.rect = r,
		.title = title,
		.px = 1.0f,
		.zoom = 4.0f,
		.open = false,
		.focused = true,
		.selected = true,
		.hovered = true,
	};
	CardFold base_fold = card_fold(&closed);
	CardFold lod_fold  = card_fold(&lod_like);
	assert(base_fold.active && lod_fold.active);
	assert(math::is_approx(lod_fold.size, base_fold.size, 0.001f));
	assert(math::is_approx(lod_fold.ear.x, base_fold.ear.x, 0.001f));
	assert(math::is_approx(lod_fold.ear.y, base_fold.ear.y, 0.001f));

	CardFrame short_card = {
		.rect = { .x = 0.0f, .y = 0.0f, .width = 40.0f, .height = 35.0f },
		.title = { .x = 0.0f, .y = 0.0f, .width = 40.0f, .height = 34.0f },
		.px = 1.0f,
		.zoom = 1.0f,
		.open = false,
	};
	assert(!card_fold(&short_card).active);

	float[] widths  = { 4.0f, 40.0f, 100.0f, 400.0f };
	float[] heights = { 36.0f, 40.0f, 96.0f, 300.0f };
	float[] px_vals = { 1.0f, 2.0f };
	for (usz wi = 0; wi < widths.len; wi++)
	{
		for (usz hi = 0; hi < heights.len; hi++)
		{
			for (usz pi = 0; pi < px_vals.len; pi++)
			{
				float p         = px_vals[pi];
				float th        = math::min(heights[hi], 34.0f * p);
				Rect rr         = { .x = 5.0f, .y = 7.0f, .width = widths[wi], .height = heights[hi] * p };
				Rect tt         = { .x = rr.x, .y = rr.y, .width = rr.width, .height = th };
				CardFrame frame = { .rect = rr, .title = tt, .px = p, .zoom = 1.0f, .open = false };
				CardFold f      = card_fold_for(&frame, 18.0f);
				if (!f.active) continue;
				assert(f.size > 0.0f);
				assert(f.ear.x >= rr.x - 0.001f);
				assert(f.ear.y >= tt.y + tt.height - 0.001f);
				assert(f.ear.x + f.ear.width <= rr.x + rr.width + 0.001f);
				assert(f.ear.y + f.ear.height <= rr.y + rr.height + 0.001f);
			}
		}
	}
}

fn void test_all_styles_have_noticeable_shadows() @test
{
	@pool()
	{
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		String[2] themes = { "yun_dark", "yun_light" };
		for (usz t = 0; t < themes.len; t++)
		{
			assert(theme::set_by_name(themes[t]));
			bool light      = theme::base().light;
			int chord_alpha = light ? 100 : 180;
			for (usz i = 0; i < TEST_CARD_STYLES.len; i++)
			{
				skin::set_card_style(TEST_CARD_STYLES[i], settings::SettingLayer.PROJECT);
				begin_card_theme();
				CardLook look = card_look();
				assert(look.has_shadow);
				assert(look.shadow_offset >= 3.5f);
				assert(((int)look.shadow.a & 0xFF) >= chord_alpha);
				end_card_theme();
			}
			for (usz pi = 0; pi < TEST_PRESETS.len; pi++)
			{
				skin::set_preset(TEST_PRESETS[pi], settings::SettingLayer.PROJECT);
				sync_chrome();
				FolderLook look = folder_look();
				assert(((int)look.shadow.a & 0xFF) >= chord_alpha);
				assert(((int)theme::current().shadow.a & 0xFF) >= chord_alpha);
			}
		}
	};
}

fn void test_shadow_layers_only_extend_down_and_right() @test
{
	Rect[] rects = {
		{ .x = 10.0f, .y = 20.0f, .width = 120.0f, .height = 80.0f },
		{ .x = -40.0f, .y = -30.0f, .width = 4.0f, .height = 4.0f },
		{ .x = 0.0f, .y = 0.0f, .width = 640.0f, .height = 480.0f },
	};
	float[] offsets_true = { 0.5f, 1.0f, 2.0f, 4.0f, 8.0f };
	float[] spreads      = { 0.0f, 1.0f, 3.0f, 8.0f };
	for (usz ri = 0; ri < rects.len; ri++)
	{
		Rect r = rects[ri];
		for (usz oi = 0; oi < offsets_true.len; oi++)
		{
			float ox = offsets_true[oi];
			float oy = offsets_true[oi];
			for (usz si = 0; si < spreads.len; si++)
			{
				float spread = spreads[si] * 0.4f;
				for (int layer = 1; layer <= 3; layer++)
				{
					float expand    = spread * (float)(layer - 1) * 0.5f;
					Rect layer_rect = shadow_layer_rect(r, ox, oy, expand);
					assert(layer_rect.x >= r.x + ox - 0.001f);
					assert(layer_rect.y >= r.y + oy - 0.001f);
					assert(layer_rect.x >= r.x - 0.001f);
					assert(layer_rect.y >= r.y - 0.001f);
					assert(math::is_approx(layer_rect.width, r.width + expand, 0.001f));
					assert(math::is_approx(layer_rect.height, r.height + expand, 0.001f));
					Rect right  = shadow_right_strip(r, ox, oy, expand);
					Rect bottom = shadow_bottom_strip(r, ox, oy, expand);
					assert(right.x >= r.x + r.width - 0.001f);
					assert(right.y >= r.y + oy - 0.001f);
					assert(bottom.x >= r.x + ox - 0.001f);
					assert(bottom.y >= r.y + r.height - 0.001f);
					float min_x = math::min(right.x, bottom.x);
					float min_y = math::min(right.y, bottom.y);
					float max_x = math::max(right.x + right.width, bottom.x + bottom.width);
					float max_y = math::max(right.y + right.height, bottom.y + bottom.height);
					assert(math::is_approx(min_x, r.x + math::min(r.width, ox), 0.001f));
					assert(math::is_approx(min_y, r.y + math::min(r.height, oy), 0.001f));
					assert(min_x >= r.x - 0.001f && min_y >= r.y - 0.001f);
					assert(math::is_approx(max_x, layer_rect.x + layer_rect.width, 0.001f));
					assert(math::is_approx(max_y, layer_rect.y + layer_rect.height, 0.001f));
				}
			}
		}
	}
}
fn void test_shadow_world_px_stays_screen_constant_across_zoom() @test
{
	float[] zooms = { 0.05f, 0.1f, 0.35f, 0.65f, 1.0f, 2.0f, 4.0f };
	for (usz i = 0; i < zooms.len; i++)
	{
		float zoom     = zooms[i];
		float world_px = shadow_world_px(1.0f, zoom);
		assert(math::is_approx(world_px * zoom, 1.0f, 0.001f));
		float scaled = shadow_world_px(2.5f, zoom);
		assert(math::is_approx(scaled * zoom, 2.5f, 0.001f));
	}
	assert(math::is_approx(shadow_world_px(0.0f, 1.0f), 1.0f, 0.001f));
	assert(math::is_approx(shadow_world_px(2.0f, 0.0f), 2.0f, 0.001f));
}

fn void test_editor_placeholder_is_subtle_and_polar() @test
{
	@pool()
	{
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		String[2] themes = { "yun_dark", "yun_light" };
		for (usz ti = 0; ti < themes.len; ti++)
		{
			assert(theme::set_by_name(themes[ti]));
			bool light = theme::base().light;
			for (usz si = 0; si < TEST_CARD_STYLES.len; si++)
			{
				skin::set_card_style(TEST_CARD_STYLES[si], settings::SettingLayer.PROJECT);
				begin_card_theme();
				Theme* t          = theme::current();
				Theme* base       = theme::base();
				RLColor editor_bg = style_card_body_bg(base, t.card_body);
				float ratio       = theme::contrast(t.editor_placeholder, editor_bg);
				assert(ratio >= 1.35f && ratio <= 2.6f);
				float bg_l          = theme::luminance(editor_bg);
				float fg_l          = theme::luminance(t.editor_text);
				float placeholder_l = theme::luminance(t.editor_placeholder);
				assert(theme::contrast(
					t.editor_placeholder,
					editor_bg
				) < theme::contrast(t.editor_placeholder, t.editor_text));
				if (light)
				{
					assert(placeholder_l < bg_l && placeholder_l > fg_l);
				}
				else
				{
					assert(placeholder_l > bg_l && placeholder_l < fg_l);
				}
				end_card_theme();
			}
		}
	};
}
fn void test_card_border_screen_thickness_stable_at_far_zoom() @test
{
	CardFrame near_f  = { .px = 1.0f, .zoom = 1.0f, .focused = false };
	CardFrame far_f   = { .px = 1.0f, .zoom = 0.1f, .focused = false };
	CardFrame focus_f = { .px = 1.0f, .zoom = 0.1f, .focused = true };
	float near_w      = card_border_thickness(&near_f, 1.0f);
	float far_w       = card_border_thickness(&far_f, 1.0f);
	float focus_w     = card_border_thickness(&focus_f, 2.0f);
	assert(math::is_approx(near_w * near_f.zoom, 1.0f, 0.001f));
	assert(math::is_approx(far_w * far_f.zoom, 1.0f, 0.001f));
	assert(math::is_approx(focus_w * focus_f.zoom, 2.0f, 0.001f));
	assert(far_w > near_w * 9.0f);
}
fn void test_title_rule_screen_thickness_stable_at_far_zoom() @test
{
	CardFrame near_f = { .px = 1.0f, .zoom = 1.0f };
	CardFrame far_f  = { .px = 1.0f, .zoom = 0.1f };
	float near_w     = title_rule_thickness(&near_f, 2.0f);
	float far_w      = title_rule_thickness(&far_f, 2.0f);
	assert(math::is_approx(near_w * near_f.zoom, 2.0f, 0.001f));
	assert(math::is_approx(far_w * far_f.zoom, 2.0f, 0.001f));
	assert(far_w > near_w * 9.0f);
}