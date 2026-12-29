module yun::language;

const LanguageSpec[] SHADER_LANGUAGES = {
	{
		.name = "glsl",
		.extensions = { ".glsl", ".vert", ".frag", ".geom", ".tesc", ".tese", ".comp" },
		.lib = "tree-sitter-glsl",
		.symbol = "tree_sitter_glsl",
		.highlights_path = "lib/tree_sitter_glsl.c3l/queries/highlights.scm",
		.injections_path = "",
		.import_query = "(preproc_include path: (_) @path)",
		.module_query = "",
		.symbols_query = "(function_definition declarator: (function_declarator declarator: (identifier) @function))\n"
			"(struct_specifier name: (type_identifier) @type)\n"
			"(enum_specifier name: (type_identifier) @enum)\n"
			"(type_definition declarator: (type_identifier) @type)",
	},
	{
		.name = "hlsl",
		.extensions = { ".hlsl", ".hlsli", ".fx", ".fxh" },
		.lib = "tree-sitter-hlsl",
		.symbol = "tree_sitter_hlsl",
		.highlights_path = "lib/tree_sitter_hlsl.c3l/queries/highlights.scm",
		.injections_path = "",
		.import_query = "(preproc_include path: (_) @path)",
		.module_query = "",
		.symbols_query = "(function_definition declarator: (function_declarator declarator: (identifier) @function))\n"
			"(struct_specifier name: (type_identifier) @type)\n"
			"(enum_specifier name: (type_identifier) @enum)\n"
			"(type_definition declarator: (type_identifier) @type)",
	},
	{
		.name = "wgsl",
		.extensions = { ".wgsl" },
		.lib = "tree-sitter-wgsl",
		.symbol = "tree_sitter_wgsl",
		.highlights_path = "lib/tree_sitter_wgsl.c3l/queries/highlights.scm",
		.injections_path = "",
		.import_query = "",
		.module_query = "",
		.symbols_query = "(function_declaration name: (identifier) @function)\n"
			"(struct_declaration name: (identifier) @type)\n"
			"(type_alias_declaration (identifier) @type)",
	},
	{
		.name = "slang",
		.extensions = { ".slang" },
		.lib = "tree-sitter-slang",
		.symbol = "tree_sitter_slang",
		.highlights_path = "lib/tree_sitter_slang.c3l/queries/highlights.scm",
		.injections_path = "",
		.import_query = "(preproc_include path: (_) @path)\n"
			"(import_statement \"import\" @kind) @path\n"
			"(import_declaration \"import\" @kind header: (string_literal) @path)\n"
			"(import_declaration \"import\" @kind header: (system_lib_string) @path)",
		.module_query = "",
		.symbols_query = "(function_definition declarator: (function_declarator declarator: (identifier) @function))\n"
			"(struct_specifier name: (type_identifier) @type)\n"
			"(enum_specifier name: (type_identifier) @enum)\n"
			"(type_definition declarator: (type_identifier) @type)",
	},
	{
		.name = "metal",
		.extensions = { ".metal" },
		.lib = "tree-sitter-metal",
		.symbol = "tree_sitter_msl",
		.highlights_path = "lib/tree_sitter_metal.c3l/queries/highlights.scm",
		.injections_path = "lib/tree_sitter_metal.c3l/queries/injections.scm",
		.import_query = "(preproc_include path: (_) @path)",
		.module_query = "",
		.symbols_query = "(function_definition declarator: (function_declarator declarator: (identifier) @function))\n"
			"(struct_specifier name: (type_identifier) @type)\n"
			"(enum_specifier name: (type_identifier) @enum)\n"
			"(type_definition declarator: (type_identifier) @type)",
	},
};