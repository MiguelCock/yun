module yun::imports;

import std::io::path;
import std::thread;
import yun::project;
import yun::test_support;

fn void test_import_full_pipeline_finds_c3_odin_and_js_edges() @test
{
	@pool()
	{
		defer shutdown_queries();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "imports-full-pipeline");
		defer test_support::temp_dir_cleanup(&tmp);
		Path c3_app      = tmp.write_text(tmem, "c3/app.c3", "module app;\nimport app::util;\n");
		Path c3_util     = tmp.write_text(tmem, "c3/util.c3", "module app::util;\n");
		Path odin_main   = tmp.write_text(tmem, "odin/main.odin", "package main\nimport \"shared\"\n");
		Path odin_shared = tmp.write_text(tmem, "odin/shared/shared.odin", "package shared\n");
		Path odin_extra  = tmp.write_text(tmem, "odin/shared/extra.odin", "package shared\n");
		Path js_a        = tmp.write_text(tmem, "js/a.js", "import './b.js';\n");
		Path js_b        = tmp.write_text(tmem, "js/b.js", "");

		project::Project p;
		test_support::init_project(&p, mem, tmp.path);
		defer p.destroy();
		int app_idx    = p.append_card((String)c3_app, { 0.0f, 0.0f });
		int util_idx   = p.append_card((String)c3_util, { 0.0f, 0.0f });
		int odin_idx   = p.append_card((String)odin_main, { 0.0f, 0.0f });
		int shared_idx = p.append_card((String)odin_shared, { 0.0f, 0.0f });
		int extra_idx  = p.append_card((String)odin_extra, { 0.0f, 0.0f });
		int js_a_idx   = p.append_card((String)js_a, { 0.0f, 0.0f });
		int js_b_idx   = p.append_card((String)js_b, { 0.0f, 0.0f });
		p.cards[app_idx].rect = { .x = 0.0f, .y = 0.0f, .width = 240.0f, .height = 160.0f };
		p.cards[util_idx].rect = { .x = 300.0f, .y = 0.0f, .width = 240.0f, .height = 160.0f };
		p.cards[odin_idx].rect = { .x = 600.0f, .y = 0.0f, .width = 240.0f, .height = 160.0f };
		p.cards[shared_idx].rect = { .x = 900.0f, .y = 0.0f, .width = 240.0f, .height = 160.0f };
		p.cards[extra_idx].rect = { .x = 900.0f, .y = 200.0f, .width = 240.0f, .height = 160.0f };
		p.cards[js_a_idx].rect = { .x = 0.0f, .y = 300.0f, .width = 240.0f, .height = 160.0f };
		p.cards[js_b_idx].rect = { .x = 300.0f, .y = 300.0f, .width = 240.0f, .height = 160.0f };
		p.invalidate_bounds();

		ImportIndex index;
		index.init(mem);
		defer index.destroy();
		index.start_scan(&p);
		for (int i = 0; i < 1000 && (index.scanning || index.received < index.pending); i++)
		{
			(void)thread::sleep_ms(2);
			index.pump(&p);
		}
		index.pump(&p);
		assert(!index.scanning);
		assert(index.received >= index.pending);
		index.ensure_edges(&p);
		assert(index.edges.len() == 4);

		bool c3_edge          = false;
		bool odin_shared_edge = false;
		bool odin_extra_edge  = false;
		bool js_edge          = false;
		for (sz i = 0; i < index.edges.len(); i++)
		{
			ImportEdge e = index.edges[i];
			if (e.source_card == app_idx && e.target_card == util_idx) c3_edge = true;
			if (e.source_card == odin_idx && e.target_card == shared_idx) odin_shared_edge = true;
			if (e.source_card == odin_idx && e.target_card == extra_idx) odin_extra_edge = true;
			if (e.source_card == js_a_idx && e.target_card == js_b_idx) js_edge = true;
		}
		assert(c3_edge, "missing C3 import edge");
		assert(odin_shared_edge && odin_extra_edge, "missing Odin package import edges");
		assert(js_edge, "missing JS import edge");
	};
}