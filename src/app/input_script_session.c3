module yun;

import std::core::dstring;
import std::io;
import std::io::file;
import std::io::path;
import yun::input;
import yun::project;

fn InputScriptParseResult input_script_load(Allocator allocator, String path_text)
{
	char[]? loaded = file::load(allocator, path_text);
	if (catch err = loaded)
	{
		InputScriptParseResult result = { };
		result.script.init(allocator);
		result.ok = false;
		result.error = string::format(allocator, "could not read %s", path_text);
		result.error_line = 0;
		return result;
	}
	String source = (String)loaded;
	defer source.free(allocator);
	return input_script_parse(allocator, source);
}

fn String input_script_manifest_json_for(Allocator allocator, InputScript* script, String script_path)
{
	int total_snapshots = 0;
	for (sz i = 0; i < script.commands.len(); i++)
	{
		if (script.commands[i].kind == SNAPSHOT) total_snapshots++;
	}
	DString out;
	out.init(allocator, 1024);
	out.append_string("{\n");
	out.append_string("  \"version\": 1,\n");
	out.append_string("  \"suite\": \"yun-input-script\",\n");
	(void)out.appendf("  \"window\": { \"width\": %d, \"height\": %d },\n", VISUAL_WINDOW_WIDTH, VISUAL_WINDOW_HEIGHT);
	(void)out.appendf("  \"dt\": %.9f,\n", (double)INPUT_SCRIPT_FRAME_DT);
	out.append_string("  \"script\": ");
	visual_json_string(&out, script_path);
	out.append_string(",\n  \"snapshots\": [\n");
	int snapshot_index = 0;
	for (sz i = 0; i < script.commands.len(); i++)
	{
		if (script.commands[i].kind != SNAPSHOT) continue;
		out.append_string("    { \"name\": ");
		visual_json_string(&out, script.commands[i].name);
		(void)out.appendf(
			", \"index\": %d, \"snapshot\": \"snapshots/%s.json\" }",
			snapshot_index,
			script.commands[i].name
		);
		snapshot_index++;
		if (snapshot_index < total_snapshots) out.append_char(',');
		out.append_char('\n');
	}
	out.append_string("  ]\n}\n");
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn bool input_script_preload(String path_text, String out_dir)
{
	if (g_input_script.script_initialized)
	{
		g_input_script.script.destroy();
		g_input_script.script_initialized = false;
	}
	InputScriptParseResult parsed = input_script_load(mem, path_text);
	if (!parsed.ok)
	{
		@pool()
		{
			io::printfn("input script: error: %s", parsed.error.zstr_tcopy());
		};
		if (parsed.error.len) parsed.error.free(mem);
		parsed.script.destroy();
		return false;
	}
	g_input_script.script = parsed.script;
	g_input_script.script_initialized = true;
	g_input_script.loaded = true;
	g_input_script.active = false;
	g_input_script.finished = false;
	g_input_script.failed = false;
	if (g_input_script.script_path.len) g_input_script.script_path.free(mem);
	g_input_script.script_path = path_text.copy(mem);
	if (g_input_script.out_dir.len) g_input_script.out_dir.free(mem);
	g_input_script.out_dir = (out_dir.len > 0 ? out_dir : ".yun/input-script-out").copy(mem);
	g_input_script.clock.init(INPUT_SCRIPT_FRAME_DT);
	g_input_script.clock_initialized = true;
	g_input_script.bridge_mouse_set = false;
	return true;
}

fn double input_script_frame_now(float dt)
{
	if (!g_input_script.clock_initialized)
	{
		g_input_script.clock.init(dt);
		g_input_script.clock_initialized = true;
	}
	double now = g_input_script.clock.tick();
	if (glfw_get_current_context() != null) glfw_set_time(now);
	return now;
}

fn void input_script_begin(App* app, project::Project* project)
{
	(void)project;
	if (!g_input_script.loaded || g_input_script.active || g_input_script.finished) return;
	g_input_script.active = true;
	g_input_script.finished = false;
	g_input_script.failed = false;
	g_input_script.pc = 0;
	g_input_script.wait_remaining = 0;
	g_input_script.frame_count = 0;
	g_input_script.snapshot_index = 0;
	g_input_script.state.reset();
	g_input_script.previous.reset();
	g_input_script.bridge_mouse_set = false;
	input::clipboard_reset();
	input::clipboard_mock_set(true);
	input::virtual_activate(false);
	bool ok = true;
	@pool()
	{
		if (!visual_clear_output(g_input_script.out_dir)) ok = false;
		if (ok)
		{
			if (catch err = path::mkdir((Path)g_input_script.out_dir, recursive: true)) ok = false;
		}
		if (ok)
		{
			String snapshots = visual_join_path(tmem, g_input_script.out_dir, "snapshots");
			if (catch err = path::mkdir((Path)snapshots, recursive: true)) ok = false;
		}
		if (ok)
		{
			String manifest_path = visual_join_path(tmem, g_input_script.out_dir, "manifest.json");
			String manifest = input_script_manifest_json_for(tmem, &g_input_script.script, g_input_script.script_path);
			if (catch err = file::save((Path)manifest_path, manifest.ptr[0:manifest.len])) ok = false;
		}
	};
	if (!ok)
	{
		input_script_fail(app, "could not prepare output directory");
		return;
	}
	@pool()
	{
		io::printfn(
			"input script: running %s -> %s",
			g_input_script.script_path.zstr_tcopy(),
			g_input_script.out_dir.zstr_tcopy()
		);
	};
}

fn bool input_script_write_snapshot(App* app, project::Project* project, InputScriptCommand* cmd)
{
	bool ok = true;
	@pool()
	{
		VisualSnapshot snap = visual_capture_snapshot(app, project, cmd.name, g_input_script.snapshot_index);
		String json         = visual_snapshot_json(tmem, &snap);
		String path_text    = string::format(tmem, "%s/snapshots/%s.json", g_input_script.out_dir, cmd.name);
		io::printfn("input script: %s", path_text.zstr_tcopy());
		if (catch err = file::save((Path)path_text, json.ptr[0:json.len]))
		{
			ok = false;
			input_script_fail(app, string::format(tmem, "could not write snapshot '%s'", cmd.name));
		}
		else if (!semantics_write_snapshot_file(g_input_script.out_dir, cmd.name))
		{
			ok = false;
		}
	};
	return ok;
}

fn bool input_script_run_assert(App* app, project::Project* project, InputScriptCommand* cmd)
{
	VisualSnapshot snap = visual_capture_snapshot(app, project, "", 0);
	bool ok             = true;
	@pool()
	{
		String error = "";
		if (!input_script_assert_matches(tmem, &snap, cmd, &error))
		{
			ok = false;
			input_script_fail(app, string::format(tmem, "line %d: assertion failed: %s", cmd.line, error));
		}
	};
	return ok;
}

fn void input_script_frame_end()
{
	if (!g_input_script.active) return;
	if (g_input_script.wait_remaining > 0) g_input_script.wait_remaining--;
}