module yun;

import yun::card;
import yun::highlight;
import yun::input;
import yun::lsp;
import std::collections::list;
import raylib6::rl;

<* Drains LSP formatting, hover, definition, references, rename, code actions, symbols, and tokens inline. *>
macro void @lsp_drain(s)
{
	s.lsp.update(s.frame_now);

	List{lsp::FormattingEdit} formatting_edits = { };
	String formatting_path                     = "";
	if (lsp::lsp_take_formatting(&formatting_edits, &formatting_path))
	{
		if (s.project.apply_formatting(formatting_path, &formatting_edits, s.frame_now))
		{
			s.notifier.push("Formatted");
		}
		else
		{
			s.notifier.push("Could not apply formatting");
		}
		for (sz i = 0; i < formatting_edits.len(); i++)
		{
			if (formatting_edits[i].new_text.len) formatting_edits[i].new_text.free(s.project.allocator);
		}
		formatting_edits.free();
		if (formatting_path.len) formatting_path.free(s.project.allocator);
	}

	FileCard* completion_card = s.project.focused_card();
	if (completion_card && completion_card.buffer)
	{
		completion::completion_poll(completion_card.buffer, completion_card.cursor);
	}

	s.lsp.update_hover(s.frame_now, s.hover.over && !s.arrow_hovered, s.hover.path, s.hover.table, s.hover.offset);

	List{lsp::DefinitionTarget} definitions = { };
	if (lsp::lsp_take_definition(&definitions))
	{
		if (definitions.len() == 0)
		{
			s.notifier.push("No definition found");
			definitions.free();
		}
		else if (definitions.len() == 1)
		{
			lsp::DefinitionTarget target = definitions[0];
			navigate_to_location(&s.project, &s.canvas, s.metrics, target.path, target.line, target.character);
			clear_definitions(&definitions);
			definitions.free();
		}
		else
		{
			clear_definitions(&s.pending_definitions);
			s.pending_definitions = definitions;
			s.definition_menu_kind = 0;
			@pool()
			{
				String[32] labels;
				bool[32] enabled;
				int shown = (int)s.pending_definitions.len();
				if (shown > 32) shown = 32;
				for (int i = 0; i < shown; i++)
				{
					lsp::DefinitionTarget target = s.pending_definitions[(sz)i];
					String base                  = rl::get_file_name((ZString)target.path.ptr).str_view();
					labels[i] = string::format(
						tmem,
						"%s:%d:%d",
						base,
						(long)(target.line + 1),
						(long)(target.character + 1)
					);
					enabled[i] = true;
				}
				s.definition_menu.open_with(input::mouse_position(), labels[0:shown], enabled[0:shown]);
			};
		}
	}

	List{lsp::DefinitionTarget} references = { };
	if (lsp::lsp_take_references(&references))
	{
		if (references.len() == 0)
		{
			s.notifier.push("No references found");
			references.free();
		}
		else if (references.len() == 1)
		{
			lsp::DefinitionTarget target = references[0];
			navigate_to_location(&s.project, &s.canvas, s.metrics, target.path, target.line, target.character);
			clear_definitions(&references);
			references.free();
		}
		else
		{
			clear_definitions(&s.pending_definitions);
			s.pending_definitions = references;
			s.definition_menu_kind = 0;
			@pool()
			{
				String[32] labels;
				bool[32] enabled;
				int shown = (int)s.pending_definitions.len();
				if (shown > 32) shown = 32;
				for (int i = 0; i < shown; i++)
				{
					lsp::DefinitionTarget target = s.pending_definitions[(sz)i];
					String base                  = rl::get_file_name((ZString)target.path.ptr).str_view();
					labels[i] = string::format(
						tmem,
						"%s:%d:%d",
						base,
						(long)(target.line + 1),
						(long)(target.character + 1)
					);
					enabled[i] = true;
				}
				s.definition_menu.open_with(input::mouse_position(), labels[0:shown], enabled[0:shown]);
			};
		}
	}

	String rename_placeholder = "";
	if (lsp::lsp_take_prepare_rename(&rename_placeholder))
	{
		FileCard* rename_card = s.project.focused_card();
		if (!rename_card || !rename_card.buffer)
		{
			s.notifier.push("No file to rename");
		}
		else
		{
			*s.app.pending_kind = 3;
			s.app.pending_rename_card = s.project.focused;
			*s.app.pending_rename_offset = rename_card.cursor;
			s.name_prompt.open_with("Rename Symbol", rename_placeholder);
		}
		if (rename_placeholder.len) rename_placeholder.free(mem);
	}

	lsp::WorkspaceEdit rename_edit = { };
	if (lsp::lsp_take_rename(&rename_edit))
	{
		if (s.project.apply_workspace_edit(&rename_edit, s.frame_now))
		{
			s.notifier.push("Renamed");
		}
		else
		{
			s.notifier.push("Could not apply rename; open all affected files");
		}
		lsp::lsp_workspace_edit_free(&rename_edit, mem);
	}

	List{lsp::CodeActionItem} code_actions = { };
	if (lsp::lsp_take_code_actions(&code_actions))
	{
		if (code_actions.len() == 0)
		{
			s.notifier.push("No code actions");
			code_actions.free();
		}
		else
		{
			clear_actions(&s.pending_actions);
			s.pending_actions = code_actions;
			s.definition_menu_kind = 1;
			@pool()
			{
				String[32] labels;
				bool[32] enabled;
				int shown = (int)s.pending_actions.len();
				if (shown > 32) shown = 32;
				for (int i = 0; i < shown; i++)
				{
					labels[i] = s.pending_actions[(sz)i].title;
					enabled[i] = true;
				}
				s.definition_menu.open_with(input::mouse_position(), labels[0:shown], enabled[0:shown]);
			};
		}
	}

	String document_path                  = "";
	List{lsp::LspSymbol} document_symbols = { };
	if (lsp::lsp_take_document_symbols(&document_path, &document_symbols))
	{
		s.symbols.merge_lsp(&document_symbols);
		lsp::lsp_symbols_free(&document_symbols, mem);
		if (document_path.len) document_path.free(mem);
	}

	List{lsp::LspSymbol} workspace_symbols = { };
	if (lsp::lsp_take_workspace_symbols(&workspace_symbols))
	{
		s.symbols.merge_lsp(&workspace_symbols);
		lsp::lsp_symbols_free(&workspace_symbols, mem);
	}

	String semantic_path                     = "";
	List{lsp::SemanticToken} semantic_tokens = { };
	if (lsp::lsp_take_semantic_tokens(&semantic_path, &semantic_tokens))
	{
		int semantic_index = s.project.find_card(semantic_path);
		if (semantic_index >= 0)
		{
			FileCard* semantic_card = &s.project.cards[semantic_index];
			if (semantic_card.highlight && semantic_card.buffer)
			{
				List{highlight::Span} spans;
				spans.init(s.project.allocator);
				for (sz i = 0; i < semantic_tokens.len(); i++)
				{
					lsp::SemanticToken token   = semantic_tokens.get(i);
					String token_type          = lsp::lsp_semantic_token_type(semantic_path, token.token_type);
					highlight::SyntaxRole role = highlight::role_for_semantic_token(token_type);
					if (role == highlight::SyntaxRole.NONE) continue;
					usz start = lsp::offset_from_position(semantic_card.buffer, token.line, token.character);
					usz end = lsp::offset_from_position(
						semantic_card.buffer,
						token.line,
						token.character + token.length
					);
					if (end > start)
					{
						spans.push({ .start = (uint)start, .end = (uint)end, .role = role });
					}
				}
				semantic_card.highlight.set_semantic_spans(&spans);
			}
		}
		semantic_tokens.free();
		if (semantic_path.len) semantic_path.free(mem);
	}

	FileCard* lsp_card = s.project.focused_card();
	if (lsp_card && lsp_card.buffer)
	{
		lsp::lsp_update_document_symbols((String)lsp_card.path);
		lsp::lsp_update_semantic_tokens(s.frame_now, (String)lsp_card.path);
		lsp::lsp_update_signature(s.frame_now, (String)lsp_card.path, lsp_card.buffer, lsp_card.cursor);
	}
}