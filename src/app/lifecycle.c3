module yun;

import raylib6::rl;
import std::io;
import std::io::path;
import yun::config;
import yun::project;
import yun::recovery;
import yun::render;
import yun::ui;

<* Parses the pre-window CLI flags and preloads an input script before window creation. *>
fn bool cli_preparse(String[] args, Shell* s)
{
	bool visual_window       = false;
	bool visual_mode_arg     = false;
	bool matrix_mode_arg     = false;
	bool input_script_mode   = false;
	String input_script_path = "";
	String input_script_out  = "";
	for (usz i = 1; i < args.len; i++)
	{
		if (args[i].starts_with("--visual-suite="))
		{
			visual_window = true;
			visual_mode_arg = true;
		}
		if (args[i].starts_with("--ui-matrix="))
		{
			visual_window = true;
			visual_mode_arg = true;
			matrix_mode_arg = true;
		}
		if (args[i].starts_with("--input-script="))
		{
			visual_window = true;
			input_script_mode = true;
			input_script_path = args[i][15..];
		}
		else if (args[i].starts_with("--input-script-out="))
		{
			input_script_out = args[i][19..];
		}
		if (args[i].starts_with("--semantic-dump="))
		{
			s.semantic_dump_path = args[i][16..];
		}
		if (args[i].starts_with("--benchmark-uncapped")) s.benchmark_uncapped = true;
	}
	if (input_script_mode && visual_mode_arg)
	{
		io::printn("input script: error: cannot combine --input-script with --visual-suite or --ui-matrix");
		return false;
	}
	if (input_script_mode && !input_script_preload(input_script_path, input_script_out)) return false;
	s.visual_window = visual_window;
	s.visual_mode_arg = visual_mode_arg;
	s.matrix_mode_arg = matrix_mode_arg;
	s.input_script_mode = input_script_mode;
	s.input_script_path = input_script_path;
	s.input_script_out = input_script_out;
	return true;
}

<* Parses the post-bootstrap CLI options into the Shell state. *>
fn void parse_cli_options(String[] args, Shell* s)
{
	bool selftest           = false;
	String visual_dir       = "";
	String matrix_dir       = "";
	bool benchmark_on       = false;
	bool benchmark_panel    = false;
	bool benchmark_uncapped = false;
	int benchmark_cards     = 0;
	int benchmark_frames    = 240;
	for (usz i = 1; i < args.len; i++)
	{
		String arg = args[i];
		if (arg.compare_to("--selftest") == 0)
		{
			selftest = true;
		}
		else if (arg.compare_to("--benchmark-panel") == 0)
		{
			benchmark_panel = true;
		}
		else if (arg.starts_with("--visual-suite="))
		{
			visual_dir = arg[15..].copy(mem);
		}
		else if (arg.starts_with("--ui-matrix="))
		{
			matrix_dir = arg[12..].copy(mem);
		}
		else if (arg.starts_with("--benchmark-frames="))
		{
			benchmark_on = true;
			benchmark_frames = parse_int(arg[19..]);
		}
		else if (arg.starts_with("--benchmark-uncapped="))
		{
			benchmark_on = true;
			benchmark_uncapped = true;
			benchmark_cards = parse_int(arg[21..]);
		}
		else if (arg.compare_to("--benchmark-uncapped") == 0)
		{
			benchmark_on = true;
			benchmark_uncapped = true;
			if (benchmark_cards == 0) benchmark_cards = 200;
		}
		else if (arg.compare_to("--benchmark") == 0)
		{
			benchmark_on = true;
			if (benchmark_cards == 0) benchmark_cards = 200;
		}
		else if (arg.starts_with("--benchmark="))
		{
			benchmark_on = true;
			benchmark_cards = parse_int(arg[12..]);
		}
	}
	s.selftest = selftest;
	s.visual_dir = visual_dir;
	s.matrix_dir = matrix_dir;
	s.benchmark_on = benchmark_on;
	s.benchmark_panel = benchmark_panel;
	s.benchmark_uncapped = benchmark_uncapped;
	s.benchmark_cards = benchmark_cards;
	s.benchmark_frames = benchmark_frames;
}

fn void prepare_deterministic_config(config::Config* config, String root, bool input_script_mode)
{
	visual_suite_prepare_config(config, root);
	if (input_script_mode) input_script_prepare_config(config);
}

<* Loads config, opens or builds the startup project, and applies initial settings. *>
fn void startup_prepare_project(Shell* s, String[] args)
{
	if (s.open_path)
	{
		String? resolved = project::resolve_path(s.project.allocator, args[1]);
		if (catch err = resolved)
		{
			s.notifier.push("Could not resolve the given path");
		}
		else if (!path::is_dir((Path)resolved))
		{
			s.notifier.push("Not a directory");
			resolved.free(s.project.allocator);
		}
		else
		{
			if (s.deterministic_mode)
			{
				prepare_deterministic_config(&s.config, (String)resolved, s.input_script_mode);
			}
			else
			{
				s.config.load((String)resolved);
			}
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
			s.open_job = project::open_job_create(s.project.allocator, &s.project, resolved);
			resolved.free(s.project.allocator);
			s.opening = true;
		}
	}
	else
	{
		if (s.deterministic_mode)
		{
			prepare_deterministic_config(&s.config, "", s.input_script_mode);
		}
		else
		{
			s.config.load("");
		}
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
		if (s.benchmark_cards > 0)
		{
			s.benchmark_synthetic = true;
			int cols = 1;
			while (cols * cols < s.benchmark_cards) cols++;
			RLVector2 card_size = s.project.default_card_size();
			float cw            = card_size[0] + ui::pxf(32.0f);
			float ch            = card_size[1] + ui::pxf(32.0f);
			for (int k = 0; k < s.benchmark_cards; k++)
			{
				String path = string::format(s.project.allocator, "%s/bench_%d.c3", (String)s.project.root, k);
				int index   = s.project.append_card(path, { 0.0f, 0.0f });
				s.project.cards[index].rect = {
					.x = (float)(k % cols) * cw,
					.y = (float)(k / cols) * ch,
					.width = card_size[0],
					.height = card_size[1],
				};
			}
			s.project.invalidate_bounds();
			float span = (float)cols * cw;
			s.canvas.camera.target = { span / 2.0f, span / 2.0f };
			s.canvas.target.target = s.canvas.camera.target;
			s.canvas.camera.zoom = 0.5f;
			s.canvas.target.zoom = 0.5f;
			if (s.benchmark_panel) s.settings_panel.show();
		}
	}
}

<* Persists project state after the frame loop and computes the process exit code. *>
fn int finish_session(Shell* s)
{
	if (s.project.focus_card >= 0) s.project.end_focus(&s.canvas);
	if (s.project_open && !s.app.suppress_workspace_save)
	{
		(void)ai_panel_persist_save_now(&s.app, s.frame_now);
		(void)recovery::checkpoint(&s.project, &s.canvas, &s.console_manager);
		if (s.visual_dir.len == 0 && s.matrix_dir.len == 0 && !s.input_script_mode
			&& s.import_index.cache_dirty) s.import_index.save_cache(
			&s.project
		);
		if (s.visual_dir.len == 0 && s.matrix_dir.len == 0 && !s.input_script_mode
			&& s.symbols.cache_dirty) s.symbols.save_cache(
			&s.project
		);
	}
	bool dump_failed = false;
	if (s.semantic_dump_path.len > 0)
	{
		ui::interaction_begin_frame_parked(s.frame_now);
		semantics_frame_collect(&s.app);
		dump_failed = !semantics_write_dump_file(s.semantic_dump_path);
	}
	return visual_suite_exit_code() != 0 || ui_matrix_exit_code() != 0 || input_script_failed() || dump_failed ? 1 : 0;
}
fn bool render_startup(String[] args)
{
	render::RenderError error;
	if (!render::render_init_from_args(args, &error))
	{
		io::printfn("render: error: %s", error.message);
		return false;
	}
	return true;
}
fn int render_smoke_main(String[] args)
{
	int mode = 0;
	for (usz i = 1; i < args.len; i++)
	{
		String arg = args[i];
		if (arg.compare_to("--render-smoke=offscreen") == 0)
		{
			mode = 1;
		}
		else if (arg.compare_to("--render-smoke=vulkan") == 0)
		{
			mode = 2;
		}
		else if (arg.compare_to("--render-smoke=opengl") == 0)
		{
			mode = 3;
		}
		else if (arg.starts_with("--render-smoke"))
		{
			io::printn(
				"render smoke: error: expected --render-smoke=offscreen, --render-smoke=vulkan, or --render-smoke=opengl"
			);
			return 1;
		}
	}
	if (mode == 0) return -1;
	if (mode == 1) return render::render_smoke_offscreen_main();
	if (mode == 3) return render::render_smoke_opengl_main();
	return render::render_smoke_windowed_main();
}