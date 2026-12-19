module yun::vim_command @test;

import yun::test_support;

fn void test_parse_commands()
{
	@pool()
	{
		Command cmd = parse_command("w", tmem);
		assert(cmd.kind == Kind.WRITE);
		cmd = parse_command("write", tmem);
		assert(cmd.kind == Kind.WRITE);
		cmd = parse_command("q", tmem);
		assert(cmd.kind == Kind.QUIT);
		cmd = parse_command("wq", tmem);
		assert(cmd.kind == Kind.WRITE_QUIT);
		cmd = parse_command("e src/main.c3", tmem);
		assert(cmd.kind == Kind.EDIT);
		assert(cmd.arg.compare_to("src/main.c3") == 0);
		cmd = parse_command("edit README.md", tmem);
		assert(cmd.kind == Kind.EDIT);
		assert(cmd.arg.compare_to("README.md") == 0);
		cmd = parse_command("unknown", tmem);
		assert(cmd.kind == Kind.UNKNOWN);
		cmd = parse_command("  ", tmem);
		assert(cmd.kind == Kind.NONE);
	};
}

fn void test_history_navigation()
{
	CommandLine line;
	line.init(mem);
	line.show();
	line.add_history("w");
	line.add_history("e src/main.c3");
	line.add_history("w");
	assert(line.history.len() == 3);

	line.show();
	line.history_prev();
	assert(line.text_view().compare_to("w") == 0);
	line.history_prev();
	assert(line.text_view().compare_to("e src/main.c3") == 0);
	line.history_prev();
	assert(line.text_view().compare_to("w") == 0);
	line.history_prev();
	assert(line.text_view().compare_to("w") == 0);
	line.history_next();
	assert(line.text_view().compare_to("e src/main.c3") == 0);
	line.history_next();
	assert(line.text_view().compare_to("w") == 0);
	line.history_next();
	assert(line.text_view().len == 0);

	line.destroy();
}

fn void test_text_editing()
{
	CommandLine line;
	line.init(mem);
	line.show();
	line.append('w');
	line.append('q');
	assert(line.text_view().compare_to("wq") == 0);
	line.backspace();
	assert(line.text_view().compare_to("w") == 0);
	line.destroy();
}
fn void test_parse_ranges_and_substitution()
{
	@pool()
	{
		Command cmd = parse_command("%s/foo/bar/g", tmem);
		assert(cmd.kind == Kind.SUBSTITUTE);
		assert(cmd.range.present && cmd.range.percent);
		assert(cmd.pattern.compare_to("foo") == 0);
		assert(cmd.replacement.compare_to("bar") == 0);
		assert(cmd.global);
		cmd = parse_command("1,2s/a/b/", tmem);
		assert(cmd.kind == Kind.SUBSTITUTE);
		assert(cmd.range.present && !cmd.range.percent);
		assert(cmd.range.start_line == 1 && cmd.range.end_line == 2);
		assert(!cmd.global);
		cmd = parse_command(".,$s#x#y#g", tmem);
		assert(cmd.kind == Kind.SUBSTITUTE);
		assert(cmd.range.present && cmd.range.start_line == 0 && cmd.range.end_line == -1);
		assert(cmd.pattern.compare_to("x") == 0 && cmd.replacement.compare_to("y") == 0 && cmd.global);
		cmd = parse_command("s/a\\/b/c/", tmem);
		assert(cmd.kind == Kind.SUBSTITUTE);
		assert(cmd.pattern.compare_to("a/b") == 0 && cmd.replacement.compare_to("c") == 0);
		cmd = parse_command("q!", tmem);
		assert(cmd.kind == Kind.QUIT_FORCE);
		cmd = parse_command("wq!", tmem);
		assert(cmd.kind == Kind.WRITE_QUIT);
		cmd = parse_command("s/a/b/x", tmem);
		assert(cmd.kind == Kind.UNKNOWN);
		cmd = parse_command("1,", tmem);
		assert(cmd.kind == Kind.UNKNOWN);
		cmd = parse_command("1,2s/a", tmem);
		assert(cmd.kind == Kind.UNKNOWN);
		cmd = parse_command("", tmem);
		assert(cmd.kind == Kind.NONE);
		cmd = parse_command("w notes.txt", tmem);
		assert(cmd.kind == Kind.WRITE);
		assert(cmd.arg.compare_to("notes.txt") == 0);
		cmd = parse_command("quit", tmem);
		assert(cmd.kind == Kind.QUIT);
		cmd = parse_command("x", tmem);
		assert(cmd.kind == Kind.WRITE_QUIT);
	};
}

fn void test_command_line_cursor_editing()
{
	CommandLine line;
	line.init(mem);
	line.show();
	line.append('a');
	line.append('b');
	line.append('c');
	assert(line.text_view().compare_to("abc") == 0);
	assert(line.cursor == 3);
	line.left();
	assert(line.cursor == 2);
	line.left();
	assert(line.cursor == 1);
	line.backspace();
	assert(line.text_view().compare_to("bc") == 0);
	assert(line.cursor == 0);
	line.append('a');
	assert(line.text_view().compare_to("abc") == 0);
	assert(line.cursor == 1);
	line.right();
	assert(line.cursor == 2);
	line.delete_forward();
	assert(line.text_view().compare_to("ab") == 0);
	assert(line.cursor == 2);
	line.end();
	assert(line.cursor == 2);
	line.home();
	assert(line.cursor == 0);
	line.backspace();
	assert(line.text_view().compare_to("ab") == 0);
	assert(line.cursor == 0);
	line.set_text("  wq ");
	assert(line.text_view().compare_to("  wq ") == 0);
	assert(line.cursor == 5);
	line.home();
	line.right();
	line.append('!');
	assert(line.text_view().compare_to(" ! wq ") == 0);
	assert(line.cursor == 2);
	line.show();
	assert(line.text_view().len == 0);
	assert(line.cursor == 0);
	line.destroy();
}
fn void test_command_line_completion()
{
	@pool()
	{
		CommandLine line;
		line.init(mem);
		defer line.destroy();
		line.show();
		line.set_text("w");
		line.complete();
		assert(line.text_view().compare_to("write") == 0);
		line.set_text("q");
		line.complete();
		assert(line.text_view().compare_to("quit") == 0);
		line.set_text("e");
		line.complete();
		assert(line.text_view().compare_to("edit") == 0);
		line.set_text("s");
		line.complete();
		assert(line.text_view().compare_to("substitute") == 0);
		line.set_text("wq");
		line.complete();
		assert(line.text_view().compare_to("wq") == 0);
		line.set_text("unknown");
		line.complete();
		assert(line.text_view().compare_to("unknown") == 0);

		test_support::TempDir dir = test_support::temp_dir(tmem, "vim-command-complete");
		defer test_support::temp_dir_cleanup(&dir);
		(void)dir.write_text(tmem, "alpha.txt", "a");
		(void)dir.write_text(tmem, "alpine.txt", "b");
		(void)dir.write_text(tmem, "beta.txt", "c");
		(void)dir.make_dir(tmem, "adir");
		String input = string::format(tmem, "e %s/al", (String)dir.path);
		line.set_text(input);
		line.complete();
		String expected = string::format(tmem, "e %s/alpha.txt", (String)dir.path);
		assert(line.text_view().compare_to(expected) == 0);
		assert(line.cursor == line.len);

		input = string::format(tmem, "w %s/a", (String)dir.path);
		line.set_text(input);
		line.complete();
		expected = string::format(tmem, "w %s/adir/", (String)dir.path);
		assert(line.text_view().compare_to(expected) == 0);

		line.set_text("s/old/new/g");
		line.complete();
		assert(line.text_view().compare_to("s/old/new/g") == 0);

		line.set_root((String)dir.path);
		line.set_text("w al");
		line.complete();
		assert(line.text_view().compare_to("w alpha.txt") == 0);
		line.set_text("e al");
		line.complete();
		assert(line.text_view().compare_to("e alpha.txt") == 0);
		(void)dir.write_text(tmem, "sub/item.txt", "d");
		line.set_text("w sub/it");
		line.complete();
		assert(line.text_view().compare_to("w sub/item.txt") == 0);
	};
}

fn void test_command_line_utf8_cursor_and_paste()
{
	CommandLine line;
	line.init(mem);
	defer line.destroy();
	line.show();
	line.set_text("aé");
	assert(line.len == 3);
	line.home();
	line.right();
	assert(line.cursor == 1);
	line.right();
	assert(line.cursor == 3);
	line.left();
	assert(line.cursor == 1);
	line.append('x');
	assert(line.text_view().compare_to("axé") == 0);
	assert(line.cursor == 2);
	line.delete_forward();
	assert(line.text_view().compare_to("ax") == 0);
	assert(line.cursor == 2);
	line.home();
	line.paste_text("😀b");
	assert(line.text_view().compare_to("😀bax") == 0);
	assert(line.cursor == 5);
	line.backspace();
	assert(line.text_view().compare_to("😀ax") == 0);
	assert(line.cursor == 4);
	line.right();
	line.right();
	assert(line.cursor == line.len);
}