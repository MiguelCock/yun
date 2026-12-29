module yun::language;

const LanguageSpec[] PROGRAMMING_LANGUAGES = {
	{ },
	{
		.name = "c3",
		.extensions = { ".c3", ".c3i" },
		.lib = "tree-sitter-c3",
		.symbol = "tree_sitter_c3",
		.highlights_path = "lib/tree_sitter_c3.c3l/queries/highlights.scm",
		.injections_path = "lib/tree_sitter_c3.c3l/queries/injections.scm",
		.import_query = "(import_declaration (import_path (path_ident) @path))",
		.module_query = "(module_declaration) @module",
		.symbols_query = "(func_definition (func_header name: (ident) @function))\n"
			"(func_declaration (func_header name: (ident) @function))\n"
			"(macro_declaration (macro_header name: (_) @function))\n"
			"(struct_declaration name: (type_ident) @type)\n"
			"(interface_declaration name: (type_ident) @type)\n"
			"(bitstruct_declaration name: (type_ident) @type)\n"
			"(typedef_declaration name: (type_ident) @type)\n"
			"(enum_declaration name: (type_ident) @enum)\n"
			"(constdef_declaration name: (type_ident) @const)",
	},
	{
		.name = "c",
		.extensions = { ".c", ".h" },
		.lib = "tree-sitter-c",
		.symbol = "tree_sitter_c",
		.highlights_path = "lib/tree_sitter_c.c3l/queries/highlights.scm",
		.import_query = "(preproc_include path: (_) @path)",
		.module_query = "",
		.symbols_query = "(function_definition declarator: (function_declarator declarator: (identifier) @function))\n"
			"(struct_specifier name: (type_identifier) @type)\n"
			"(enum_specifier name: (type_identifier) @enum)\n"
			"(type_definition declarator: (type_identifier) @type)\n"
			"(declaration declarator: (init_declarator declarator: (identifier) @variable))\n"
			"(declaration declarator: (identifier) @variable)",
	},
	{
		.name = "python",
		.extensions = { ".py" },
		.lib = "tree-sitter-python",
		.symbol = "tree_sitter_python",
		.highlights_path = "lib/tree_sitter_python.c3l/queries/highlights.scm",
		.import_query = "(import_statement name: (dotted_name) @path)\n"
			"(import_statement name: (aliased_import (dotted_name) @path))\n"
			"(import_from_statement module_name: (dotted_name) @path)\n"
			"(import_from_statement module_name: (relative_import) @path)\n"
			"(import_from_statement module_name: (relative_import) @prefix name: (dotted_name) @path)",
		.module_query = "",
		.symbols_query = "(function_definition name: (identifier) @function)\n"
			"(class_definition name: (identifier) @class)",
	},
	{
		.name = "javascript",
		.extensions = { ".js", ".mjs", ".cjs", ".jsx" },
		.lib = "tree-sitter-javascript",
		.symbol = "tree_sitter_javascript",
		.highlights_path = "lib/tree_sitter_javascript.c3l/queries/highlights.scm",
		.injections_path = "lib/tree_sitter_javascript.c3l/queries/injections.scm",
		.import_query = "(import_statement source: (string) @path)\n"
			"(export_statement source: (string) @path)\n"
			"(call_expression function: (identifier) @fn arguments: (arguments (string) @path))\n"
			"(call_expression function: (identifier) @fn arguments: (arguments (template_string) @path))\n"
			"(call_expression function: (import) @fn arguments: (arguments (string) @path))\n"
			"(call_expression function: (import) @fn arguments: (arguments (template_string) @path))",
		.module_query = "",
		.symbols_query = "(function_declaration name: (identifier) @function)\n"
			"(class_declaration name: (identifier) @class)\n"
			"(method_definition name: (property_identifier) @method)\n"
			"(variable_declarator name: (identifier) @variable)",
	},
	{
		.name = "go",
		.extensions = { ".go" },
		.lib = "tree-sitter-go",
		.symbol = "tree_sitter_go",
		.highlights_path = "lib/tree_sitter_go.c3l/queries/highlights.scm",
		.import_query = "(import_spec path: (interpreted_string_literal) @path)\n"
			"(import_spec path: (raw_string_literal) @path)",
		.module_query = "",
		.symbols_query = "(function_declaration name: (identifier) @function)\n(method_declaration name: (field_identifier) @method)\n(type_declaration (type_spec name: (type_identifier) @type))\n(const_declaration (const_spec name: (identifier) @const))\n(var_declaration (var_spec name: (identifier) @variable))",
	},
	{
		.name = "rust",
		.extensions = { ".rs" },
		.lib = "tree-sitter-rust",
		.symbol = "tree_sitter_rust",
		.highlights_path = "lib/tree_sitter_rust.c3l/queries/highlights.scm",
		.import_query = "(mod_item name: (identifier) @path !body)\n(use_declaration argument: (_) @path)",
		.module_query = "",
		.symbols_query = "(function_item name: (identifier) @function)\n(struct_item name: (type_identifier) @class)\n(enum_item name: (type_identifier) @enum)\n(trait_item name: (type_identifier) @type)\n(type_item name: (type_identifier) @type)\n(const_item name: (identifier) @const)\n(static_item name: (identifier) @const)",
	},
	{
		.name = "zig",
		.extensions = { ".zig", ".zon" },
		.lib = "tree-sitter-zig",
		.symbol = "tree_sitter_zig",
		.highlights_path = "lib/tree_sitter_zig.c3l/queries/highlights.scm",
		.injections_path = "lib/tree_sitter_zig.c3l/queries/injections.scm",
		.import_query = "(builtin_function (builtin_identifier) @fn (arguments (string) @path))",
		.module_query = "",
		.symbols_query = "(function_declaration name: (identifier) @function)\n(variable_declaration (identifier) @variable)\n(container_field name: (identifier) @variable)",
	},
	{
		.name = "odin",
		.extensions = { ".odin" },
		.lib = "tree-sitter-odin",
		.symbol = "tree_sitter_odin",
		.highlights_path = "lib/tree_sitter_odin.c3l/queries/highlights.scm",
		.injections_path = "lib/tree_sitter_odin.c3l/queries/injections.scm",
		.import_query = "(import_declaration (string) @path)",
		.module_query = "",
		.symbols_query = "(procedure_declaration (identifier) @function)\n(struct_declaration (identifier) @type)\n(enum_declaration (identifier) @enum)",
	},
	{
		.name = "v",
		.extensions = { ".v" },
		.lib = "tree-sitter-v",
		.symbol = "tree_sitter_v",
		.highlights_path = "lib/tree_sitter_v.c3l/queries/highlights.scm",
		.import_query = "(import_declaration path: (import_path) @path)",
		.module_query = "",
		.symbols_query = "(function_declaration name: (identifier) @function)\n(struct_declaration name: (type_identifier) @type)",
	},
	{
		.name = "nim",
		.extensions = { ".nim", ".nims" },
		.lib = "tree-sitter-nim",
		.symbol = "tree_sitter_nim",
		.highlights_path = "lib/tree_sitter_nim.c3l/queries/highlights.scm",
		.import_query = "(import_statement [(expression_list [(identifier) (infix_expression) (prefix_expression)] @path) (identifier) @path])\n"
			"(import_from_statement module: (_) @path)\n"
			"(include_statement (expression_list (identifier) @path))",
		.module_query = "",
		.symbols_query = "(proc_declaration name: (identifier) @function)\n(type_declaration (type_symbol_declaration name: (identifier) @type))",
	},
	{
		.name = "cpp",
		.extensions = { ".cpp", ".cc", ".cxx", ".hpp", ".hxx" },
		.lib = "tree-sitter-cpp",
		.symbol = "tree_sitter_cpp",
		.highlights_path = "lib/tree_sitter_cpp.c3l/queries/highlights.scm",
		.injections_path = "lib/tree_sitter_cpp.c3l/queries/injections.scm",
		.import_query = "(preproc_include path: (_) @path)",
		.module_query = "",
		.symbols_query = "(function_definition declarator: (function_declarator declarator: (identifier) @function))\n(class_specifier name: (type_identifier) @class)\n(struct_specifier name: (type_identifier) @type)\n(enum_specifier name: (type_identifier) @enum)\n(type_definition declarator: (type_identifier) @type)",
	},
	{
		.name = "java",
		.extensions = { ".java" },
		.lib = "tree-sitter-java",
		.symbol = "tree_sitter_java",
		.highlights_path = "lib/tree_sitter_java.c3l/queries/highlights.scm",
		.import_query = "(import_declaration [(identifier) (scoped_identifier)] @path (asterisk)? @kind)",
		.module_query = "",
		.symbols_query = "(class_declaration name: (identifier) @class)\n(interface_declaration name: (identifier) @type)\n(enum_declaration name: (identifier) @enum)\n(method_declaration name: (identifier) @method)\n(constructor_declaration name: (identifier) @method)",
	},
	{
		.name = "kotlin",
		.extensions = { ".kt", ".kts" },
		.lib = "tree-sitter-kotlin",
		.symbol = "tree_sitter_kotlin",
		.highlights_path = "lib/tree_sitter_kotlin.c3l/queries/highlights.scm",
		.import_query = "(import_header (identifier) @path (wildcard_import)? @kind)",
		.module_query = "",
		.symbols_query = "(class_declaration (type_identifier) @class)\n(function_declaration (simple_identifier) @function)\n(property_declaration (variable_declaration (simple_identifier) @variable))",
	},
	{
		.name = "scala",
		.extensions = { ".scala", ".sc", ".sbt" },
		.lib = "tree-sitter-scala",
		.symbol = "tree_sitter_scala",
		.highlights_path = "lib/tree_sitter_scala.c3l/queries/highlights.scm",
		.import_query = "(import_declaration) @path",
		.module_query = "",
		.symbols_query = "(class_definition name: (identifier) @class)\n(object_definition name: (identifier) @type)\n(trait_definition name: (identifier) @type)\n(function_definition name: (identifier) @function)",
	},
	{
		.name = "c-sharp",
		.extensions = { ".cs" },
		.lib = "tree-sitter-c-sharp",
		.symbol = "tree_sitter_c_sharp",
		.highlights_path = "lib/tree_sitter_c_sharp.c3l/queries/highlights.scm",
		.import_query = "(using_directive !name (identifier) @path)\n(using_directive (qualified_name) @path)",
		.module_query = "",
		.symbols_query = "(class_declaration name: (identifier) @class)\n(interface_declaration name: (identifier) @type)\n(enum_declaration name: (identifier) @enum)\n(struct_declaration name: (identifier) @type)\n(method_declaration name: (identifier) @method)\n(local_function_statement name: (identifier) @function)",
	},
	{
		.name = "typescript",
		.extensions = { ".ts", ".mts", ".cts" },
		.lib = "tree-sitter-typescript",
		.symbol = "tree_sitter_typescript",
		.highlights_path = "lib/tree_sitter_typescript.c3l/queries/highlights.scm",
		.import_query = "(import_statement source: (string) @path)\n(export_statement source: (string) @path)\n(import_require_clause source: (string) @path)\n(call_expression function: (identifier) @fn arguments: (arguments (string) @path))\n(call_expression function: (identifier) @fn arguments: (arguments (template_string) @path))\n(call_expression function: (import) @fn arguments: (arguments (string) @path))\n(call_expression function: (import) @fn arguments: (arguments (template_string) @path))",
		.module_query = "",
		.symbols_query = "(function_declaration name: (identifier) @function)\n(class_declaration name: (type_identifier) @class)\n(interface_declaration name: (type_identifier) @type)\n(type_alias_declaration name: (type_identifier) @type)\n(enum_declaration name: (identifier) @enum)\n(method_definition name: (property_identifier) @method)\n(lexical_declaration (variable_declarator name: (identifier) @variable))",
	},
	{
		.name = "tsx",
		.extensions = { ".tsx" },
		.lib = "tree-sitter-tsx",
		.symbol = "tree_sitter_tsx",
		.highlights_path = "lib/tree_sitter_tsx.c3l/queries/highlights.scm",
		.import_query = "(import_statement source: (string) @path)\n(export_statement source: (string) @path)\n(import_require_clause source: (string) @path)\n(call_expression function: (identifier) @fn arguments: (arguments (string) @path))\n(call_expression function: (identifier) @fn arguments: (arguments (template_string) @path))\n(call_expression function: (import) @fn arguments: (arguments (string) @path))\n(call_expression function: (import) @fn arguments: (arguments (template_string) @path))",
		.module_query = "",
		.symbols_query = "(function_declaration name: (identifier) @function)\n(class_declaration name: (type_identifier) @class)\n(interface_declaration name: (type_identifier) @type)\n(type_alias_declaration name: (type_identifier) @type)\n(enum_declaration name: (identifier) @enum)\n(method_definition name: (property_identifier) @method)\n(lexical_declaration (variable_declarator name: (identifier) @variable))",
	},
	{
		.name = "css",
		.extensions = { ".css" },
		.lib = "tree-sitter-css",
		.symbol = "tree_sitter_css",
		.highlights_path = "lib/tree_sitter_css.c3l/queries/highlights.scm",
		.import_query = "(import_statement (string_value) @path)\n"
			"(import_statement (call_expression (arguments (string_value) @path)))\n"
			"(import_statement (call_expression (arguments (plain_value) @path)))",
		.module_query = "",
		.symbols_query = "",
	},
	{
		.name = "html",
		.extensions = { ".html", ".htm" },
		.lib = "tree-sitter-html",
		.symbol = "tree_sitter_html",
		.highlights_path = "lib/tree_sitter_html.c3l/queries/highlights.scm",
		.injections_path = "lib/tree_sitter_html.c3l/queries/injections.scm",
		.import_query = "(attribute (attribute_name) @fn (quoted_attribute_value (attribute_value) @path))\n"
			"(attribute (attribute_name) @fn (attribute_value) @path)",
		.module_query = "",
		.symbols_query = "",
	},
	{
		.name = "lua",
		.extensions = { ".lua" },
		.lib = "tree-sitter-lua",
		.symbol = "tree_sitter_lua",
		.highlights_path = "lib/tree_sitter_lua.c3l/queries/highlights.scm",
		.injections_path = "lib/tree_sitter_lua.c3l/queries/injections.scm",
		.import_query = "(function_call name: (identifier) @fn arguments: (arguments (string) @path))",
		.module_query = "",
		.symbols_query = "(function_declaration name: (identifier) @function)\n(variable_declaration (assignment_statement (variable_list name: (identifier) @variable)))",
	},
	{
		.name = "php",
		.extensions = { ".php" },
		.lib = "tree-sitter-php",
		.symbol = "tree_sitter_php",
		.highlights_path = "lib/tree_sitter_php.c3l/queries/highlights.scm",
		.injections_path = "lib/tree_sitter_php.c3l/queries/injections.scm",
		.import_query = "(namespace_use_clause (qualified_name) @path)\n"
			"(namespace_use_declaration . (namespace_use_clause . (name) @path))\n"
			"(namespace_use_declaration (namespace_name) @prefix body: (namespace_use_group (namespace_use_clause . (name) @path)))\n"
			"(require_expression (string) @path)\n"
			"(require_expression (encapsed_string) @path)\n"
			"(require_expression (parenthesized_expression (string) @path))\n"
			"(require_expression (parenthesized_expression (encapsed_string) @path))\n"
			"(require_once_expression (string) @path)\n"
			"(require_once_expression (encapsed_string) @path)\n"
			"(require_once_expression (parenthesized_expression (string) @path))\n"
			"(require_once_expression (parenthesized_expression (encapsed_string) @path))\n"
			"(include_expression (string) @path)\n"
			"(include_expression (encapsed_string) @path)\n"
			"(include_expression (parenthesized_expression (string) @path))\n"
			"(include_expression (parenthesized_expression (encapsed_string) @path))\n"
			"(include_once_expression (string) @path)\n"
			"(include_once_expression (encapsed_string) @path)\n"
			"(include_once_expression (parenthesized_expression (string) @path))\n"
			"(include_once_expression (parenthesized_expression (encapsed_string) @path))",
		.module_query = "",
		.symbols_query = "(function_definition name: (name) @function)\n(class_declaration name: (name) @class)\n(interface_declaration name: (name) @type)\n(method_declaration name: (name) @method)",
	},
	{
		.name = "ruby",
		.extensions = { ".rb" },
		.lib = "tree-sitter-ruby",
		.symbol = "tree_sitter_ruby",
		.highlights_path = "lib/tree_sitter_ruby.c3l/queries/highlights.scm",
		.import_query = "(call method: (identifier) @fn arguments: (argument_list (string) @path))",
		.module_query = "",
		.symbols_query = "(method name: (identifier) @method)\n(singleton_method name: (identifier) @method)\n(class name: (constant) @class)\n(module name: (constant) @type)",
	},
	{
		.name = "r",
		.extensions = { ".r", ".R" },
		.lib = "tree-sitter-r",
		.symbol = "tree_sitter_r",
		.highlights_path = "lib/tree_sitter_r.c3l/queries/highlights.scm",
		.import_query = "(call function: (identifier) @fn arguments: (arguments (argument value: (string) @path)))",
		.module_query = "",
		.symbols_query = "(binary_operator lhs: (identifier) @function rhs: (function_definition))",
	},
	{
		.name = "julia",
		.extensions = { ".jl" },
		.lib = "tree-sitter-julia",
		.symbol = "tree_sitter_julia",
		.highlights_path = "lib/tree_sitter_julia.c3l/queries/highlights.scm",
		.injections_path = "lib/tree_sitter_julia.c3l/queries/injections.scm",
		.import_query = "(call_expression (identifier) @fn (argument_list (string_literal) @path))\n"
			"(using_statement (identifier) @path)\n"
			"(using_statement (import_path) @path)\n"
			"(using_statement (selected_import . (identifier) @path))\n"
			"(import_statement (identifier) @path)\n"
			"(import_statement (import_path) @path)",
		.module_query = "",
		.symbols_query = "(function_definition (signature (call_expression (identifier) @function)))\n(struct_definition (type_head (identifier) @type))\n(module_definition name: (identifier) @type)",
	},
	{
		.name = "haskell",
		.extensions = { ".hs" },
		.lib = "tree-sitter-haskell",
		.symbol = "tree_sitter_haskell",
		.highlights_path = "lib/tree_sitter_haskell.c3l/queries/highlights.scm",
		.injections_path = "lib/tree_sitter_haskell.c3l/queries/injections.scm",
		.import_query = "(import module: (module) @path)",
		.module_query = "",
		.symbols_query = "(function name: (variable) @function)\n(signature name: (variable) @function)\n(data_type name: (name) @type)\n(newtype name: (name) @type)",
	},
	{
		.name = "gleam",
		.extensions = { ".gleam" },
		.lib = "tree-sitter-gleam",
		.symbol = "tree_sitter_gleam",
		.highlights_path = "lib/tree_sitter_gleam.c3l/queries/highlights.scm",
		.injections_path = "lib/tree_sitter_gleam.c3l/queries/injections.scm",
		.import_query = "(import module: (module) @path)",
		.module_query = "",
		.symbols_query = "(function name: (identifier) @function)\n(type_definition (type_name name: (type_identifier) @type))\n(constant name: (identifier) @const)",
	},
	{
		.name = "erlang",
		.extensions = { ".erl", ".hrl" },
		.lib = "tree-sitter-erlang",
		.symbol = "tree_sitter_erlang",
		.highlights_path = "lib/tree_sitter_erlang.c3l/queries/highlights.scm",
		.injections_path = "",
		.import_query = "(pp_include file: (string) @path) @kind\n(pp_include_lib file: (string) @path) @kind",
		.module_query = "(module_attribute) @module",
		.symbols_query = "(fun_decl clause: (function_clause name: (atom) @function))",
	},
	{
		.name = "elixir",
		.extensions = { ".ex", ".exs" },
		.lib = "tree-sitter-elixir",
		.symbol = "tree_sitter_elixir",
		.highlights_path = "lib/tree_sitter_elixir.c3l/queries/highlights.scm",
		.injections_path = "lib/tree_sitter_elixir.c3l/queries/injections.scm",
		.import_query = "(call target: (identifier) @fn (arguments (alias) @path))\n"
			"(call target: (identifier) @fn (arguments (dot left: (alias) @prefix right: (tuple (alias) @path))))",
		.module_query = "",
		.symbols_query = "(call target: (identifier) (arguments (alias) @class))",
	},
	{
		.name = "dart",
		.extensions = { ".dart" },
		.lib = "tree-sitter-dart",
		.symbol = "tree_sitter_dart",
		.highlights_path = "lib/tree_sitter_dart.c3l/queries/highlights.scm",
		.injections_path = "",
		.import_query = "(import_or_export (library_import (import_specification (configurable_uri (uri (string_literal) @path)))))\n"
			"(import_or_export (library_import (import_specification (configurable_uri (configuration_uri (uri (string_literal) @path))))))\n"
			"(import_or_export (library_import (import_specification (uri (string_literal) @path))))\n"
			"(import_or_export (library_export (configurable_uri (uri (string_literal) @path))))\n"
			"(import_or_export (library_export (configurable_uri (configuration_uri (uri (string_literal) @path)))))\n"
			"(part_directive (uri (string_literal) @path))\n"
			"(part_of_directive (uri (string_literal) @path))",
		.module_query = "",
		.symbols_query = "(class_definition name: (identifier) @class)\n(function_signature name: (identifier) @function)\n(initialized_identifier (identifier) @variable)",
	},
};