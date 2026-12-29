module yun::ai;

import std::collections::list;
import std::core::dstring;

fn bool ai_patch_split_files(Allocator allocator, String block, List{AiProposalDraftFile}* files, String* out_error)
{
	List{String} lines;
	lines.init(allocator);
	defer ai_string_lines_free(&lines, allocator);
	bool trailing = false;
	ai_text_split_lines(allocator, block, &lines, &trailing);
	sz i           = 0;
	bool found_any = false;
	while (i < lines.len())
	{
		String line = lines.get(i);
		if (!line.starts_with("--- "))
		{
			i++;
			continue;
		}
		if (i + 1 >= lines.len() || !lines.get(i + 1).starts_with("+++ "))
		{
			*out_error = "patch file header is incomplete".copy(allocator);
			return false;
		}
		String raw_path  = lines.get(i + 1);
		String path_part = raw_path[4..];
		if (path_part.starts_with("b/")) path_part = path_part[2..];
		String path = "";
		if (!ai_proposal_path_normalize(allocator, path_part.trim(), &path))
		{
			*out_error = "proposal patch path is invalid or outside the workspace".copy(allocator);
			return false;
		}
		if (ai_draft_find(files, path) != null)
		{
			path.free(allocator);
			*out_error = "proposal contains duplicate file paths".copy(allocator);
			return false;
		}
		DString patch;
		patch.init(allocator, 128);
		patch.append_string(lines.get(i));
		patch.append_char('\n');
		patch.append_string(lines.get(i + 1));
		patch.append_char('\n');
		i += 2;
		bool has_hunk = false;
		while (i < lines.len())
		{
			String current = lines.get(i);
			if (current.starts_with("--- ") && i + 1 < lines.len() && lines.get(i + 1).starts_with("+++ "))
			{
				break;
			}
			if (current.starts_with("diff --git "))
			{
				i++;
				continue;
			}
			int old_start = 0;
			int old_count = 0;
			int new_start = 0;
			int new_count = 0;
			if (ai_patch_parse_hunk_header(current, &old_start, &old_count, &new_start, &new_count))
			{
				has_hunk = true;
				patch.append_string(current);
				patch.append_char('\n');
				i++;
				int old_seen = 0;
				int new_seen = 0;
				while (i < lines.len())
				{
					String body = lines.get(i);
					if (body.starts_with("@@")) break;
					if (body.len == 0 || body[0] == '\\')
					{
						if (body.len > 0) patch.append_string(body);
						if (body.len > 0) patch.append_char('\n');
						i++;
						continue;
					}
					char tag = body[0];
					if (tag != ' ' && tag != '-' && tag != '+')
					{
						if (old_seen >= old_count && new_seen >= new_count) break;
						*out_error = "invalid patch hunk line".copy(allocator);
						patch.free();
						path.free(allocator);
						return false;
					}
					if (old_seen >= old_count && new_seen >= new_count) break;
					patch.append_string(body);
					patch.append_char('\n');
					if (tag == ' ' || tag == '-') old_seen++;
					if (tag == ' ' || tag == '+') new_seen++;
					i++;
				}
				continue;
			}
			if (current.starts_with("diff --git ") || current.starts_with("index "))
			{
				i++;
				continue;
			}
			break;
		}
		if (!has_hunk)
		{
			patch.free();
			path.free(allocator);
			*out_error = "proposal patch has no hunks".copy(allocator);
			return false;
		}
		AiProposalDraftFile draft;
		draft.init(allocator);
		draft.kind = AiProposalDraftKind.PATCH;
		draft.path = path;
		draft.patch = patch.str_view().copy(allocator);
		patch.free();
		if (draft.patch.len > AI_PROPOSAL_MAX_FILE_BYTES)
		{
			draft.destroy(allocator);
			*out_error = "proposal patch exceeds the size limit".copy(allocator);
			return false;
		}
		files.push(draft);
		found_any = true;
	}
	if (!found_any)
	{
		*out_error = "diff block has no file headers".copy(allocator);
		return false;
	}
	return true;
}