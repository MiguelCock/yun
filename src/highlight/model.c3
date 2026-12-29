module yun::highlight;

import std::collections::list;
import tree_sitter;
import yun::language;
import yun::text;

enum SyntaxRole : int
{
	TEXT,
	KEYWORD,
	STRING,
	COMMENT,
	NUMBER,
	TYPE,
	FUNCTION,
	VARIABLE,
	CONSTANT,
	OPERATOR,
	PUNCTUATION,
	ATTRIBUTE,
	MODULE,
	LABEL,
	BOOLEAN,
	CHARACTER,
	ESCAPE,
	PARAMETER,
	PROPERTY,
	BUILTIN,
	TITLE,
	EMPHASIS,
	STRONG,
	LITERAL,
	URI,
	REFERENCE,
	MACRO,
	IMPORT,
	TYPE_KEYWORD,
	DOC_COMMENT,
	ERROR,
	NONE,
}

struct Span
{
	uint start;
	uint end;
	SyntaxRole role;
}

struct Highlighter
{
	language::Language language;
	TSParser* parser;
	TSTree* tree;
	TSQuery* query;
	String source;
	char* source_data;
	usz source_capacity;
	List{Span} spans;
	List{Span} semantic_spans;
	List{sz} main_stack;
	List{sz} semantic_stack;
	sz run_cursor;
	sz semantic_cursor;
	usz last_line_start;
	usz parsed_table_id;
	usz parsed_edit_count;
	bool dirty;
	bool has_tree;
	PieceTable* table;
	Allocator allocator;
}

TSQuery*[language::LANGUAGE_COUNT] query_cache;
bool[language::LANGUAGE_COUNT] query_loaded;

fn int span_compare(void* a, void* b)
{
	Span* sa = (Span*)a;
	Span* sb = (Span*)b;
	if (sa.start != sb.start) return sa.start < sb.start ? -1 : 1;
	if (sa.end != sb.end) return sa.end > sb.end ? -1 : 1;
	if (sa.role == SyntaxRole.VARIABLE && sb.role != SyntaxRole.VARIABLE) return -1;
	if (sa.role != SyntaxRole.VARIABLE && sb.role == SyntaxRole.VARIABLE) return 1;
	return 0;
}