module yun::imports @test;

import std::collections::list;
import std::io::path;
import std::math;
import yun::project;

fn void test_importers_of()
{
	@pool()
	{
		ImportIndex index;
		index.files.init(tmem);

		CardImports a;
		a.path = "/a.c3".copy(tmem);
		a.module_name = "a".copy(tmem);
		a.is_test = false;
		a.imports.init(tmem);
		a.imports.push(
			{
				.specifier = "/b.c3".copy(tmem),
				.target_path = "/b.c3".copy(tmem),
				.kind = "import".copy(tmem),
				.resolved = true,
				.line = 3,
				.column = 8,
			}
		);
		index.files.push(a);

		CardImports b;
		b.path = "/b.c3".copy(tmem);
		b.module_name = "b".copy(tmem);
		b.is_test = false;
		b.imports.init(tmem);
		b.imports.push(
			{
				.specifier = "/c.c3".copy(tmem),
				.target_path = "/c.c3".copy(tmem),
				.kind = "import".copy(tmem),
				.resolved = true,
				.line = 1,
				.column = 0,
			}
		);
		b.imports.push(
			{
				.specifier = "missing".copy(tmem),
				.target_path = "/d.c3".copy(tmem),
				.kind = "import".copy(tmem),
				.resolved = false,
				.line = 2,
				.column = 0,
			}
		);
		index.files.push(b);

		List{ImporterRef} out;
		out.init(tmem);

		index.importers_of("/b.c3", &out);
		assert(out.len() == 1);
		assert(out[0].file == 0);
		assert(out[0].ref == 0);

		index.importers_of("/c.c3", &out);
		assert(out.len() == 1);
		assert(out[0].file == 1);
		assert(out[0].ref == 0);

		index.importers_of("/d.c3", &out);
		assert(out.len() == 0);

		out.free();
	};
}

fn void test_internal_edges_are_file_to_file()
{
	@pool()
	{
		project::Project p;
		p.init(mem);
		if (p.root.len) p.root.free(mem);
		p.root = (Path)"/root".copy(mem);
		int src = p.add_folder("/root/src", project::ROOT_FOLDER);
		(void)p.add_folder("/root/src/deep", src);
		(void)p.add_folder("/root/lib", project::ROOT_FOLDER);

		int a          = p.append_card("/root/src/a.ts", { 0.0f, 0.0f });
		int b          = p.append_card("/root/src/b.ts", { 0.0f, 0.0f });
		int c          = p.append_card("/root/src/deep/c.ts", { 0.0f, 0.0f });
		int x          = p.append_card("/root/lib/x.ts", { 0.0f, 0.0f });
		int y          = p.append_card("/root/lib/y.ts", { 0.0f, 0.0f });
		int index_card = p.append_card("/root/lib/index.ts", { 0.0f, 0.0f });

		ImportIndex index;
		index.init(mem);
		index.refresh_card_paths(&p);

		List{ImportRef} refs_a;
		refs_a.init(mem);
		refs_a.push(
			{
				.specifier = "./x".copy(mem),
				.target_path = "/root/lib/x.ts".copy(mem),
				.kind = "import".copy(mem),
				.resolved = true,
				.line = 0,
			}
		);
		refs_a.push(
			{
				.specifier = "./x".copy(mem),
				.target_path = "/root/lib/x.ts".copy(mem),
				.kind = "import".copy(mem),
				.resolved = true,
				.line = 1,
			}
		);
		refs_a.push(
			{
				.specifier = "./y".copy(mem),
				.target_path = "/root/lib/y.ts".copy(mem),
				.kind = "import".copy(mem),
				.resolved = true,
				.line = 2,
			}
		);
		index.store("/root/src/a.ts", &refs_a, "", false);

		List{ImportRef} refs_b;
		refs_b.init(mem);
		refs_b.push(
			{
				.specifier = "./y".copy(mem),
				.target_path = "/root/lib/y.ts".copy(mem),
				.kind = "import".copy(mem),
				.resolved = true,
				.line = 0,
			}
		);
		refs_b.push({ .specifier = "react".copy(mem), .kind = "import".copy(mem), .line = 1 });
		index.store("/root/src/b.ts", &refs_b, "", false);

		List{ImportRef} refs_c;
		refs_c.init(mem);
		refs_c.push(
			{
				.specifier = "./components".copy(mem),
				.target_path = "/root/lib/index.ts".copy(mem),
				.kind = "import".copy(mem),
				.resolved = true,
				.line = 0,
			}
		);
		index.store("/root/src/deep/c.ts", &refs_c, "", false);

		List{ImportEdge} edges;
		edges.init(tmem);
		index.build_edges(&p, &edges);
		assert(edges.len() == 4);
		int total = 0;
		for (sz i = 0; i < edges.len(); i++)
		{
			ImportEdge edge = edges[i];
			assert(edge.target_card >= 0);
			assert(edge.target_card != edge.source_card);
			total += edge.count;
			if (edge.source_card == a && edge.target_card == x)
			{
				assert(edge.count == 2);
				assert(edge.label.compare_to("./x") == 0);
			}
			if (edge.source_card == b) assert(edge.target_card == y);
		}
		assert(total == 5);

		ImportHit hit = { .valid = true, .source = a, .ref_index = 0 };
		List{ImporterRef} group;
		group.init(tmem);
		index.collect_group(&p, hit, &group);
		assert(group.len() == 2);
		for (sz i = 0; i < group.len(); i++)
		{
			assert(group[i].file == 0);
			assert(group[i].ref < 3);
		}

		ImportEdge a_x = { .source_card = a, .target_card = x, .count = 1 };
		ImportEdge b_y = { .source_card = b, .target_card = y, .count = 1 };
		p.cards[a].rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f };
		p.cards[x].rect = { .x = 200.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f };
		Rect src_visible = { .x = -10.0f, .y = -10.0f, .width = 320.0f, .height = 100.0f };
		assert(edge_visible(&p, &a_x, src_visible));
		p.folders[src].collapsed = true;
		assert(!edge_visible(&p, &a_x, src_visible));
		p.folders[src].collapsed = false;

		assert(edge_related(&a_x, a));
		assert(!edge_related(&a_x, b));
		p.cards[a].rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f };
		p.cards[b].rect = { .x = 500.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f };
		p.cards[x].rect = { .x = 200.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f };
		p.cards[y].rect = { .x = 700.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f };
		Rect visible = { .x = -10.0f, .y = -10.0f, .width = 320.0f, .height = 100.0f };
		assert(edge_visible(&p, &a_x, visible));
		assert(!edge_visible(&p, &b_y, visible));
		(void)c;
		(void)index_card;

		edges.free();
		index.destroy();
		p.destroy();
	};
}

fn void test_focus_keeps_cached_edges()
{
	@pool()
	{
		project::Project p;
		p.init(mem);
		if (p.root.len) p.root.free(mem);
		p.root = (Path)"/root".copy(mem);
		int a = p.append_card("/root/a.ts", { 0.0f, 0.0f });
		int b = p.append_card("/root/b.ts", { 100.0f, 0.0f });

		ImportIndex index;
		index.init(mem);
		index.refresh_card_paths(&p);
		List{ImportRef} refs;
		refs.init(mem);
		refs.push(
			{
				.specifier = "./b".copy(mem),
				.target_path = "/root/b.ts".copy(mem),
				.kind = "import".copy(mem),
				.resolved = true,
			}
		);
		index.store("/root/a.ts", &refs, "", false);
		index.ensure_edges(&p);
		assert(index.edges.len() == 1);
		assert(index.edges[0].source_card == a);
		assert(index.edges[0].target_card == b);

		int focused = p.focus(a);
		assert(focused == 0);
		index.ensure_edges(&p);
		assert(index.edges.len() == 1);
		assert(index.edges[0].source_card == focused);
		assert(index.edges[0].target_card == p.find_card("/root/b.ts"));

		index.destroy();
		p.destroy();
	};
}

fn void test_import_module_index_resolution_and_invalidation()
{
	@pool()
	{
		project::Project p;
		p.init(mem);
		defer p.destroy();
		if (p.root.len) p.root.free(mem);
		p.root = (Path)"/root".copy(mem);
		(void)p.append_card("/root/a.c3", { 0.0f, 0.0f });
		(void)p.append_card("/root/b.c3", { 0.0f, 0.0f });
		(void)p.append_card("/root/c.c3", { 0.0f, 0.0f });

		ImportIndex index;
		index.init(mem);
		defer index.destroy();
		index.refresh_card_paths(&p);

		List{ImportRef} refs_a;
		refs_a.init(mem);
		refs_a.push({ .specifier = "app::util".copy(mem), .kind = "import".copy(mem), .line = 1 });
		index.store("/root/a.c3", &refs_a, "app::app".copy(mem), false);

		List{ImportRef} refs_b;
		refs_b.init(mem);
		index.store("/root/b.c3", &refs_b, "app::util".copy(mem), false);

		List{ImportRef} refs_c;
		refs_c.init(mem);
		index.store("/root/c.c3", &refs_c, "app::util".copy(mem), true);

		CardImports[] all_files = index.files.entries[0:index.files.len()];
		index.resolve_file(&p, all_files, &index.files[0]);
		assert(index.files[0].imports.len() == 1);
		assert(index.files[0].imports[0].target_path.compare_to("/root/b.c3") == 0);

		List{ImportRef} refs_b_new;
		refs_b_new.init(mem);
		index.store("/root/b.c3", &refs_b_new, "app::new".copy(mem), false);
		index.resolve_file(&p, all_files, &index.files[0]);
		assert(index.files[0].imports.len() == 1);
		assert(!index.files[0].imports[0].resolved);
		assert(index.files[0].imports[0].target_path.len == 0);

		List{ImportRef} refs_a_new;
		refs_a_new.init(mem);
		refs_a_new.push({ .specifier = "app::new".copy(mem), .kind = "import".copy(mem), .line = 2 });
		index.store("/root/a.c3", &refs_a_new, "app::app".copy(mem), false);
		index.resolve_file(&p, all_files, &index.files[0]);
		assert(index.files[0].imports.len() == 1);
		assert(index.files[0].imports[0].target_path.compare_to("/root/b.c3") == 0);
	};
}

fn void test_import_resolution_is_idempotent()
{
	@pool()
	{
		project::Project p;
		p.init(mem);
		defer p.destroy();
		if (p.root.len) p.root.free(mem);
		p.root = (Path)"/root".copy(mem);
		(void)p.append_card("/root/a.c3", { 0.0f, 0.0f });
		(void)p.append_card("/root/b.c3", { 0.0f, 0.0f });
		(void)p.append_card("/root/c.c3", { 0.0f, 0.0f });
		(void)p.append_card("/root/d.c3", { 0.0f, 0.0f });
		(void)p.append_card("/root/t.c3", { 0.0f, 0.0f });

		ImportIndex index;
		index.init(mem);
		defer index.destroy();
		index.refresh_card_paths(&p);

		List{ImportRef} refs_a;
		refs_a.init(mem);
		refs_a.push(
			{
				.specifier = "app::util".copy(mem),
				.kind = "import".copy(mem),
				.line = 1,
				.column = 0,
			}
		);
		index.store("/root/a.c3", &refs_a, "app::app".copy(mem), false);

		List{ImportRef} refs_b;
		refs_b.init(mem);
		index.store("/root/b.c3", &refs_b, "app::util".copy(mem), false);
		List{ImportRef} refs_c;
		refs_c.init(mem);
		index.store("/root/c.c3", &refs_c, "app::util".copy(mem), false);
		List{ImportRef} refs_d;
		refs_d.init(mem);
		index.store("/root/d.c3", &refs_d, "app::util".copy(mem), false);
		List{ImportRef} refs_t;
		refs_t.init(mem);
		index.store("/root/t.c3", &refs_t, "app::util".copy(mem), true);

		CardImports[] all_files = index.files.entries[0:index.files.len()];
		for (int pass = 0; pass < 4; pass++)
		{
			index.resolve_file(&p, all_files, &index.files[0]);
			assert(index.files[0].imports.len() == 3);
			bool found_b = false;
			bool found_c = false;
			bool found_d = false;
			for (sz r = 0; r < index.files[0].imports.len(); r++)
			{
				ImportRef ref = index.files[0].imports[r];
				assert(ref.resolved);
				if (ref.target_path.compare_to("/root/b.c3") == 0) found_b = true;
				if (ref.target_path.compare_to("/root/c.c3") == 0) found_c = true;
				if (ref.target_path.compare_to("/root/d.c3") == 0) found_d = true;
			}
			assert(found_b && found_c && found_d);
		}
	};
}