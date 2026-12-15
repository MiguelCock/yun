module yun::recovery @test;

import std::io::path;
import yun::canvas;
import yun::editor;
import yun::project;
import yun::test_support;
import yun::workspace;

fn void test_recovery_roundtrip()
{
	@pool()
	{
		test_support::reset_workspace();
		defer test_support::reset_workspace();
		test_support::reset_canvas();
		defer test_support::reset_canvas();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "recovery");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir = tmp.path;
		Path f   = tmp.write_text(tmem, "a.c3", "fn int main() { return 0; }\n");

		project::Project p;
		test_support::init_project(&p, mem, dir);
		defer p.destroy();
		(void)p.append_card((String)f, { 0.0f, 0.0f });
		editor::restore_buffer(&p.cards[0], "recovered text\n", mem);

		canvas::Canvas canvas;
		canvas.init();
		assert(!available(&p));
		assert(begin(&p));
		assert(journal(&p, &canvas, null));
		assert(available(&p));

		project::Project restored;
		test_support::init_project(&restored, mem, dir);
		defer restored.destroy();
		(void)restored.append_card((String)f, { 0.0f, 0.0f });

		RecoveryResult result;
		assert(restore(&restored, &canvas, null, &result));
		assert(result.restored == 1);
		assert(result.layout);
		assert(restored.cards[0].buffer != null);
		assert(restored.cards[0].buffer.length() == 15);
		assert(restored.cards[0].dirty);
		clear(&restored);
		assert(!available(&restored));
	};
}

fn void test_checkpoint_dirty_preserves_journal_and_workspace()
{
	@pool()
	{
		test_support::reset_workspace();
		defer test_support::reset_workspace();
		test_support::reset_canvas();
		defer test_support::reset_canvas();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "recovery-checkpoint-dirty");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir = tmp.path;
		Path f   = tmp.write_text(tmem, "a.c3", "original\n");

		project::Project p;
		test_support::init_project(&p, mem, dir);
		defer p.destroy();
		(void)p.append_card((String)f, { 0.0f, 0.0f });
		p.cards[0].rect = { .x = 12.0f, .y = 34.0f, .width = 260.0f, .height = 180.0f };
		editor::restore_buffer(&p.cards[0], "unsaved\n", mem);
		assert(p.cards[0].dirty);

		canvas::Canvas canvas;
		canvas.init();
		canvas.camera.target = { 7.0f, -5.0f };
		canvas.camera.zoom = 1.5f;
		canvas.target = canvas.camera;

		assert(begin(&p));
		assert(checkpoint(&p, &canvas, null));
		assert(available(&p));
		assert(path::exists(test_support::join_path(tmem, dir, ".yun/workspace.json")));

		project::Project reopened;
		test_support::init_project(&reopened, mem, dir);
		defer reopened.destroy();
		(void)reopened.append_card((String)f, { 0.0f, 0.0f });
		canvas::Canvas reopened_canvas;
		reopened_canvas.init();
		assert(workspace::load(&reopened, &reopened_canvas, null));
		assert(reopened.cards[0].rect.x == 12.0f && reopened.cards[0].rect.y == 34.0f);
		assert(reopened.cards[0].rect.width == 260.0f && reopened.cards[0].rect.height == 180.0f);
		assert(reopened_canvas.camera.zoom == 1.5f);
		assert(reopened_canvas.camera.target[0] == 7.0f && reopened_canvas.camera.target[1] == -5.0f);

		project::Project restored;
		test_support::init_project(&restored, mem, dir);
		defer restored.destroy();
		(void)restored.append_card((String)f, { 0.0f, 0.0f });
		canvas::Canvas restored_canvas;
		restored_canvas.init();
		RecoveryResult result;
		assert(restore(&restored, &restored_canvas, null, &result));
		assert(result.restored == 1);
		assert(result.layout);
		assert(restored.cards[0].buffer != null);
		assert(restored.cards[0].buffer.length() == 8);
		assert(restored.cards[0].dirty);
		assert(restored.cards[0].rect.x == 12.0f && restored.cards[0].rect.y == 34.0f);
	};
}

fn void test_checkpoint_clean_clears_recovery_and_saves_workspace()
{
	@pool()
	{
		test_support::reset_workspace();
		defer test_support::reset_workspace();
		test_support::reset_canvas();
		defer test_support::reset_canvas();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "recovery-checkpoint-clean");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir = tmp.path;
		Path f   = tmp.write_text(tmem, "a.c3", "original\n");

		project::Project p;
		test_support::init_project(&p, mem, dir);
		defer p.destroy();
		(void)p.append_card((String)f, { 0.0f, 0.0f });
		p.cards[0].rect = { .x = 44.0f, .y = 55.0f, .width = 300.0f, .height = 200.0f };
		editor::restore_buffer(&p.cards[0], "saved\n", mem);

		canvas::Canvas canvas;
		canvas.init();
		assert(begin(&p));
		assert(journal(&p, &canvas, null));
		assert(available(&p));
		assert(editor::save_buffer(&p.cards[0], mem));
		assert(!p.cards[0].dirty);
		assert(checkpoint(&p, &canvas, null));
		assert(!available(&p));
		assert(!path::exists(test_support::join_path(tmem, dir, ".yun/recovery")));
		assert(path::exists(test_support::join_path(tmem, dir, ".yun/workspace.json")));

		project::Project reopened;
		test_support::init_project(&reopened, mem, dir);
		defer reopened.destroy();
		(void)reopened.append_card((String)f, { 0.0f, 0.0f });
		canvas::Canvas reopened_canvas;
		reopened_canvas.init();
		assert(workspace::load(&reopened, &reopened_canvas, null));
		assert(reopened.cards[0].rect.x == 44.0f && reopened.cards[0].rect.y == 55.0f);
	};
}

fn void test_restore_then_checkpoint_preserves_journal()
{
	@pool()
	{
		test_support::reset_workspace();
		defer test_support::reset_workspace();
		test_support::reset_canvas();
		defer test_support::reset_canvas();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "recovery-restore-checkpoint");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir = tmp.path;
		Path f   = tmp.write_text(tmem, "a.c3", "original\n");

		project::Project p;
		test_support::init_project(&p, mem, dir);
		defer p.destroy();
		(void)p.append_card((String)f, { 0.0f, 0.0f });
		editor::restore_buffer(&p.cards[0], "kept\n", mem);
		canvas::Canvas canvas;
		canvas.init();
		assert(begin(&p));
		assert(journal(&p, &canvas, null));
		assert(available(&p));

		project::Project restored;
		test_support::init_project(&restored, mem, dir);
		defer restored.destroy();
		(void)restored.append_card((String)f, { 0.0f, 0.0f });
		canvas::Canvas restored_canvas;
		restored_canvas.init();
		RecoveryResult result;
		assert(restore(&restored, &restored_canvas, null, &result));
		assert(result.restored == 1);
		assert(restored.cards[0].dirty);
		assert(!available(&restored));
		assert(journal(&restored, &restored_canvas, null));
		assert(available(&restored));
		assert(checkpoint(&restored, &restored_canvas, null));
		assert(available(&restored));

		project::Project rechecked;
		test_support::init_project(&rechecked, mem, dir);
		defer rechecked.destroy();
		(void)rechecked.append_card((String)f, { 0.0f, 0.0f });
		canvas::Canvas rechecked_canvas;
		rechecked_canvas.init();
		RecoveryResult rechecked_result;
		assert(restore(&rechecked, &rechecked_canvas, null, &rechecked_result));
		assert(rechecked_result.restored == 1);
		assert(rechecked.cards[0].buffer != null);
		String text = rechecked.cards[0].buffer.slice(0, rechecked.cards[0].buffer.length(), tmem);
		assert(text.compare_to("kept\n") == 0);
	};
}

fn void test_checkpoint_without_workspace_save_still_preserves_dirty_journal()
{
	@pool()
	{
		test_support::reset_workspace();
		defer test_support::reset_workspace();
		test_support::reset_canvas();
		defer test_support::reset_canvas();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "recovery-checkpoint-no-workspace");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir = tmp.path;
		Path f   = tmp.write_text(tmem, "a.c3", "original\n");

		project::Project p;
		test_support::init_project(&p, mem, dir);
		defer p.destroy();
		(void)p.append_card((String)f, { 0.0f, 0.0f });
		editor::restore_buffer(&p.cards[0], "kept\n", mem);
		canvas::Canvas canvas;
		canvas.init();
		assert(begin(&p));
		assert(checkpoint(&p, &canvas, null, false));
		assert(available(&p));
		assert(!path::exists(test_support::join_path(tmem, dir, ".yun/workspace.json")));
		assert(editor::save_buffer(&p.cards[0], mem));
		assert(checkpoint(&p, &canvas, null, false));
		assert(!available(&p));
		assert(!path::exists(test_support::join_path(tmem, dir, ".yun/workspace.json")));
	};
}