module yun::language;

enum Language : int
{
	NONE,
	C3,
	C,
	PYTHON,
	JAVASCRIPT,
	GO,
	RUST,
	ZIG,
	ODIN,
	V,
	NIM,
	CPP,
	JAVA,
	KOTLIN,
	SCALA,
	C_SHARP,
	TYPESCRIPT,
	TSX,
	CSS,
	HTML,
	LUA,
	PHP,
	RUBY,
	R,
	JULIA,
	HASKELL,
	GLEAM,
	ERLANG,
	ELIXIR,
	DART,
	MARKDOWN,
	MARKDOWN_INLINE,
	SOL,
	JSON,
	YAML,
	TOML,
	SQL,
	REGEX,
	COMMENT,
	BASH,
	XML,
	DIFF,
	DOCKERFILE,
	INI,
	CSV,
	HCL,
	NIX,
	GRAPHQL,
	SCSS,
	SASS,
	LESS,
	PHPDOC,
	JSDOC,
	HEEX,
	VUE,
	LATEX,
	GLSL,
	HLSL,
	WGSL,
	SLANG,
	METAL,
	COUNT,
}

const int LANGUAGE_COUNT = (int)Language.COUNT;

struct LanguageSpec
{
	String name;
	String[] extensions;
	String lib;
	String symbol;
	String highlights_path;
	String injections_path;
	String import_query;
	String module_query;
	String symbols_query;
}