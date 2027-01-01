module yun;

import raylib6::rl;
import std::io::file;
import std::math;
import std::os::env;
import yun::canvas;
import yun::config;
import yun::editor;
import yun::fonts;
import yun::settings;
import yun::ui;

fn RLFont finish_font(RLFont font)
{
	if (font.texture.id > 0) font.texture.set_filter(RLTextureFilter.POINT);
	return font;
}

fn RLFont load_bundled_font(int size)
{
	RLFont font = { };
	if (file::exists(FONT_PATH))
	{
		font = finish_font(ui::load_font_with_supported_glyphs(FONT_PATH, size));
		ui::register_workspace_text_font(font, FONT_PATH, false);
		return font;
	}
	@pool()
	{
		String exe    = rl::get_application_directory().str_view();
		String joined = string::format(tmem, "%s%s", exe, FONT_PATH);
		if (file::exists(joined)) font = finish_font(ui::load_font_with_supported_glyphs((ZString)joined.ptr, size));
	};
	if (font.texture.id == 0) font = finish_font(ui::load_font_with_supported_glyphs(FONT_PATH, size));
	ui::register_workspace_text_font(font, FONT_PATH, false);
	return font;
}

fn RLFont load_editor_font(fonts::Fonts* fonts, String family, int size)
{
	if (family.len > 0 && family.compare_to("JetBrains Mono") != 0)
	{
		String path = fonts.path_for(family);
		if (path.len > 0 && file::exists(path))
		{
			RLFont font = { };
			@pool()
			{
				font = finish_font(ui::load_font_with_supported_glyphs(path.zstr_tcopy(), size));
			};
			ui::register_workspace_text_font(font, path, false);
			return font;
		}
	}
	return load_bundled_font(size);
}

fn void reload_editor_font(
	fonts::Fonts* fonts,
	RLFont* font,
	int atlas_size,
	float draw_size,
	String family,
	editor::EditorMetrics* metrics
)
{
	ui::unregister_workspace_text_font(*font);
	rl::unload_font(*font);
	*font = load_editor_font(fonts, family, atlas_size);
	*metrics = editor::metrics_for_font(*font, draw_size);
	editor::set_font_size(draw_size);
}

fn void update_dpi(
	fonts::Fonts* fonts,
	config::Config* config,
	canvas::Canvas* canvas,
	RLFont* ui_font,
	RLFont* editor_font,
	int ui_size,
	int font_size,
	editor::EditorMetrics* metrics,
	bool* ready,
	float* last_font_scale,
	float* last_layout_scale
)
{
	int monitor    = rl::get_current_monitor();
	float os_scale = rl::get_window_scale_dpi()[0];
	if (os_scale < 1.0f) os_scale = 1.0f;

	float ppi   = 1.0f;
	int phys_mm = rl::get_monitor_physical_width(monitor);
	int mon_w   = rl::get_monitor_width(monitor);
	if (phys_mm > 0 && mon_w > 0)
	{
		float dpi = (float)mon_w / ((float)phys_mm / 25.4f);
		ppi = dpi / 96.0f;
	}
	if (ppi < 1.0f) ppi = 1.0f;
	if (ppi > 3.0f) ppi = 3.0f;

	int sw             = rl::get_screen_width();
	int rw             = rl::get_render_width();
	float render_scale = (sw > 0 && rw > sw) ? (float)rw / (float)sw : 1.0f;

	float layout_scale = render_scale > 1.0f ? 1.0f : os_scale;
	$if env::WIN32:
		// Prefer the OS DPI scale; physical monitor size often reports bogus EDID values.
	$else
		if (layout_scale <= 1.01f && ppi > 1.0f) layout_scale = math::min(ppi, 2.0f);
	$endif
	float font_scale = layout_scale * math::max(1.0f, render_scale);

	if (*ready && layout_scale == *last_layout_scale && font_scale == *last_font_scale) return;
	*ready = true;
	*last_font_scale = font_scale;
	*last_layout_scale = layout_scale;
	ui::set_dpi(font_scale, layout_scale);

	ui::configure_fonts(fonts, config.settings.get_string(settings::SettingId.APP_UI_FONT_FAMILY));
	ui::set_font(*ui_font, ui_size);

	float draw_size = (float)ui::draw_px(font_size);
	int atlas       = (int)math::round(draw_size * ui::render_scale());
	if (atlas < 1) atlas = 1;
	reload_editor_font(
		fonts,
		editor_font,
		atlas,
		draw_size,
		config.settings.get_string(settings::SettingId.EDITOR_FONT_FAMILY),
		metrics
	);

	apply_chrome_insets(canvas, null, false, 0.0f);
	canvas.camera.offset = { canvas.usable_offset_x(), canvas.usable_offset_y() };
}