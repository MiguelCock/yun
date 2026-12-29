module yun::highlight;

import raylib6::rl;
import tree_sitter;
import yun::theme;

fn SyntaxRole role_for_name(String name)
{
	if (name.starts_with("keyword.import")) return SyntaxRole.IMPORT;
	if (name.starts_with("keyword.type")) return SyntaxRole.TYPE_KEYWORD;
	if (name.starts_with("keyword.operator")) return SyntaxRole.OPERATOR;
	if (name.starts_with("keyword")) return SyntaxRole.KEYWORD;
	if (name.starts_with("conditional")) return SyntaxRole.KEYWORD;
	if (name.starts_with("repeat")) return SyntaxRole.KEYWORD;
	if (name.starts_with("storageclass")) return SyntaxRole.KEYWORD;
	if (name.starts_with("comment.documentation")) return SyntaxRole.DOC_COMMENT;
	if (name.starts_with("comment")) return SyntaxRole.COMMENT;
	if (name.starts_with("string.escape")) return SyntaxRole.ESCAPE;
	if (name.starts_with("string.special")) return SyntaxRole.ESCAPE;
	if (name.starts_with("string")) return SyntaxRole.STRING;
	if (name.starts_with("character")) return SyntaxRole.CHARACTER;
	if (name.starts_with("number")) return SyntaxRole.NUMBER;
	if (name.starts_with("float")) return SyntaxRole.NUMBER;
	if (name.starts_with("boolean")) return SyntaxRole.BOOLEAN;
	if (name.starts_with("constant.builtin")) return SyntaxRole.BUILTIN;
	if (name.starts_with("constant")) return SyntaxRole.CONSTANT;
	if (name.starts_with("type.builtin")) return SyntaxRole.BUILTIN;
	if (name.starts_with("type")) return SyntaxRole.TYPE;
	if (name.starts_with("structure")) return SyntaxRole.TYPE;
	if (name.starts_with("constructor")) return SyntaxRole.TYPE;
	if (name.starts_with("function.macro")) return SyntaxRole.MACRO;
	if (name.starts_with("function")) return SyntaxRole.FUNCTION;
	if (name.starts_with("method")) return SyntaxRole.FUNCTION;
	if (name.starts_with("variable.parameter")) return SyntaxRole.PARAMETER;
	if (name.starts_with("variable.member")) return SyntaxRole.PROPERTY;
	if (name.starts_with("variable.builtin")) return SyntaxRole.BUILTIN;
	if (name.starts_with("variable")) return SyntaxRole.VARIABLE;
	if (name.starts_with("property")) return SyntaxRole.PROPERTY;
	if (name.starts_with("field")) return SyntaxRole.PROPERTY;
	if (name.starts_with("operator")) return SyntaxRole.OPERATOR;
	if (name.starts_with("punctuation")) return SyntaxRole.PUNCTUATION;
	if (name.starts_with("attribute")) return SyntaxRole.ATTRIBUTE;
	if (name.starts_with("module.builtin")) return SyntaxRole.BUILTIN;
	if (name.starts_with("module")) return SyntaxRole.MODULE;
	if (name.starts_with("namespace")) return SyntaxRole.MODULE;
	if (name.starts_with("label")) return SyntaxRole.LABEL;
	if (name.starts_with("tag")) return SyntaxRole.TYPE;
	if (name.starts_with("escape")) return SyntaxRole.ESCAPE;
	if (name.starts_with("text.title")) return SyntaxRole.TITLE;
	if (name.starts_with("text.literal")) return SyntaxRole.LITERAL;
	if (name.starts_with("text.uri")) return SyntaxRole.URI;
	if (name.starts_with("text.reference")) return SyntaxRole.REFERENCE;
	if (name.starts_with("text.strong")) return SyntaxRole.STRONG;
	if (name.starts_with("text.emphasis")) return SyntaxRole.EMPHASIS;
	if (name.starts_with("error")) return SyntaxRole.ERROR;
	return SyntaxRole.NONE;
}

fn SyntaxRole role_for_capture(TSQuery* query, uint index)
{
	String name = query_capture_name(query, index);
	if (name.len == 0) return SyntaxRole.NONE;
	return role_for_name(name);
}

fn RLColor role_color(SyntaxRole role)
{
	Theme* t = theme::current();
	switch (role)
	{
		case SyntaxRole.KEYWORD:
			return t.syn_keyword;
		case SyntaxRole.STRING:
			return t.syn_string;
		case SyntaxRole.COMMENT:
			return t.syn_comment;
		case SyntaxRole.NUMBER:
			return t.syn_number;
		case SyntaxRole.TYPE:
			return t.syn_type;
		case SyntaxRole.FUNCTION:
			return t.syn_function;
		case SyntaxRole.CONSTANT:
			return t.syn_constant;
		case SyntaxRole.OPERATOR:
			return t.syn_operator;
		case SyntaxRole.PUNCTUATION:
			return t.syn_punctuation;
		case SyntaxRole.ATTRIBUTE:
			return t.syn_attribute;
		case SyntaxRole.MODULE:
			return t.syn_module;
		case SyntaxRole.LABEL:
			return t.syn_label;
		case SyntaxRole.BOOLEAN:
			return t.syn_boolean;
		case SyntaxRole.CHARACTER:
			return t.syn_character;
		case SyntaxRole.ESCAPE:
			return t.syn_escape;
		case SyntaxRole.PARAMETER:
			return t.syn_parameter;
		case SyntaxRole.PROPERTY:
			return t.syn_property;
		case SyntaxRole.BUILTIN:
			return t.syn_builtin;
		case SyntaxRole.MACRO:
			return t.syn_macro;
		case SyntaxRole.IMPORT:
			return t.syn_import;
		case SyntaxRole.TYPE_KEYWORD:
			return t.syn_keyword_type;
		case SyntaxRole.DOC_COMMENT:
			return t.syn_doc_comment;
		case SyntaxRole.ERROR:
			return t.diag_error;
		case SyntaxRole.TITLE:
			return t.syn_keyword;
		case SyntaxRole.EMPHASIS:
			return t.syn_attribute;
		case SyntaxRole.STRONG:
			return t.syn_type;
		case SyntaxRole.LITERAL:
			return t.syn_string;
		case SyntaxRole.URI:
			return theme::ensure_contrast(t.link, theme::blend(t.card_body, t.window_bg), 4.5f);
		case SyntaxRole.REFERENCE:
			return t.syn_function;
		case SyntaxRole.VARIABLE:
			return t.editor_text;
		case SyntaxRole.TEXT:
			return t.editor_text;
		case SyntaxRole.NONE:
			return t.editor_text;
	}
}

fn SyntaxRole role_for_semantic_token(String name)
{
	if (name.compare_to("type") == 0) return SyntaxRole.TYPE;
	if (name.compare_to("struct") == 0) return SyntaxRole.TYPE;
	if (name.compare_to("interface") == 0) return SyntaxRole.TYPE;
	if (name.compare_to("enumMember") == 0) return SyntaxRole.CONSTANT;
	if (name.compare_to("function") == 0) return SyntaxRole.FUNCTION;
	if (name.compare_to("method") == 0) return SyntaxRole.FUNCTION;
	if (name.compare_to("macro") == 0) return SyntaxRole.MACRO;
	if (name.compare_to("decorator") == 0) return SyntaxRole.ATTRIBUTE;
	if (name.compare_to("namespace") == 0) return SyntaxRole.MODULE;
	if (name.compare_to("property") == 0) return SyntaxRole.PROPERTY;
	if (name.compare_to("parameter") == 0) return SyntaxRole.PARAMETER;
	return SyntaxRole.NONE;
}