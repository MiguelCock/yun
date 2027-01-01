module yun::benchmarks @feat(BENCHMARKING);

import raylib6::rl;
import std::collections::list;
import std::collections::map;
import std::core::dstring;
import std::io::path;
import std::math::geometry;
import tree_sitter;
import yun::highlight;
import yun::imports;
import yun::language;
import yun::markdown;
import yun::project;
import yun::render;
import yun::skin;
import yun::text;
import yun::theme;
import yun::ui;

const int BENCH_CARDS              = 200;
const int BENCH_IMPORT_EDGES       = 64;
const int BENCH_IMPORT_MODULES     = 200;
const int BENCH_IMPORT_LAST_MODULE = BENCH_IMPORT_MODULES - 1;
const String BENCH_IMPORT_SOURCE   = "module bench::import;\nimport bench::other;\n";

project::Project g_bench_project;
bool g_bench_project_ready = false;
int g_bench_counter        = 0;

imports::ImportIndex g_bench_import_routes;
bool g_bench_import_routes_ready = false;

imports::ImportIndex g_bench_import_resolve;
bool g_bench_import_resolve_ready = false;
imports::ImportContext g_bench_import_ctx;
List{String} g_bench_import_roots;
HashMap{String, int} g_bench_import_paths;

text::PieceTable g_bench_table;
highlight::Highlighter* g_bench_highlighter;
List{highlight::Span} g_bench_runs;
bool g_bench_highlight_ready = false;

text::PieceTable g_bench_parse_table;
highlight::Highlighter* g_bench_parse_highlighter;
usz g_bench_parse_offset = 0;
int g_bench_parse_toggle = 0;
bool g_bench_parse_ready = false;

text::PieceTable g_bench_markdown_table;
markdown::View* g_bench_markdown_view;
bool g_bench_markdown_ready  = false;
float g_bench_markdown_width = 420.0f;

macro void ensure_bench_project()
{
	if (!g_bench_project_ready)
	{
		g_bench_project.init(mem);
		int cols            = 15;
		RLVector2 card_size = g_bench_project.default_card_size();
		float cw            = card_size[0] + ui::pxf(32.0f);
		float ch            = card_size[1] + ui::pxf(32.0f);
		for (int k = 0; k < BENCH_CARDS; k++)
		{
			String path = string::format(mem, "/bench/bench_%d.c3", k);
			int index   = g_bench_project.append_card(path, { 0.0f, 0.0f });
			g_bench_project.cards[index].rect = {
				.x = (float)(k % cols) * cw,
				.y = (float)(k / cols) * ch,
				.width = card_size[0],
				.height = card_size[1],
			};
		}
		g_bench_project.invalidate_bounds();
		g_bench_project_ready = true;
	}
}

macro void ensure_bench_highlight()
{
	if (!g_bench_highlight_ready)
	{
		g_bench_runs.init(mem);
		DString src;
		src.init(mem, 8192);
		for (int i = 0; i < 60; i++)
		{
			(void)src.appendf("fn int f%d(int a, int b) { return a + b; } // note\n", i);
		}
		String text = src.str_view().copy(mem);
		src.free();
		g_bench_table.init_from_buffer(mem, text);
		g_bench_highlighter = highlight::create(mem, &g_bench_table, "bench.c3");
		g_bench_highlighter.ensure_parsed();
		g_bench_highlight_ready = true;
	}
}

fn void setup_import_benchmarks() @init
{
	set_benchmark_func_iterations("yun::benchmarks::bench_import_extract_uncached", 100);
}

fn void ensure_bench_import_routes()
{
	if (g_bench_import_routes_ready) return;
	ensure_bench_project();
	g_bench_import_routes.init(mem);
	g_bench_import_routes.refresh_card_paths(&g_bench_project);
	for (int i = 0; i < BENCH_IMPORT_EDGES; i++)
	{
		int target = i + 1;
		List{imports::ImportRef} refs;
		refs.init(mem);
		refs.push(
			{
				.specifier = string::format(mem, "./bench_%d.c3", target),
				.target_path = ((String)g_bench_project.cards[target].path).copy(mem),
				.kind = "import".copy(mem),
				.resolved = true,
				.line = 1,
			}
		);
		g_bench_import_routes.store((String)g_bench_project.cards[i].path, &refs, "", false);
	}
	g_bench_import_routes.ensure_edges(&g_bench_project);
	for (sz i = 0; i < g_bench_import_routes.edges.len(); i++)
	{
		EdgeRoute* route;
		float length;
		(void)g_bench_import_routes.edge_route_cached(
			&g_bench_project,
			&g_bench_import_routes.edges[i],
			i,
			1.0f,
			&route,
			&length
		);
	}
	g_bench_import_routes_ready = true;
}

fn void ensure_bench_import_resolve()
{
	if (g_bench_import_resolve_ready) return;
	g_bench_import_resolve.allocator = mem;
	g_bench_import_resolve.files.init(mem);
	g_bench_import_resolve.file_index.init(mem);
	g_bench_import_resolve.module_heads.init(mem);
	g_bench_import_resolve.module_tails.init(mem);
	g_bench_import_resolve.module_next.init(mem);
	g_bench_import_resolve.module_index_valid = false;
	for (int i = 0; i < BENCH_IMPORT_MODULES; i++)
	{
		List{imports::ImportRef} refs;
		refs.init(mem);
		g_bench_import_resolve.store(
			string::format(mem, "/bench/project/src/mod_%d.c3", i),
			&refs,
			string::format(mem, "bench::mod_%d", i),
			false
		);
	}
	g_bench_import_resolve.ensure_module_index();

	g_bench_import_ctx.root = (Path)"/bench/project".copy(mem);
	g_bench_import_ctx.ts_paths.init(mem);
	g_bench_import_ctx.psr4.init(mem);
	g_bench_import_ctx.hs_sources.init(mem);
	g_bench_import_paths.init(mem);
	g_bench_import_roots.init(mem);
	imports::roots_for(mem, (String)g_bench_import_ctx.root, "/bench/project/src/main.c3", &g_bench_import_roots);
	g_bench_import_resolve_ready = true;
}

fn void bench_hit_test() @benchmark
{
	ensure_bench_project();
	g_bench_counter++;
	RLVector2 point = {
		.x = (float)(g_bench_counter * 37 % 4000),
		.y = (float)(g_bench_counter * 91 % 4000),
	};
	(void)g_bench_project.hit_test(point);
}

fn void bench_content_bounds_cached() @benchmark
{
	ensure_bench_project();
	Rect out;
	(void)g_bench_project.content_bounds(&out);
}

fn void bench_content_bounds_uncached() @benchmark
{
	ensure_bench_project();
	g_bench_project.invalidate_bounds();
	Rect out;
	(void)g_bench_project.content_bounds(&out);
}

fn void bench_runs_for_line() @benchmark
{
	ensure_bench_highlight();
	usz lines = g_bench_table.line_count();
	g_bench_highlighter.begin_runs();
	for (usz line = 0; line + 1 < lines; line++)
	{
		usz start = g_bench_table.line_start(line);
		usz end   = g_bench_table.line_start(line + 1);
		g_bench_highlighter.runs_for_line(start, end, &g_bench_runs);
	}
}

fn void bench_import_edge_routes_uncached() @benchmark
{
	ensure_bench_import_routes();
	EdgeRoute route;
	int total = 0;
	for (sz i = 0; i < g_bench_import_routes.edges.len(); i++)
	{
		if (imports::edge_route(&g_bench_project, &g_bench_import_routes.edges[i], 1.0f, &route))
		{
			total += route.count + (int)imports::route_length(&route);
		}
	}
	g_bench_counter += total;
}

fn void bench_import_edge_routes_cached() @benchmark
{
	ensure_bench_import_routes();
	int total = 0;
	for (sz i = 0; i < g_bench_import_routes.edges.len(); i++)
	{
		EdgeRoute* route;
		float length;
		if (g_bench_import_routes.edge_route_cached(
			&g_bench_project,
			&g_bench_import_routes.edges[i],
			i,
			1.0f,
			&route,
			&length
		))
		{
			total += route.count + (int)length;
		}
	}
	g_bench_counter += total;
}

fn void bench_import_extract_uncached() @benchmark
{
	@pool()
	{
		List{imports::ImportRef} refs;
		refs.init(tmem);
		String module_name = "";
		bool is_test       = false;
		TSParser* parser   = tree_sitter::ts_parser_new();
		if (parser && tree_sitter::ts_parser_set_language(parser, language::grammar_language(language::Language.C3)))
		{
			TSQuery* import_query = imports::make_query(
				language::Language.C3,
				language::import_query_text(language::Language.C3)
			);
			TSQuery* module_query = imports::make_query(
				language::Language.C3,
				language::module_query_text(language::Language.C3)
			);
			imports::extract_imports(
				tmem,
				parser,
				import_query,
				module_query,
				BENCH_IMPORT_SOURCE,
				&refs,
				&module_name,
				&is_test
			);
			if (import_query) tree_sitter::ts_query_delete(import_query);
			if (module_query) tree_sitter::ts_query_delete(module_query);
		}
		if (parser) tree_sitter::ts_parser_delete(parser);
		g_bench_counter += (int)refs.len() + (is_test ? 1 : 0);
	};
}

fn void bench_import_extract_cached() @benchmark
{
	@pool()
	{
		List{imports::ImportRef} refs;
		refs.init(tmem);
		String module_name = "";
		bool is_test       = false;
		imports::import_extract_source(tmem, language::Language.C3, BENCH_IMPORT_SOURCE, &refs, &module_name, &is_test);
		g_bench_counter += (int)refs.len() + (is_test ? 1 : 0);
	};
}

fn void bench_import_resolve_linear() @benchmark
{
	ensure_bench_import_resolve();
	@pool()
	{
		List{String} targets;
		targets.init(tmem);
		bool ok = imports::resolve_import(
			&g_bench_import_ctx,
			g_bench_import_roots.entries[0:g_bench_import_roots.len()],
			&g_bench_import_paths,
			g_bench_import_resolve.files.entries[0:g_bench_import_resolve.files.len()],
			tmem,
			"/bench/project/src/main.c3",
			string::format(tmem, "bench::mod_%d", BENCH_IMPORT_LAST_MODULE),
			"import",
			false,
			&targets
		);
		if (ok) g_bench_counter += (int)targets.len();
	};
}

fn void bench_import_resolve_indexed() @benchmark
{
	ensure_bench_import_resolve();
	@pool()
	{
		List{String} targets;
		targets.init(tmem);
		bool ok = imports::resolve_import_with_index(
			&g_bench_import_ctx,
			g_bench_import_roots.entries[0:g_bench_import_roots.len()],
			&g_bench_import_paths,
			g_bench_import_resolve.files.entries[0:g_bench_import_resolve.files.len()],
			&g_bench_import_resolve,
			tmem,
			"/bench/project/src/main.c3",
			string::format(tmem, "bench::mod_%d", BENCH_IMPORT_LAST_MODULE),
			"import",
			false,
			&targets
		);
		if (ok) g_bench_counter += (int)targets.len();
	};
}

fn void bench_skin_budget_plan() @benchmark
{
	int total = 0;
	for (int i = 0; i < 16; i++)
	{
		int active = 1 + i % 14;
		total += skin::frame_limit_for_asset(1024, 1024, 120, active);
		total += (int)skin::frames_memory_bytes(512, 512, active);
	}
	g_bench_counter += total;
}

macro void ensure_bench_parse()
{
	if (!g_bench_parse_ready)
	{
		DString src;
		src.init(mem, 4096);
		for (int i = 0; i < 10; i++)
		{
			(void)src.appendf("fn int p%d(int a, int b) { return a + b; } // note\n", i);
		}
		String source = src.str_view().copy(mem);
		src.free();
		g_bench_parse_table.init_from_buffer(mem, source);
		g_bench_parse_offset = g_bench_parse_table.line_start(0) + 8;
		g_bench_parse_highlighter = highlight::create(mem, &g_bench_parse_table, "parse.c3");
		g_bench_parse_highlighter.ensure_parsed();
		g_bench_parse_ready = true;
	}
}

fn void bench_highlight_parse() @benchmark
{
	ensure_bench_parse();
	if (g_bench_parse_toggle == 0)
	{
		(void)g_bench_parse_table.insert(g_bench_parse_offset, "x");
	}
	else
	{
		(void)g_bench_parse_table.delete(g_bench_parse_offset, 1);
	}
	g_bench_parse_toggle ^= 1;
	g_bench_parse_highlighter.mark_dirty();
	g_bench_parse_highlighter.ensure_parsed();
}

macro void ensure_bench_markdown()
{
	if (!g_bench_markdown_ready)
	{
		DString src;
		src.init(mem, 8192);
		(void)src.append_string("# Benchmark document\n\n");
		for (int i = 0; i < 16; i++)
		{
			(void)src.appendf(
				"Paragraph %d with **strong**, *emphasis*, `code`, and [a link](https://example.com/%d).\n\n",
				i,
				i
			);
			(void)src.appendf("- item %d\n- second item with `inline code`\n\n", i);
			if (i % 4 == 0)
			{
				(void)src.append_string("```c\nint value = 42; // code\nreturn value + 1;\n```\n\n");
			}
		}
		(void)src.append_string("| Name | Type |\n| --- | --- |\n| x | i32 |\n\n> quoted text\n");
		String source = src.str_view().copy(mem);
		src.free();
		g_bench_markdown_table.init_from_buffer(mem, source);
		g_bench_markdown_view = markdown::view_create(mem);
		markdown::view_ensure(
			g_bench_markdown_view,
			&g_bench_markdown_table,
			g_bench_markdown_width,
			8.0f,
			16.0f,
			20.0f
		);
		g_bench_markdown_ready = true;
	}
}

fn void bench_markdown_relayout() @benchmark
{
	ensure_bench_markdown();
	g_bench_markdown_width = g_bench_markdown_width == 420.0f ? 424.0f : 420.0f;
	markdown::view_ensure(g_bench_markdown_view, &g_bench_markdown_table, g_bench_markdown_width, 8.0f, 16.0f, 20.0f);
}

fn void bench_glass_surface_params_validate() @benchmark
{
	Theme* t  = theme::current();
	Rect r    = { .x = 20.0f, .y = 30.0f, .width = 420.0f, .height = 260.0f };
	int total = 0;
	for (int i = 0; i < 8; i++)
	{
		r.x = 20.0f + (float)(i % 4);
		render::RenderGlassParams params = ui::glass_surface_params(r, 10.0f, ui::GlassMode.LIQUID, t.panel_bg);
		render::RenderError error;
		if (render::render_glass_validate_params(params, &error)) total++;
		render::RenderMaterialParams material = {
			.rect = r,
			.radius = 10.0f,
			.color = t.glass_tint,
			.edge_color = t.glass_edge,
			.blur_radius = 12.0f,
			.refraction = 4.0f,
			.edge_highlight = 0.6f,
		};
		if (render::render_material_params_valid(render::RenderMaterialKind.GLASS_BACKDROP, material)) total++;
	}
	g_bench_counter += total;
}