module yun;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::canvas;
import yun::card;
import yun::completion;
import yun::editor;
import yun::git;
import yun::hover;
import yun::icons;
import yun::imports;
import yun::lsp;
import yun::minimap;
import yun::mods;
import yun::problems;
import yun::render;
import yun::skin;
import yun::theme;
import yun::topbar;
import yun::ui;
import yun::update;
import yun::vim;

fn topbar::TopBarFrame topbar_frame_for_shell(Shell* s)
{
	topbar::TopBarFrame frame = {
		.has_project = s.project_open,
		.has_buffer = has_focused_buffer(&s.project),
		.zoom = s.canvas.camera.zoom,
		.font = s.font,
	};
	if (s.project_open)
	{
		frame.project_name = rl::get_file_name((ZString)s.project.root.ptr).str_view();
		frame.mode = "-- MOVE --";
		if (s.ui_mode == UiMode.EDIT)
		{
			if (editor::settings().vim_mode)
			{
				switch (s.project.vim_state.mode)
				{
					case vim::Mode.NORMAL:
						frame.mode = "-- NORMAL --";
					case vim::Mode.INSERT:
						frame.mode = "-- INSERT --";
					case vim::Mode.VISUAL:
						frame.mode = "-- VISUAL --";
					case vim::Mode.VISUAL_LINE:
						frame.mode = "-- VISUAL LINE --";
					case vim::Mode.REPLACE:
						frame.mode = "-- REPLACE --";
				}
			}
			else
			{
				frame.mode = "-- EDIT --";
			}
		}
		else if (s.ui_mode == UiMode.TOP_BAR)
		{
			frame.mode = "-- TOP BAR --";
		}
		else if (s.ui_mode == UiMode.CONSOLE)
		{
			frame.mode = "-- CONSOLE --";
		}
		else if (s.ui_mode == UiMode.SCM)
		{
			frame.mode = "-- SOURCE CONTROL --";
		}
		else if (s.ui_mode == UiMode.DIFF)
		{
			frame.mode = "-- DIFF --";
		}
		else if (s.ui_mode == UiMode.CONFLICT)
		{
			frame.mode = "-- CONFLICT --";
		}
		else if (s.ui_mode == UiMode.HISTORY)
		{
			frame.mode = "-- HISTORY --";
		}
		else if (s.project.grabbing)
		{
			frame.mode = "-- GRAB --";
		}
		if (s.project.current_folder != project::ROOT_FOLDER && s.project.current_folder < (int)s.project.folders.len())
		{
			String fp        = (String)s.project.folders[s.project.current_folder].path;
			String root_path = (String)s.project.root;
			if (fp.len > root_path.len + 1 && fp[0:root_path.len].compare_to(
				root_path
			) == 0 && (fp[root_path.len] == '/' || fp[root_path.len] == '\\'))
			{
				frame.folder = fp[root_path.len + 1..];
			}
			else
			{
				frame.folder = fp;
			}
		}
		if (s.project.selected_cluster >= 0 && s.project.selected_cluster < (int)s.project.folders.len())
		{
			String fp = (String)s.project.folders[s.project.selected_cluster].path;
			frame.selection = rl::get_file_name((ZString)fp.ptr).str_view();
		}
		else if (s.project.selected >= 0 && s.project.selected < (int)s.project.cards.len())
		{
			frame.selection = s.project.cards[s.project.selected].name;
		}
		else if (!s.project.has_explicit_empty_selection() && s.project.focused >= 0
			&& s.project.focused < (int)s.project.cards.len())
		{
			frame.selection = s.project.cards[s.project.focused].name;
		}
		if (frame.selection.len > 0 && frame.folder.len > 0 && frame.folder.compare_to(frame.selection) == 0)
		{
			frame.selection = "";
		}
	}
	int lsp_errors   = 0;
	int lsp_warnings = 0;
	int lsp_infos    = 0;
	int lsp_hints    = 0;
	lsp::lsp_diagnostic_counts(&lsp_errors, &lsp_warnings, &lsp_infos, &lsp_hints);
	frame.lsp_status = s.lsp.status_text();
	frame.errors = lsp_errors;
	frame.warnings = lsp_warnings;
	return frame;
}

<* Runs the single draw-block body and overlay draw order inline. *>
macro void @draw_frame(s)
{
	ui::prepare_workspace_text();
	icons::render_icon_cache_flush_pending();
	int icon_stamp = icons::workspace_icon_stamp();
	if (s.project.cards_revision != s.icon_prepare_revision || icon_stamp != s.icon_prepare_stamp)
	{
		icons::prepare_workspace_ui_icons();
		icons::prepare_folder_icons();
		for (sz card_index = 0; card_index < s.project.cards.len(); card_index++)
		{
			icons::prepare_file_icon_path((String)s.project.cards[card_index].path);
		}
		s.icon_prepare_revision = s.project.cards_revision;
		s.icon_prepare_stamp = icons::workspace_icon_stamp();
	}
	s.mods.prepare_draw();
	render::RenderError workspace_error;
	(void)render::render_workspace_begin(theme::current().window_bg, &workspace_error);
	bool focus_active             = s.project.focus_card >= 0;
	git::GitStatus* git_status    = s.git_state.has_status ? &s.git_state.status : null;
	editor::InlineGhostView ghost = ai_inline_ghost_view(&s.app, &s.project);
	if (focus_active)
	{
		Rect screen = {
			.x = 0.0f,
			.y = 0.0f,
			.width = (float)rl::get_screen_width(),
			.height = (float)rl::get_screen_height(),
		};
		skin::SurfaceId backdrop = skin::focus_backdrop_surface();
		render::render_workspace_rounded_rect(screen, 0.0f, theme::current().window_bg);
		if (skin::surface_ready(backdrop))
		{
			render::render_workspace_legacy_begin();
			(void)skin::draw_screen(backdrop, screen, 0.0f);
			render::render_workspace_legacy_end();
		}
	}
	else
	{
		s.canvas.draw();
	}
	double draw_t0 = rl::get_time();
	RenderCamera2D render_camera = {
		.offset = s.canvas.camera.offset,
		.target = s.canvas.camera.target,
		.rotation_radians = math::deg_to_rad(s.canvas.camera.rotation),
		.zoom = s.canvas.camera.zoom,
	};
	render::render_workspace_push_camera(render_camera);

	{
		if (focus_active)
		{
			s.project.draw_cards(
				s.canvas.camera,
				s.font,
				s.editor_font,
				s.metrics,
				&s.find_bar,
				&s.vim_cmd,
				s.project.focus_card,
				s.ui_mode == UiMode.EDIT,
				git_status,
				ghost
			);
		}
		else
		{
			s.project.draw_folders(s.canvas.camera);
			if (!imports::draw_on_top()) s.import_index.draw(&s.project, s.canvas.camera, s.font);
			s.project.draw_cards(
				s.canvas.camera,
				s.font,
				s.editor_font,
				s.metrics,
				&s.find_bar,
				&s.vim_cmd,
				-1,
				s.ui_mode == UiMode.EDIT,
				git_status,
				ghost
			);
			s.project.draw_folder_fronts(s.canvas.camera);
			s.import_index.draw_connected_card_rings(&s.project, s.canvas.camera);
			if (imports::draw_on_top())
			{
				s.import_index.draw(&s.project, s.canvas.camera, s.font);
			}
			else
			{
				s.import_index.draw_active_overlay(&s.project, s.canvas.camera, s.font);
			}
			s.project.draw_drop_target(s.canvas.camera);
		}
		s.project.draw_marquee(s.canvas.camera);
	}
	render::render_workspace_pop_transform();
	s.project.draw_drop_target_label(s.canvas.camera, s.font);
	if (!focus_active && s.ui_mode == UiMode.MOVE && s.canvas.camera_mode == canvas::CameraMode.FREE && !s.palette.open
		&& !s.settings_panel.open
		&& !s.browser.open
		&& !s.problems.open
		&& !s.search.open
		&& !s.symbols.open)
	{
		s.canvas.draw_crosshair();
	}
	if (focus_active)
	{
		minimap::draw_file(&s.project, s.metrics);
	}
	else
	{
		minimap::draw(&s.project, &s.canvas);
	}
	s.mods.draw(mods::ModOverlay.BELOW);
	double record_end = rl::get_time();
	s.draw_record_ms = (record_end - draw_t0) * 1000.0;
	render::render_workspace_end();
	double submit_end = rl::get_time();
	s.draw_submit_ms = (submit_end - record_end) * 1000.0;
	s.draw_ms += (submit_end - draw_t0) * 1000.0;
	if (s.frame_now < s.font_indicator_until)
	{
		@pool()
		{
			String label = string::format(tmem, "Font %d", (long)s.font_size);
			float width  = ui::measure_text(s.font, label, ui::type_title());
			Rect content = topbar::content_rect();
			Rect panel = {
				.x = content.x + content.width / 2.0f - (width + (float)ui::px(24)) / 2.0f,
				.y = content.y + (float)ui::px(16),
				.width = width + (float)ui::px(24),
				.height = (float)ui::px(30),
			};
			ui::panel(panel, theme::current().panel_bg_alt, theme::current().panel_border);
			ui::text_draw_ex(
				s.font,
				label.zstr_tcopy(),
				{ panel.x + (float)ui::px(12), panel.y + (float)ui::px(7) },
				ui::type_title(),
				0.0f,
				theme::current().panel_text
			);
		};
	}
	if (!s.problems.open && !s.palette.open && !s.opening && !s.settings_panel.open)
	{
		if (s.import_index.hover.valid)
		{
			s.import_index.draw_tooltip(&s.project, s.font);
		}
		else if (s.hover.diagnostic.len > 0)
		{
			problems::draw_tooltip(s.hover.diagnostic, s.hover.anchor, s.font);
		}
		else if (draw_signature_help(&s.project, &s.canvas, s.metrics, s.font))
		{
		}
		else if (s.hover.over && s.lsp.hover_is_valid())
		{
			hover::draw_hover(s.lsp.hover_message(), s.hover.anchor, s.font);
		}
	}
	if (completion::completion_is_open() && !s.problems.open && !s.palette.open && !s.definition_menu.open)
	{
		FileCard* completion_draw_card = s.project.focused_card();
		if (completion_draw_card && completion_draw_card.buffer)
		{
			completion::completion_draw(
				s.font,
				s.metrics,
				s.canvas.camera,
				completion_draw_card.buffer,
				completion_draw_card.rect,
				completion_draw_card.scroll,
				completion_draw_card.scroll_x,
				completion_draw_card.cursor,
				completion_draw_card.folds
			);
		}
	}
	@pool()
	{
		topbar::TopBarFrame frame = topbar_frame_for_shell(s);
		s.bar.draw(frame, s.ui_mode == UiMode.TOP_BAR, s.ai_panel.visible, s.explorer.open);
	};
	s.connections.draw(s.font, &s.project, &s.import_index, &s.symbols);
	s.explorer.draw(&s.app, s.font);
	s.console = s.console_manager.active_console();
	s.console_panel = s.console_manager.active_panel();
	s.app.console = s.console;
	s.app.console_panel = s.console_panel;
	s.console_panel.focused = s.ui_mode == UiMode.CONSOLE;
	@pool()
	{
		s.git_panel.draw(&s.git_state, &s.canvas, ui::type_body());
	};
	@pool()
	{
		s.console_panel.draw(&s.console_manager, s.console, s.font, s.editor_font, s.metrics);
	};
	ai_panel_draw(&s.app, s.font);
	update::notice_draw(&s.config, s.font);
	s.browser.draw(git_status);
	s.close_menu.draw();
	s.delete_menu.draw();
	s.reload_menu.draw();
	s.recovery_menu.draw();
	s.theme_menu.draw();
	s.profile_menu.draw();
	s.context_menu.draw();
	s.name_prompt.draw(s.font);
	s.palette.draw(s.project_open, has_focused_buffer(&s.project), &s.keymap, s.font);
	s.settings_panel.draw(s.font, s.project_open, &s.keymap, &s.config);
	s.problems.draw(s.font);
	s.search.draw(s.font);
	s.symbols.draw(s.font);
	s.definition_menu.draw();
	@pool()
	{
		s.history_view.draw(&s.git_state, &s.canvas);
	};
	@pool()
	{
		s.diff_view.draw(&s.canvas);
	};
	@pool()
	{
		s.conflict_view.draw(&s.canvas);
	};
	s.notifier.draw();
	if (s.mods.has_drawable(mods::ModOverlay.ABOVE))
	{
		(void)render::render_workspace_begin_no_clear(&workspace_error);
		s.mods.draw(mods::ModOverlay.ABOVE);
		render::render_workspace_end();
	}
	if (g_visual.active && g_visual.state == 80) visual_suite_component_states_draw(s.font);
	if (s.opening) draw_loading(s.open_job, s.font);
	@draw_diagnostics(s);
	ui::draw_tooltip(s.font);
	s.bar.finish_frame();
	if (s.matrix_dir.len > 0)
	{
		ui_matrix_tick(&s.app, &s.project);
	}
	else
	{
		visual_suite_tick(&s.app, &s.project);
	}
}