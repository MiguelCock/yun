module yun;

import raylib6::rl;
import yun::accessibility;
import yun::completion;
import yun::editor;
import yun::icons;
import yun::imports;
import yun::input;
import yun::lsp;
import yun::project;
import yun::render;
import yun::settings;
import yun::skin;
import yun::ui;

fn int main(String[] args)
{
	Shell s = { };
	if (!cli_preparse(args, &s)) return 1;
	int smoke_exit = render_smoke_main(args);
	if (smoke_exit >= 0) return smoke_exit;
	if (!render_startup(args)) return 1;
	RLConfigFlag window_flags = (RLConfigFlag)(rl::RLConfigFlag.WINDOW_RESIZABLE | rl::RLConfigFlag.VSYNC_HINT
		| rl::RLConfigFlag.WINDOW_HIGHDPI);
	if (s.visual_window) window_flags = (RLConfigFlag)rl::RLConfigFlag.VSYNC_HINT;
	if (s.benchmark_uncapped) window_flags = (RLConfigFlag)rl::RLConfigFlag.WINDOW_RESIZABLE;
	rl::set_config_flags(window_flags);
	rl::init_window(VISUAL_WINDOW_WIDTH, VISUAL_WINDOW_HEIGHT, "Yun");
	defer rl::close_window();
	defer ui::clear_font_cache();
	defer ui::clear_workspace_text_fonts();
	defer render::render_shutdown();
	rl::set_target_fps(s.benchmark_uncapped ? 0 : 60);
	rl::set_exit_key(rl::RLKeyboardKey.NONE);

	s.font = load_bundled_font(16);
	defer rl::unload_font(s.font);
	ui::set_font(s.font, 16);

	s.ui_size = 16;
	s.dpi_ready = false;
	s.dpi_font_scale = 1.0f;
	s.dpi_layout_scale = 1.0f;
	s.font_size = editor::FONT_SIZE_DEFAULT;
	s.editor_font = load_bundled_font(s.font_size);
	s.metrics = editor::metrics_for_font(s.editor_font, (float)s.font_size);
	editor::set_font_size((float)s.font_size);

	s.canvas.init();
	apply_chrome_insets(&s.canvas, null, false, 0.0f);

	s.project.init(mem);
	s.project.set_editor_metrics(s.metrics);

	s.notifier.init(mem);

	skin::init(mem);
	defer skin::shutdown();

	s.config.init(mem);
	s.update_check.init(mem);
	s.ai.init(mem);
	s.ai_panel.init(mem);
	s.ai_inline.init(mem);

	s.mods.init(
		mem,
		{
			.project = &s.project,
			.notifier = &s.notifier,
			.config = &s.config,
			.project_open = null,
		}
	);

	s.lsp.init(mem, &s.config);
	lsp::lsp_set_active(&s.lsp);
	completion::completion_init(mem);
	s.import_index.init(mem);

	s.browser.init(mem);

	s.context_menu.init(mem);

	s.reload_menu.init(mem);

	s.recovery_menu.init(mem);

	s.theme_menu.init(mem);

	s.profile_menu.init(mem);

	s.close_menu.init(mem);

	s.delete_menu.init(mem);

	s.name_prompt.init();
	s.vim_cmd.init(mem);

	s.bar.init();

	s.palette.init(mem);

	s.find_bar.init(mem);

	s.problems.init(mem);

	s.connections.init(mem);

	s.explorer.init(mem);

	s.settings_panel.init(mem);

	s.search.init(mem);

	s.symbols.init(mem);

	s.console_manager.init(mem);
	defer s.console_manager.destroy();

	s.git_state.init(mem);
	defer s.git_state.destroy();

	s.git_panel.init(mem);
	defer s.git_panel.destroy();

	s.diff_view.init(mem);
	defer s.diff_view.destroy();

	s.conflict_view.init(mem);
	defer s.conflict_view.destroy();

	s.history_view.init(mem);
	defer s.history_view.destroy();
	s.console = s.console_manager.active_console();
	s.console_panel = s.console_manager.active_panel();

	s.keymap.init(mem);

	s.fonts.init(mem);
	accessibility::accessibility_bridge_init();
	defer accessibility::accessibility_bridge_shutdown();
	ui::configure_fonts(&s.fonts, "JetBrains Mono");

	icons::init(mem);
	settings::set_font_options(s.fonts.labels());

	s.pending_kind = 0;
	s.pending_parent = project::ROOT_FOLDER;
	s.pending_rename_offset = 0;
	s.pending_world = { 0.0f, 0.0f };

	s.definition_menu.init(mem);
	s.pending_definitions.init(mem);
	s.pending_actions.init(mem);
	s.definition_menu_kind = 0;

	// Teardown: registered here so LIFO order is exactly the reverse of this list.
	defer rl::unload_font(s.editor_font);
	defer s.config.destroy();
	defer s.update_check.destroy();
	defer s.ai.destroy();
	defer s.ai_panel.destroy();
	defer s.ai_inline.destroy();
	defer s.keymap.destroy();
	defer s.settings_panel.destroy();
	defer icons::shutdown();
	defer s.fonts.destroy();
	defer language::shutdown_grammars();
	defer highlight::shutdown();
	defer imports::shutdown_queries();
	defer s.search.destroy();
	defer s.symbols.destroy();
	defer s.import_index.destroy();
	defer s.lsp.destroy();
	defer clear_pending_definitions(&s.pending_definitions);
	defer clear_pending_actions(&s.pending_actions);
	defer s.notifier.destroy();
	defer s.context_menu.destroy();
	defer s.reload_menu.destroy();
	defer s.recovery_menu.destroy();
	defer s.theme_menu.destroy();
	defer s.profile_menu.destroy();
	defer s.close_menu.destroy();
	defer s.delete_menu.destroy();
	defer s.definition_menu.destroy();
	defer s.browser.destroy();
	defer s.palette.destroy();
	defer s.find_bar.destroy();
	defer s.vim_cmd.destroy();
	defer s.problems.destroy();
	defer s.connections.destroy();
	defer s.explorer.destroy();
	defer completion::completion_destroy();
	defer s.project.destroy();
	defer s.mods.destroy();

	s.project_open = false;
	s.mods.host.project_open = &s.project_open;
	s.quit_requested = false;
	s.open_job = null;
	s.opening = false;
	s.content_changed = false;
	s.font_indicator_until = 0.0;
	s.ui_mode = UiMode.MOVE;
	s.focus_saved_mode = UiMode.MOVE;
	s.console_saved_mode = UiMode.MOVE;
	s.scm_saved_mode = UiMode.MOVE;
	s.diff_saved_mode = UiMode.MOVE;
	s.conflict_saved_mode = UiMode.MOVE;
	s.history_saved_mode = UiMode.MOVE;
	s.edit_grace_frames = 0;
	s.selftest = false;
	s.visual_dir = "";
	s.matrix_dir = "";
	s.deterministic_mode = false;
	s.benchmark_on = false;
	s.benchmark_uncapped = false;
	s.benchmark_synthetic = false;
	s.benchmark_cards = 0;
	s.benchmark_frames = 240;

	parse_cli_options(args, &s);
	if (s.benchmark_frames < 1) s.benchmark_frames = 1;
	s.deterministic_mode = s.visual_dir.len > 0 || s.matrix_dir.len > 0 || s.input_script_mode;
	s.open_path = !s.selftest && args.len > 1 && !args[1].starts_with("--");
	startup_prepare_project(&s, args);
	s.keymap.build(&s.config);
	push_config_warnings(&s.config, &s.notifier);
	push_keymap_warnings(&s.keymap, &s.notifier);
	s.mods.ensure_loaded(&s.project, false);
	s.mods.dispatch_startup();

	init_app(&s);
	if (s.input_script_mode && !s.open_path) input_script_begin(&s.app, &s.project);
	if (s.input_script_mode && s.open_path && !s.opening)
	{
		input_script_fail(&s.app, "could not open project for input script");
	}

	s.arrow_hovered_cache = false;
	s.diagnostics_logged = false;
	s.move_repeat = { };
	s.last_git_error_revision = 0;
	s.last_git_action_revision = 0;
	s.icon_prepare_revision = -1;
	s.icon_prepare_stamp = -1;
	s.last_recovery_journal = 0.0;
	s.last_mod_focus = -1;
	s.last_mod_anchor = 0;
	s.last_mod_cursor = 0;
	s.last_closed_height = -1.0f;

	s.frame_count = 0;
	s.prof_update = 0.0;
	s.prof_scan = 0.0;
	s.prof_draw = 0.0;
	s.prof_frame = 0.0;
	s.bench_sum = 0.0;
	s.bench_max = 0.0;
	s.bench_min = 1.0e30;
	s.bench_over = 0;
	s.bench_samples = 0;
	s.bench_warmup = 30;
	s.bench_draw_sum = 0.0;
	s.bench_draw_min = 1.0e30;
	s.bench_draw_max = 0.0;
	s.bench_record_sum = 0.0;
	s.bench_submit_sum = 0.0;
	s.bench_flushes = 0;
	s.bench_legacy_blocks = 0;
	s.bench_submit_failures = 0;
	s.bench_commands = 0;
	s.bench_glyphs = 0;
	s.bench_last_flushes = 0;
	s.bench_last_legacy_blocks = 0;
	s.bench_last_submit_failures = 0;
	s.bench_last_commands = 0;
	s.bench_last_glyphs = 0;

	while (!rl::window_should_close() && !s.quit_requested)
	{
		@frame_begin(&s);
		if (s.selftest && s.frame_count > 3) break;
		@frame_prepare(&s);
		if (s.input_script_mode && s.quit_requested) break;
		@frame_sync(&s);
		@frame_settings(&s);
		if (s.opening)
		{
			@frame_open_flow(&s, args);
		}
		else
		{
			@overlay_dispatch(&s);
		}
		if (!s.opening) ai_panel_begin_pending_project_switch(&s);
		@lsp_drain(&s);
		s.notifier.update(s.dt);
		s.mods.frame(s.dt);
		if (s.input_script_mode || s.semantic_dump_path.len > 0 || accessibility::accessibility_bridge_has_consumer()
			|| input::key_down(
			rl::RLKeyboardKey.F3
		)) semantics_frame_collect(&s.app);
		rl::@drawing()
		{
			@draw_frame(&s);
		};
		ui::apply_cursor();
		input_script_frame_end();
		@frame_profile(&s);
		if (@frame_benchmark(&s)) break;
	}
	return finish_session(&s);
}