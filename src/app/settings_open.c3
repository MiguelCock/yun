module yun;

import raylib6::rl;
import std::math;
import yun::canvas;
import yun::config;
import yun::console;
import yun::keymap;
import yun::notify;
import yun::project;
import yun::settings;
import yun::theme;
import yun::ui;
import yun::workspace;

fn void set_project_title(project::Project* project)
{
	@pool()
	{
		String name  = rl::get_file_name((ZString)project.root.ptr).str_view();
		String title = string::format(tmem, "Yun - %s", name);
		rl::set_window_title(title.zstr_tcopy());
	};
}

fn void finish_open(
	project::Project* project,
	canvas::Canvas* canvas,
	config::Config* config,
	keymap::Keymap* keymap,
	notify::Notifier* notifier,
	console::ConsoleManager* console_manager
)
{
	config.load((String)project.root);
	apply_card_layout(project, config);
	set_console_settings(config);
	set_git_settings(config);
	ui::set_ui_scale((float)config.settings.get_float(settings::SettingId.APP_UI_SCALE));
	bool restored = workspace::load(project, canvas, console_manager);
	if (restored)
	{
		if (workspace::migrated())
		{
			project.layout();
			notifier.push("Workspace upgraded; canvas relaid out");
		}
		else
		{
			project.place_unrestored();
		}
		project.invalidate_bounds();
	}
	else
	{
		for (sz i = 0; i < project.folders.len(); i++)
		{
			project.folders[i].collapsed = true;
		}
		project.layout();
		if (config.settings.get_bool(settings::SettingId.CANVAS_FIT_ON_OPEN))
		{
			Rect bounds;
			if (project.content_bounds(&bounds))
			{
				float floor = (float)config.settings.get_float(settings::SettingId.CANVAS_FIT_MIN_ZOOM);
				canvas.fit_zoom_floor(bounds, rl::get_screen_width(), rl::get_screen_height(), floor);
			}
		}
	}
	set_project_title(project);
	keymap.build(config);
	push_config_warnings(config, notifier);
	push_keymap_warnings(keymap, notifier);
}

fn String open_phase_label(project::OpenPhase phase)
{
	switch (phase)
	{
		case project::OpenPhase.SCAN:
			return "Scanning folders";
		case project::OpenPhase.SORT:
			return "Sorting entries";
		case project::OpenPhase.BUILD_FOLDERS:
			return "Building folders";
		case project::OpenPhase.BUILD_CARDS:
			return "Building files";
		case project::OpenPhase.LAYOUT:
			return "Laying out";
		case project::OpenPhase.DONE:
			return "Done";
		case project::OpenPhase.FAILED:
			return "Failed";
	}
}

fn void draw_loading(project::OpenJob* job, RLFont font)
{
	int width  = rl::get_screen_width();
	int height = rl::get_screen_height();
	ui::modal_scrim({ .x = 0.0f, .y = 0.0f, .width = (float)width, .height = (float)height });

	Rect panel = {
		.x = (float)width / 2.0f - 180.0f,
		.y = (float)height / 2.0f - 50.0f,
		.width = 360.0f,
		.height = 100.0f,
	};
	ui::panel(panel, theme::current().loading_panel, theme::current().loading_border);

	@pool()
	{
		String name  = rl::get_file_name((ZString)job.root.ptr).str_view();
		String title = string::format(tmem, "Opening %s", name);
		String status = string::format(
			tmem,
			"%s - %d folders, %d entries",
			open_phase_label(job.phase),
			(long)job.scanned_dirs,
			(long)job.entries.len()
		);
		ui::text_draw_ex(
			font,
			title.zstr_tcopy(),
			{ panel.x + (float)ui::px(20), panel.y + (float)ui::px(20) },
			(float)ui::tpx(18),
			0.0f,
			theme::current().loading_title
		);
		ui::text_draw_ex(
			font,
			status.zstr_tcopy(),
			{ panel.x + (float)ui::px(20), panel.y + (float)ui::px(48) },
			(float)ui::tpx(14),
			0.0f,
			theme::current().loading_status
		);
		if (job.phase == project::OpenPhase.SCAN)
		{
			ui::text_draw_ex(
				font,
				"Esc to cancel",
				{ panel.x + (float)ui::px(20), panel.y + (float)ui::px(70) },
				(float)ui::tpx(14),
				0.0f,
				theme::current().loading_hint
			);
		}
	};
}

fn void push_config_warnings(config::Config* config, notify::Notifier* notifier)
{
	for (sz i = 0; i < config.warnings.len(); i++)
	{
		notifier.push(config.warnings[i]);
	}
}

fn void push_keymap_warnings(keymap::Keymap* keymap, notify::Notifier* notifier)
{
	for (sz i = 0; i < keymap.warnings.len(); i++)
	{
		notifier.push(keymap.warnings[i]);
	}
}