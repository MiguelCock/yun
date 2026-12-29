module yun::language;

struct LspSpec
{
	String id;
	String[] extensions;
	String command;
}

const LspSpec[] LSP_LANGUAGES = {
	{
		.id = "c3",
		.extensions = { ".c3", ".c3i" },
		.command = "c3lsp",
	},
	{
		.id = "c",
		.extensions = { ".c", ".h" },
		.command = "clangd",
	},
	{
		.id = "cpp",
		.extensions = { ".cpp", ".cc", ".cxx", ".hpp", ".hh", ".hxx" },
		.command = "clangd",
	},
	{
		.id = "python",
		.extensions = { ".py" },
		.command = "pyright-langserver --stdio",
	},
	{
		.id = "javascript",
		.extensions = { ".js", ".mjs", ".cjs", ".jsx" },
		.command = "typescript-language-server --stdio",
	},
	{
		.id = "typescript",
		.extensions = { ".ts", ".tsx", ".mts", ".cts" },
		.command = "typescript-language-server --stdio",
	},
	{
		.id = "go",
		.extensions = { ".go" },
		.command = "gopls",
	},
	{
		.id = "rust",
		.extensions = { ".rs" },
		.command = "rust-analyzer",
	},
	{
		.id = "zig",
		.extensions = { ".zig", ".zon" },
		.command = "zls",
	},
	{
		.id = "odin",
		.extensions = { ".odin" },
		.command = "ols",
	},
	{
		.id = "v",
		.extensions = { ".v" },
		.command = "v-analyzer",
	},
	{
		.id = "nim",
		.extensions = { ".nim", ".nims" },
		.command = "nimlangserver",
	},
	{
		.id = "java",
		.extensions = { ".java" },
		.command = "jdtls",
	},
	{
		.id = "kotlin",
		.extensions = { ".kt", ".kts" },
		.command = "kotlin-language-server",
	},
	{
		.id = "scala",
		.extensions = { ".scala", ".sc", ".sbt" },
		.command = "metals",
	},
	{
		.id = "csharp",
		.extensions = { ".cs" },
		.command = "csharp-ls",
	},
	{
		.id = "css",
		.extensions = { ".css" },
		.command = "vscode-css-language-server --stdio",
	},
	{
		.id = "html",
		.extensions = { ".html", ".htm" },
		.command = "vscode-html-language-server --stdio",
	},
	{
		.id = "lua",
		.extensions = { ".lua" },
		.command = "lua-language-server",
	},
	{
		.id = "php",
		.extensions = { ".php" },
		.command = "intelephense --stdio",
	},
	{
		.id = "ruby",
		.extensions = { ".rb" },
		.command = "ruby-lsp",
	},
	{
		.id = "r",
		.extensions = { ".r", ".R" },
		.command = "R --no-echo -e \"languageserver::run()\"",
	},
	{
		.id = "julia",
		.extensions = { ".jl" },
		.command = "julia --startup-file=no --history-file=no -e \"using LanguageServer; LanguageServer.runserver()\"",
	},
	{
		.id = "haskell",
		.extensions = { ".hs" },
		.command = "haskell-language-server-wrapper --lsp",
	},
	{
		.id = "gleam",
		.extensions = { ".gleam" },
		.command = "gleam lsp",
	},
	{
		.id = "erlang",
		.extensions = { ".erl", ".hrl" },
		.command = "elp server",
	},
	{
		.id = "elixir",
		.extensions = { ".ex", ".exs" },
		.command = "elixir-ls",
	},
	{
		.id = "dart",
		.extensions = { ".dart" },
		.command = "dart language-server --protocol=lsp",
	},
	{
		.id = "markdown",
		.extensions = { ".md", ".markdown" },
		.command = "marksman server",
	},
	{
		.id = "sol",
		.extensions = { ".sol" },
		.command = "sol lsp",
	},
	{
		.id = "glsl",
		.extensions = { ".glsl", ".vert", ".frag", ".geom", ".tesc", ".tese", ".comp" },
		.command = "glsl_analyzer",
	},
	{
		.id = "hlsl",
		.extensions = { ".hlsl", ".hlsli", ".fx", ".fxh" },
		.command = "shader-language-server --hlsl --stdio",
	},
	{
		.id = "wgsl",
		.extensions = { ".wgsl" },
		.command = "wgsl-analyzer",
	},
	{
		.id = "slang",
		.extensions = { ".slang" },
		.command = "slangd",
	},
	{
		.id = "metal",
		.extensions = { ".metal" },
		.command = "metal-analyzer",
	},
};

fn String lsp_for_path(String path)
{
	String ext = path_extension(path);
	if (ext.len == 0) return "";
	foreach (LspSpec spec : LSP_LANGUAGES)
	{
		foreach (String candidate : spec.extensions)
		{
			if (ext.compare_to(candidate) == 0) return spec.id;
		}
	}
	return "";
}

fn String lsp_command(String id)
{
	foreach (LspSpec spec : LSP_LANGUAGES)
	{
		if (spec.id.compare_to(id) == 0) return spec.command;
	}
	return "";
}