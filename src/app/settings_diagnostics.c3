module yun;

import raylib6::rl;
import std::io;
import std::io::file;
import std::os::env;
import yun::icons;
import yun::project;
import yun::render;
import yun::theme;
import yun::ui;

fn bool debug_ui_enabled()
{
	@pool()
	{
		String? value = env::get_var(tmem, "YUN_DEBUG_UI");
		if (catch err = value) return false;
		return value.len > 0 && value[0] != '0';
	};
}

fn void log_render_diagnostics(bool selftest)
{
	if (!selftest && !debug_ui_enabled()) return;
	render::RenderDeviceInfo info = render::render_device_info();
	String software               = info.software ? "yes" : "no";
	String fallback               = info.capabilities.prefers_fallback ? "yes" : "no";
	io::printfn(
		"yun render: backend=%s requested=%s name=\"%s\" api=\"%s\" software=%s caps=0x%x max_texture=%d max_targets=%d max_buffer=%d prefers_fallback=%s",
		render::render_backend_name(),
		render::render_requested_backend_name(),
		info.name,
		info.api_version,
		software,
		info.capabilities.mask,
		info.capabilities.max_texture_size,
		info.capabilities.max_render_targets,
		(int)info.capabilities.max_buffer_size,
		fallback
	);
}

fn void log_ui_diagnostics(project::Project* project)
{
	if (!debug_ui_enabled()) return;
	@pool()
	{
		int monitor = rl::get_current_monitor();
		float scale = rl::get_window_scale_dpi()[0];
		String cwd  = rl::get_working_directory().str_view();
		String exe  = rl::get_application_directory().str_view();

		String platform = "linux";
		$if env::WIN32:
			platform = "windows";
		$else
			$if env::DARWIN:
				platform = "macos";
			$endif
		$endif

		String exe_icons = string::format(tmem, "%sassets/icons", exe);
		String exe_font  = string::format(tmem, "%s%s", exe, FONT_PATH);
		io::printfn(
			"yun ui: platform=%s window=%dx%d screen=%dx%d render=%dx%d monitor=%d %dx%d phys=%dx%dmm dpi_scale=%.2f ui_scale=%.2f layout=%.2f font=%.2f",
			platform,
			rl::get_screen_width(),
			rl::get_screen_height(),
			rl::get_screen_width(),
			rl::get_screen_height(),
			rl::get_render_width(),
			rl::get_render_height(),
			monitor,
			rl::get_monitor_width(monitor),
			rl::get_monitor_height(monitor),
			rl::get_monitor_physical_width(monitor),
			rl::get_monitor_physical_height(monitor),
			(double)scale,
			(double)ui::scale(),
			(double)ui::layout_scale(),
			(double)ui::font_scale()
		);
		io::printfn(
			"yun ui: theme=%s ui_icons=%s file_icons=%s cwd_icons=%s exe_icons=%s cwd_font=%s exe_font=%s cards=%d cwd=\"%s\" exe=\"%s\"",
			theme::current_name(),
			icons::ui_icon_theme_name(),
			icons::file_icon_theme_current_name(),
			file::exists("assets/icons") ? "yes" : "no",
			file::exists(exe_icons) ? "yes" : "no",
			file::exists(FONT_PATH) ? "yes" : "no",
			file::exists(exe_font) ? "yes" : "no",
			(int)project.cards.len(),
			cwd,
			exe
		);
	};
}