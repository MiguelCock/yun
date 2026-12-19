module yun;

import raylib6::rl;
import std::collections::list;
import std::core::dstring;
import std::math::geometry;
import yun::ai;
import yun::card;
import yun::commands;
import yun::editor;
import yun::imports;
import yun::language;
import yun::lsp;
import yun::project;
import yun::settings;
import yun::workspace;

fn int ai_panel_resolve_relative_card(project::Project* project, String rel)
{
	if (!project || rel.len == 0) return -1;
	int exact = -1;
	for (sz i = 0; i < project.cards.len(); i++)
	{
		FileCard* card  = &project.cards[i];
		String card_rel = project.root.len > 0
			? workspace::relative_path(tmem, (String)project.root, (String)card.path)
			: ((String)card.path).copy(tmem);
		if (card_rel.len == rel.len)
		{
			bool equal = true;
			for (usz c = 0; c < rel.len; c++)
			{
				char a = card_rel[c] == '\\' ? '/' : card_rel[c];
				char b = rel[c] == '\\' ? '/' : rel[c];
				if (a != b)
				{
					equal = false;
					break;
				}
			}
			if (equal)
			{
				exact = (int)i;
				break;
			}
		}
	}
	if (exact >= 0) return exact;
	if (!rel.contains("/") && !rel.contains("\\"))
	{
		int match = -1;
		int count =  0;
		for (sz i = 0; i < project.cards.len(); i++)
		{
			if (project.cards[i].name.compare_to(rel) == 0)
			{
				match = (int)i;
				count++;
			}
		}
		if (count == 1) return match;
	}
	return -1;
}

fn String ai_panel_card_text(Allocator allocator, FileCard* card)
{
	if (!card || !card.buffer) return "";
	return card.buffer.slice(0, card.buffer.length(), allocator);
}

fn int ai_panel_build_proposal(
	App* app,
	ai::AiPanelSession* session,
	List{ai::AiProposalDraftFile}* drafts,
	String title
)
{
	ai::AiPanel* panel = app.ai_panel;
	ai::AiProposal proposal;
	proposal.init(panel.allocator);
	bool ok            = drafts.len() > 0;
	String build_error = "";
	for (sz i = 0; i < drafts.len() && ok; i++)
	{
		ai::AiProposalDraftFile* draft = drafts.get_ref(i);
		int index                      = ai_panel_resolve_relative_card(app.project, draft.path);
		if (index < 0)
		{
			build_error = string::format(panel.allocator, "proposal targets unknown project file: %s", draft.path);
			ok = false;
			break;
		}
		FileCard* card = &app.project.cards[(sz)index];
		editor::ensure_buffer(card, app.project.allocator);
		if (!card.buffer)
		{
			build_error = string::format(panel.allocator, "could not load %s for diff preview", draft.path);
			ok = false;
			break;
		}
		String base        = ai_panel_card_text(panel.allocator, card);
		String new_text    = "";
		String draft_error = "";
		if (!ai::ai_proposal_draft_apply(panel.allocator, draft, base, &new_text, &draft_error))
		{
			if (draft_error.len > 0)
			{
				build_error = draft_error;
			}
			else
			{
				build_error = string::format(panel.allocator, "could not apply proposal for %s", draft.path);
			}
			base.free(panel.allocator);
			ok = false;
			break;
		}
		if (new_text.compare_to(base) == 0)
		{
			build_error = string::format(panel.allocator, "proposal for %s makes no changes", draft.path);
			base.free(panel.allocator);
			new_text.free(panel.allocator);
			ok = false;
			break;
		}
		ai::ai_proposal_add_file(panel.allocator, &proposal, draft.path, base, new_text);
		base.free(panel.allocator);
		new_text.free(panel.allocator);
	}
	if (!ok)
	{
		proposal.destroy(panel.allocator);
		ai::ai_panel_safe_set(&session.error, panel.allocator, build_error);
		ai::ai_panel_safe_set(&session.status, panel.allocator, "Error");
		(void)ai::ai_panel_session_add_entry(panel.allocator, session, ai::AiPanelEntryKind.ERROR, build_error);
		if (build_error.len > 0) build_error.free(panel.allocator);
		return -1;
	}
	int proposal_index = panel.add_proposal(session.id, title.len > 0 ? title : "Proposed changes", proposal);
	panel.transcript_scroll = 0.0f;
	panel.transcript_pinned = true;
	String message = proposal.files.len() == 1
		? string::format(
			panel.allocator,
			"Proposed changes to %s. Review the diff before applying.",
			proposal.files.get(0).path
		)
		: string::format(
			panel.allocator,
			"Proposed changes to %d files. Review the diff before applying.",
			(long)proposal.files.len()
		);
	(void)ai::ai_panel_session_add_entry(panel.allocator, session, ai::AiPanelEntryKind.STATUS, message);
	message.free(panel.allocator);
	return proposal_index;
}

fn void ai_panel_process_proposals(App* app)
{
	ai::AiPanel* panel = app.ai_panel;
	if (!panel || !app.project) return;
	for (sz i = 0; i < panel.sessions.len(); i++)
	{
		ai::AiPanelSession* session = panel.sessions.get_ref(i);
		if (!session.proposal_ready) continue;
		String response = session.raw_response.copy(panel.allocator);
		String title    = session.quick_title.len > 0 ? session.quick_title.copy(panel.allocator) : "";
		panel.clear_proposal_ready((int)i);
		ai::ai_str_clear(&session.raw_response, panel.allocator);
		if (response.len == 0)
		{
			if (session.quick_expect_edit)
			{
				panel.add_error((int)i, "AI response did not contain an edit proposal");
			}
			title.free(panel.allocator);
			response.free(panel.allocator);
			continue;
		}
		List{ai::AiProposalDraftFile} drafts;
		drafts.init(panel.allocator);
		String parse_error = "";
		bool parsed        = ai::ai_proposal_parse_response(panel.allocator, response, &drafts, &parse_error);
		if (!parsed)
		{
			if (session.quick_expect_edit)
			{
				String message = parse_error.len > 0
					? parse_error
					: "Could not parse AI edit proposal".copy(panel.allocator);
				panel.add_error((int)i, message);
				if (parse_error.len == 0) message.free(panel.allocator);
			}
			if (parse_error.len > 0) parse_error.free(panel.allocator);
		}
		else
		{
			(void)ai_panel_build_proposal(app, session, &drafts, title.len > 0 ? title : "Proposed changes");
		}
		ai::ai_proposal_draft_files_destroy(&drafts, panel.allocator);
		title.free(panel.allocator);
		response.free(panel.allocator);
	}
}

fn bool ai_panel_write_card_text(App* app, int card_index, String new_text, double now)
{
	project::Project* proj = app.project;
	if (!proj || card_index < 0 || card_index >= (int)proj.cards.len()) return false;
	FileCard* card = &proj.cards[(sz)card_index];
	editor::ensure_buffer(card, proj.allocator);
	if (!card.buffer || !card.history) return false;
	usz old_cursor = card.cursor;
	usz old_anchor = card.selection_anchor;
	card.history.break_coalescing();
	sz mark    = proj.begin_external_history_edit(card);
	usz length = card.buffer.length();
	(void)card.history.replace(card.buffer, 0, length, new_text, now);
	card.history.break_coalescing();
	proj.end_external_history_edit(card, mark);
	usz new_len = card.buffer.length();
	if (old_cursor > new_len) old_cursor = new_len;
	if (old_anchor > new_len) old_anchor = new_len;
	while (old_cursor > 0 && old_cursor < new_len && (((int)card.buffer.byte_at(old_cursor) & 0xC0) == 0x80))
	{
		old_cursor--;
	}
	while (old_anchor > 0 && old_anchor < new_len && (((int)card.buffer.byte_at(old_anchor) & 0xC0) == 0x80))
	{
		old_anchor--;
	}
	card.cursor = old_cursor;
	card.selection_anchor = old_anchor;
	card.preferred_column = 0;
	proj.commit_card_edit(card);
	if (proj.focused == card_index) proj.reveal_focused(app.metrics);
	if (app.import_index) app.import_index.note_edit((String)card.path, now);
	if (app.symbols) app.symbols.note_edit((String)card.path, now);
	if (app.git) app.git.mark_dirty(now);
	if (app.find_bar) app.find_bar.mark_dirty();
	if (app.content_changed) *app.content_changed = true;
	return true;
}

fn bool ai_panel_apply_proposal(App* app, int proposal_index, double now)
{
	if (!app || !app.ai_panel || !app.project || !app.ai || !app.ai.enabled()) return false;
	ai::AiPanel* panel = app.ai_panel;
	if (proposal_index < 0 || proposal_index >= (int)panel.proposals.len()) return false;
	ai::AiProposal* proposal = panel.proposals.get_ref((sz)proposal_index);
	if (proposal.status != ai::AiProposalStatus.PENDING) return false;
	if (proposal.files.len() == 0) return false;
	int session_index = panel.find_session_id(proposal.session_id);
	for (sz i = 0; i < proposal.files.len(); i++)
	{
		ai::AiProposalFile* file = proposal.files.get_ref(i);
		int card_index           = ai_panel_resolve_relative_card(app.project, file.path);
		if (card_index < 0)
		{
			panel.add_error(session_index, "Proposal target file is missing from the project");
			return false;
		}
		FileCard* card = &app.project.cards[(sz)card_index];
		if (card.missing)
		{
			panel.add_error(session_index, "Proposal target file is missing on disk");
			return false;
		}
		editor::ensure_buffer(card, app.project.allocator);
		if (!card.buffer || !card.history)
		{
			panel.add_error(session_index, "Could not open proposal target file");
			return false;
		}
		if (file.new_text.compare_to(file.old_text) == 0)
		{
			panel.add_error(session_index, "Proposal makes no changes");
			return false;
		}
		String current = ai_panel_card_text(panel.allocator, card);
		bool matches   = current.compare_to(file.old_text) == 0;
		current.free(panel.allocator);
		if (!matches)
		{
			panel.add_error(session_index, "File changed since proposal was created; review again");
			return false;
		}
	}
	for (sz i = 0; i < proposal.files.len(); i++)
	{
		ai::AiProposalFile* file = proposal.files.get_ref(i);
		int card_index           = ai_panel_resolve_relative_card(app.project, file.path);
		if (!ai_panel_write_card_text(app, card_index, file.new_text, now))
		{
			for (sz r = 0; r < i; r++)
			{
				ai::AiProposalFile* done = proposal.files.get_ref(r);
				int done_index           = ai_panel_resolve_relative_card(app.project, done.path);
				if (done_index >= 0)
				{
					(void)ai_panel_write_card_text(app, done_index, done.old_text, now);
				}
			}
			panel.add_error(session_index, "Could not apply proposal");
			return false;
		}
	}
	proposal.status = ai::AiProposalStatus.APPLIED;
	if (session_index >= 0)
	{
		String message = string::format(
			panel.allocator,
			"Applied proposal: %d file%s",
			(long)proposal.files.len(),
			proposal.files.len() == 1 ? "" : "s"
		);
		(void)ai::ai_panel_session_add_entry(
			panel.allocator,
			panel.session_at(session_index),
			ai::AiPanelEntryKind.STATUS,
			message
		);
		message.free(panel.allocator);
	}
	panel.show_diff = true;
	return true;
}

fn bool ai_panel_reject_proposal(App* app, int proposal_index)
{
	if (!app || !app.ai_panel || !app.ai || !app.ai.enabled()) return false;
	ai::AiPanel* panel = app.ai_panel;
	if (proposal_index < 0 || proposal_index >= (int)panel.proposals.len()) return false;
	ai::AiProposal* proposal = panel.proposals.get_ref((sz)proposal_index);
	if (proposal.status != ai::AiProposalStatus.PENDING) return false;
	proposal.status = ai::AiProposalStatus.REJECTED;
	int session_index = panel.find_session_id(proposal.session_id);
	if (session_index >= 0)
	{
		(void)ai::ai_panel_session_add_entry(
			panel.allocator,
			panel.session_at(session_index),
			ai::AiPanelEntryKind.STATUS,
			"Proposal rejected"
		);
	}
	panel.show_diff = false;
	return true;
}

fn bool ai_panel_undo_proposal(App* app, int proposal_index, double now)
{
	if (!app || !app.ai_panel || !app.project || !app.ai || !app.ai.enabled()) return false;
	ai::AiPanel* panel = app.ai_panel;
	if (proposal_index < 0 || proposal_index >= (int)panel.proposals.len()) return false;
	ai::AiProposal* proposal = panel.proposals.get_ref((sz)proposal_index);
	if (proposal.status != ai::AiProposalStatus.APPLIED) return false;
	int session_index = panel.find_session_id(proposal.session_id);
	for (sz i = 0; i < proposal.files.len(); i++)
	{
		ai::AiProposalFile* file = proposal.files.get_ref(i);
		int card_index           = ai_panel_resolve_relative_card(app.project, file.path);
		if (card_index < 0)
		{
			panel.add_error(session_index, "Proposal target file is missing");
			return false;
		}
		FileCard* card = &app.project.cards[(sz)card_index];
		if (!card.buffer)
		{
			panel.add_error(session_index, "Proposal target buffer is closed");
			return false;
		}
		String current = ai_panel_card_text(panel.allocator, card);
		bool matches   = current.compare_to(file.new_text) == 0;
		current.free(panel.allocator);
		if (!matches)
		{
			panel.add_error(session_index, "Files changed since apply; proposal undo skipped");
			return false;
		}
	}
	for (sz i = 0; i < proposal.files.len(); i++)
	{
		ai::AiProposalFile* file = proposal.files.get_ref(i);
		int card_index           = ai_panel_resolve_relative_card(app.project, file.path);
		FileCard* card           = &app.project.cards[(sz)card_index];
		bool undone              = false;
		if (app.project.focused == card_index && card.history && card.history.can_undo())
		{
			if (app.project.editor_undo())
			{
				String check = ai_panel_card_text(panel.allocator, card);
				undone = check.compare_to(file.old_text) == 0;
				check.free(panel.allocator);
			}
		}
		else if (card.history && card.history.can_undo())
		{
			usz cursor = card.cursor;
			if (card.history.undo(card.buffer, &cursor))
			{
				usz length = card.buffer.length();
				if (cursor > length) cursor = length;
				while (cursor > 0 && cursor < length && (((int)card.buffer.byte_at(cursor) & 0xC0) == 0x80))
				{
					cursor--;
				}
				card.cursor = cursor;
				card.selection_anchor = cursor;
				String check = ai_panel_card_text(panel.allocator, card);
				undone = check.compare_to(file.old_text) == 0;
				check.free(panel.allocator);
				if (!undone)
				{
					usz redo_cursor = card.cursor;
					(void)card.history.redo(card.buffer, &redo_cursor);
				}
			}
		}
		if (!undone)
		{
			if (!ai_panel_write_card_text(app, card_index, file.old_text, now))
			{
				panel.add_error(session_index, "Could not undo proposal");
				return false;
			}
		}
		else
		{
			app.project.commit_card_edit(card);
			if (app.project.focused == card_index) app.project.reveal_focused(app.metrics);
			if (app.import_index) app.import_index.note_edit((String)card.path, now);
			if (app.symbols) app.symbols.note_edit((String)card.path, now);
			if (app.git) app.git.mark_dirty(now);
			if (app.find_bar) app.find_bar.mark_dirty();
			if (app.content_changed) *app.content_changed = true;
		}
	}
	proposal.status = ai::AiProposalStatus.UNDONE;
	if (session_index >= 0)
	{
		(void)ai::ai_panel_session_add_entry(
			panel.allocator,
			panel.session_at(session_index),
			ai::AiPanelEntryKind.STATUS,
			"Proposal undone"
		);
	}
	return true;
}