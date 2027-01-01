module yun;

import raylib6::rl;
import std::math;
import yun::card;
import yun::canvas;
import yun::completion;
import yun::git;
import yun::input;
import yun::lsp;
import yun::project;
import yun::recovery;
import yun::render;
import yun::skin;
import yun::ui;
import yun::update;

<* Runs frame-start shell synchronization inline via compile-time phase capture. *>
macro void @frame_begin(s)
{
	s.frame_count++;
	s.panel_key_consumed = false;
	render::render_glass_begin_frame();
	ui::reset_cursor();
	s.bar.begin_frame();
	s.console = s.console_manager.active_console();
	s.console_panel = s.console_manager.active_panel();
	s.app.console = s.console;
	s.app.console_panel = s.console_panel;
	apply_chrome_insets(&s.canvas, &s.git_panel, s.console_manager.visible, s.console_panel.height);
	if (s.explorer.open) s.canvas.left_inset += s.explorer.width();
	if (s.ui_mode == UiMode.CONSOLE && !s.console_manager.visible)
	{
		s.ui_mode = s.console_saved_mode;
		s.console_panel.focused = false;
		s.console_panel.release_focus();
	}
	if (s.ui_mode == UiMode.SCM && !s.git_panel.visible) s.ui_mode = s.scm_saved_mode;
	if (s.ui_mode == UiMode.DIFF && !s.diff_view.open) s.ui_mode = s.diff_saved_mode;
	if (s.ui_mode == UiMode.CONFLICT && !s.conflict_view.open) s.ui_mode = s.conflict_saved_mode;
	if (s.ui_mode == UiMode.HISTORY && !s.history_view.open) s.ui_mode = s.history_saved_mode;
	if (s.ui_mode != UiMode.MOVE || s.project.grabbing) s.move_repeat.reset();
}

<* Runs benchmark camera stepping, frame clocks, DPI updates, and input-script preparation inline. *>
macro void @frame_prepare(s)
{
	s.bench_ready = s.benchmark_on && (s.benchmark_synthetic || s.project_open);
	if (s.bench_ready)
	{
		float t = (float)s.frame_count;
		Rect bounds;
		if (s.project.content_bounds(&bounds))
		{
			float cx     = bounds.x + bounds.width / 2.0f;
			float cy     = bounds.y + bounds.height / 2.0f;
			float radius = math::max(bounds.width, bounds.height) * 0.5f;
			s.canvas.target.target = {
				cx + radius * math::sin(t * 0.02f),
				cy + radius * math::cos(t * 0.017f),
			};
		}
		s.canvas.target.zoom = 0.55f + 0.35f * math::sin(t * 0.013f);
	}
	s.frame_start = rl::get_time();
	s.scan_ms = 0.0;
	s.update_ms = 0.0;
	s.draw_ms = 0.0;
	s.dt = math::min(rl::get_frame_time(), canvas::MAX_FRAME_DT);
	if (s.visual_dir.len > 0 || s.matrix_dir.len > 0)
	{
		s.dt = VISUAL_FRAME_DT;
	}
	else if (s.input_script_mode)
	{
		s.dt = INPUT_SCRIPT_FRAME_DT;
	}
	if (s.visual_dir.len > 0 || s.matrix_dir.len > 0)
	{
		s.frame_now = visual_suite_frame_now(true, s.dt);
	}
	else if (s.input_script_mode)
	{
		s.frame_now = input_script_frame_now(s.dt);
	}
	else
	{
		s.frame_now = rl::get_time();
	}
	if (!s.deterministic_mode)
	{
		update_dpi(
			&s.fonts,
			&s.config,
			&s.canvas,
			&s.font,
			&s.editor_font,
			s.ui_size,
			s.font_size,
			&s.metrics,
			&s.dpi_ready,
			&s.dpi_font_scale,
			&s.dpi_layout_scale
		);
	}
	input_script_prepare_frame(&s.app, &s.project, s.dt);
	if (s.visual_dir.len > 0 || s.matrix_dir.len > 0)
	{
		visual_suite_begin_input_frame(s.frame_now);
	}
	else
	{
		ui::interaction_begin_frame_from_input(s.frame_now);
	}
}

<* Pumps search, symbols, git state, and console updates inline for the frame sync phase. *>
macro void @frame_sync(s)
{
	s.hover = { };
	s.arrow_hovered = s.arrow_hovered_cache;
	double scan_t0 = rl::get_time();
	s.search.pump(&s.project, s.frame_now);
	s.symbols.pump(&s.project, s.frame_now);
	if (s.project_open)
	{
		s.git_state.update((String)s.project.root, s.project.cards_revision, s.frame_now, input::window_focused());
	}
	if (s.diff_view.sync(&s.git_state))
	{
		if (s.ui_mode != UiMode.DIFF) s.diff_saved_mode = s.ui_mode;
		s.ui_mode = UiMode.DIFF;
	}
	if (s.git_state.error_revision != s.last_git_error_revision)
	{
		s.last_git_error_revision = s.git_state.error_revision;
		if (s.git_state.error.kind != git::GitErrorKind.NONE && !s.git_state.error_quiet)
		{
			s.notifier.push(s.git_state.error.message);
		}
	}
	if (s.git_state.action_revision != s.last_git_action_revision)
	{
		s.last_git_action_revision = s.git_state.action_revision;
		if (s.git_state.action.success)
		{
			switch (s.git_state.action.kind)
			{
				case git::GitRequestKind.FETCH:
					s.notifier.push("Fetched");
				case git::GitRequestKind.PULL:
					s.notifier.push("Pulled");
				case git::GitRequestKind.PUSH:
					s.notifier.push("Pushed");
				case git::GitRequestKind.PUBLISH:
					s.notifier.push("Published branch");
				case git::GitRequestKind.DETECT:
				case git::GitRequestKind.STATUS:
				case git::GitRequestKind.DIFF:
				case git::GitRequestKind.STAGE:
				case git::GitRequestKind.UNSTAGE:
				case git::GitRequestKind.DISCARD:
				case git::GitRequestKind.COMMIT:
				case git::GitRequestKind.BRANCH_LIST:
				case git::GitRequestKind.BRANCH_SWITCH:
				case git::GitRequestKind.BRANCH_CREATE:
				case git::GitRequestKind.MERGE_ABORT:
				case git::GitRequestKind.APPLY_PATCH:
				case git::GitRequestKind.LOG:
				case git::GitRequestKind.COMMIT_FILES:
					break;
			}
		}
	}
	s.console_manager.pump();
	notify_console_finishes(&s.console_manager, &s.notifier, s.ui_mode == UiMode.CONSOLE && s.console_manager.visible);
	update::UpdateEvent update_event = s.update_check.tick(
		&s.config,
		update::now_seconds(),
		!s.deterministic_mode && !s.selftest && !s.benchmark_on
	);
	if (update_event == update::UpdateEvent.MANUAL_AVAILABLE)
	{
		@pool()
		{
			s.notifier.push(string::format(tmem, "Update available: %s", s.config.update_available_version));
		};
	}
	else if (update_event == update::UpdateEvent.MANUAL_UP_TO_DATE)
	{
		s.notifier.push("Yun is up to date");
	}
	else if (update_event == update::UpdateEvent.MANUAL_FAILED)
	{
		String error = s.update_check.error();
		s.notifier.push(error.len > 0 ? error : "Update check failed");
	}
	s.scan_ms += (rl::get_time() - scan_t0) * 1000.0;
}

<* Applies settings, mod reload, recovery journal, and closed-height layout inline. *>
macro void @frame_settings(s)
{
	apply_settings(
		&s.config,
		&s.fonts,
		&s.notifier,
		&s.project,
		&s.canvas,
		&s.font_size,
		&s.editor_font,
		&s.metrics,
		&s.ui_size,
		&s.font,
		&s.console_manager,
		&s.mods,
		&s.ai,
		&s.ai_panel,
		(long)(s.frame_now * 1000.0)
	);
	ai_inline_tick(&s.app, s.frame_now);
	ai_panel_persist_tick(&s.app, s.frame_now);
	float closed_height = skin::closed_height();
	if (s.project_open && s.last_closed_height > 0.0f && closed_height != s.last_closed_height)
	{
		s.project.invalidate_bounds();
		(void)s.project.layout_idle();
	}
	s.last_closed_height = closed_height;
	s.mods.ensure_loaded(&s.project, s.project_open);
	s.mods.dispatch_startup();
	if (!s.diagnostics_logged)
	{
		s.diagnostics_logged = true;
		log_render_diagnostics(s.selftest);
		log_ui_diagnostics(&s.project);
	}
	if (s.project_open && !s.input_script_mode && s.frame_now - s.last_recovery_journal >= 2.0)
	{
		s.last_recovery_journal = s.frame_now;
		bool dirty = false;
		for (sz i = 0; i < s.project.cards.len(); i++)
		{
			if (s.project.cards[i].buffer && s.project.cards[i].dirty)
			{
				dirty = true;
				break;
			}
		}
		if (dirty) (void)recovery::journal(&s.project, &s.canvas, &s.console_manager);
	}
}

<* Advances the incremental project open flow and finishes project setup inline. *>
macro void @frame_open_flow(s, args)
{
	if (s.open_job.phase == project::OpenPhase.SCAN && input::key_pressed(rl::RLKeyboardKey.ESCAPE))
	{
		s.open_job.cancel();
	}
	usz budget = s.open_job.phase == project::OpenPhase.SCAN ? project::OPEN_SCAN_BUDGET : project::OPEN_BUILD_BUDGET;
	if (s.open_job.step(budget))
	{
		s.opening = false;
		if (s.open_job.phase == project::OpenPhase.DONE)
		{
			s.project_open = true;
			s.app.suppress_workspace_save = s.input_script_mode;
			s.console_manager.reset((String)s.project.root);
			finish_open(&s.project, &s.canvas, &s.config, &s.keymap, &s.notifier, &s.console_manager);
			if (s.deterministic_mode)
			{
				prepare_deterministic_config(&s.config, (String)s.project.root, s.input_script_mode);
			}
			s.mods.ensure_loaded(&s.project, true);
			s.mods.dispatch_startup();
			s.git_state.set_project((String)s.project.root);
			s.console = s.console_manager.active_console();
			s.console_panel = s.console_manager.active_panel();
			s.search.close();
			s.symbols.close();
			s.symbols.defer_project(&s.project);
			s.ui_mode = UiMode.MOVE;
			s.project.clear_selection();
			apply_settings(
				&s.config,
				&s.fonts,
				&s.notifier,
				&s.project,
				&s.canvas,
				&s.font_size,
				&s.editor_font,
				&s.metrics,
				&s.ui_size,
				&s.font,
				&s.console_manager,
				&s.mods,
				&s.ai,
				&s.ai_panel,
				(long)(s.frame_now * 1000.0)
			);
			ai_panel_persist_restore_project(&s.app, s.frame_now);
			ai_panel_resume_pending_after_open(&s.app, s.frame_now);
			s.lsp.set_root((String)s.project.root);
			for (sz i = 0; i < s.project.cards.len(); i++)
			{
				FileCard* card = &s.project.cards[i];
				if (card.buffer) lsp::lsp_did_open((String)card.path, card.buffer);
			}
			completion::completion_close();
			s.import_index.start_scan(&s.project);
			if (!s.input_script_mode)
			{
				if (recovery::available(&s.project))
				{
					s.recovery_menu.open_at(
						{ (float)rl::get_screen_width() / 2.0f, (float)rl::get_screen_height() / 2.0f },
						{ "Restore unsaved work", "Discard" }
					);
				}
				else
				{
					(void)recovery::begin(&s.project);
				}
			}
			if (s.matrix_dir.len > 0)
			{
				ui_matrix_begin(&s.app, &s.project, s.matrix_dir, args);
			}
			else if (s.visual_dir.len > 0)
			{
				visual_suite_begin(&s.app, &s.project, s.visual_dir);
			}
			if (s.input_script_mode) input_script_begin(&s.app, &s.project);
		}
		else
		{
			if (!s.open_job.cancelled) s.notifier.push("Could not open the folder");
			ai_panel_cancel_pending_resume(&s.app, "Project switch failed; session was not resumed");
			if (s.input_script_mode)
			{
				input_script_fail(&s.app, "could not open project for input script");
			}
		}
		project::open_job_destroy(s.open_job);
		s.open_job = null;
	}
}