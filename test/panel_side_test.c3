module yun @test;

import std::io::path;
import yun::ai;
import yun::canvas;
import yun::connections;
import yun::git;
import yun::project;
import yun::test_support;

fn void test_same_side_panels_are_mutually_exclusive_and_explorer_resizes_focus()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "panel-side");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file = tmp.write_text(tmem, "a.c3", "module a;\n");
		project::Project p;
		test_support::init_project(&p, mem, tmp.path);
		defer p.destroy();
		int card              = p.append_card((String)file, { 0.0f, 0.0f });
		canvas::Canvas canvas = { };
		canvas.init();
		UiMode mode      = UiMode.MOVE;
		UiMode scm_saved = UiMode.MOVE;
		int grace        = 0;
		git::Panel git;
		git.init(mem);
		defer git.destroy();
		Explorer explorer;
		explorer.init(mem);
		defer explorer.destroy();
		connections::Connections connections;
		connections.init(mem);
		defer connections.destroy();
		ai::AiPanel ai_panel;
		ai_panel.init(mem);
		defer ai_panel.destroy();
		App app = {
			.project = &p,
			.canvas = &canvas,
			.git_panel = &git,
			.explorer = &explorer,
			.connections = &connections,
			.ai_panel = &ai_panel,
			.ui_mode = &mode,
			.scm_saved_mode = &scm_saved,
			.edit_grace_frames = &grace,
		};

		app_open_git_panel(&app);
		assert(git.visible && mode == UiMode.SCM && !explorer.open);
		explorer.set_open(&app, true);
		assert(explorer.open && !git.visible && mode == UiMode.MOVE);
		app_open_git_panel(&app);
		assert(git.visible && !explorer.open && mode == UiMode.SCM);

		explorer.set_open(&app, true);
		p.focus_card = card;
		focus_layout_sync(&app);
		float explorer_width = explorer.width();
		assert(explorer.open && p.focus_left_panel_dock == explorer_width);
		explorer.set_open(&app, false);
		focus_layout_sync(&app);
		assert(!explorer.open && p.focus_left_panel_dock == 0.0f);

		app_open_ai_panel(&app);
		assert(ai_panel.visible && !connections.open);
		app_open_connections_panel(&app);
		assert(connections.open && !ai_panel.visible);
		app_open_ai_panel(&app);
		assert(ai_panel.visible && !connections.open);
	};
}