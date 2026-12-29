module yun::imports;

import std::collections::list;

fn void rust_expand_use(Allocator allocator, String spec, List{String}* out)
{
	String s = spec.trim(" \t\r\n");
	usz alias_pos;
	if (find_top_token(s, " as ", &alias_pos)) s = s[0:alias_pos].trim(" \t\r\n");
	if (s.len == 0) return;
	while (s.len > 0 && s[s.len - 1] == ';') s = s[0:s.len - 1].trim(" \t\r\n");
	if (s.len == 0) return;
	if (s[0] == '{' && s[s.len - 1] == '}')
	{
		String inside = s[1:s.len - 2];
		usz start     = 0;
		int depth     = 0;
		for (usz i = 0; i <= inside.len; i++)
		{
			bool split = i == inside.len;
			if (!split)
			{
				char c = inside[i];
				if (c == '{')
				{
					depth++;
				}
				else if (c == '}')
				{
					depth--;
				}
				else if (c == ',' && depth == 0)
				{
					split = true;
				}
			}
			if (!split) continue;
			String member = inside[start:i - start].trim(" \t\r\n");
			if (member.len > 0) rust_expand_use(allocator, member, out);
			start = i + 1;
		}
		return;
	}
	usz open = s.len;
	for (usz i = 0; i < s.len; i++)
	{
		if (s[i] == '{')
		{
			open = i;
			break;
		}
	}
	if (open < s.len && s[s.len - 1] == '}')
	{
		String prefix = s[0:open].trim(" \t\r\n");
		while (prefix.len >= 2 && prefix[prefix.len - 2] == ':' && prefix[prefix.len - 1] == ':')
		{
			prefix = prefix[0:prefix.len - 2];
		}
		String inside = s[open + 1:s.len - open - 2];
		usz start     = 0;
		int depth     = 0;
		for (usz i = 0; i <= inside.len; i++)
		{
			bool split = i == inside.len;
			if (!split)
			{
				char c = inside[i];
				if (c == '{')
				{
					depth++;
				}
				else if (c == '}')
				{
					depth--;
				}
				else if (c == ',' && depth == 0)
				{
					split = true;
				}
			}
			if (!split) continue;
			String member = inside[start:i - start].trim(" \t\r\n");
			start = i + 1;
			if (member.len == 0) continue;
			if (member.compare_to("self") == 0)
			{
				if (prefix.len > 0) rust_expand_use(allocator, prefix, out);
				continue;
			}
			if (prefix.len > 0)
			{
				String combined = string::format(allocator, "%s::%s", prefix, member);
				rust_expand_use(allocator, combined, out);
				combined.free(allocator);
			}
			else
			{
				rust_expand_use(allocator, member, out);
			}
		}
		return;
	}
	s = import_trim_end_matching(s, "::*");
	s = import_trim_end_matching(s, "::_");
	if (s.len == 0 || s.compare_to(
		"self"
	) == 0 || s.compare_to(
		"crate"
	) == 0 || s.compare_to("super") == 0 || s.compare_to("*") == 0 || s.compare_to("_") == 0) return;
	out.push(s.copy(allocator));
}

fn String strip_scala_alias(String member)
{
	usz pos;
	if (find_top_token(member, " as ", &pos)) return member[0:pos].trim(" \t\r\n");
	if (find_top_token(member, " => ", &pos)) return member[0:pos].trim(" \t\r\n");
	if (find_top_token(member, "=>", &pos)) return member[0:pos].trim(" \t\r\n");
	return member;
}

fn void scala_expand_import(Allocator allocator, String spec, List{String}* out)
{
	String s = spec.trim(" \t\r\n");
	if (s.starts_with("import ")) s = s[7:s.len - 7].trim(" \t\r\n");
	while (s.len > 0 && s[s.len - 1] == ';') s = s[0:s.len - 1].trim(" \t\r\n");
	if (s.len == 0) return;
	usz start = 0;
	int depth = 0;
	for (usz i = 0; i <= s.len; i++)
	{
		bool split = i == s.len;
		if (!split)
		{
			char c = s[i];
			if (c == '{' || c == '(')
			{
				depth++;
			}
			else if (c == '}' || c == ')')
			{
				depth--;
			}
			else if (c == ',' && depth == 0)
			{
				split = true;
			}
		}
		if (!split) continue;
		String clause = s[start:i - start].trim(" \t\r\n");
		start = i + 1;
		if (clause.len == 0) continue;
		usz open = clause.len;
		for (usz k = 0; k < clause.len; k++)
		{
			if (clause[k] == '{')
			{
				open = k;
				break;
			}
		}
		if (open < clause.len && clause[clause.len - 1] == '}')
		{
			String prefix = clause[0:open].trim(" \t\r\n");
			while (prefix.len > 0 && prefix[prefix.len - 1] == '.') prefix = prefix[0:prefix.len - 1].trim(" \t\r\n");
			String inside = clause[open + 1:clause.len - open - 2];
			usz mstart    = 0;
			int mdepth    = 0;
			for (usz m = 0; m <= inside.len; m++)
			{
				bool msplit = m == inside.len;
				if (!msplit)
				{
					char c = inside[m];
					if (c == '{' || c == '(')
					{
						mdepth++;
					}
					else if (c == '}' || c == ')')
					{
						mdepth--;
					}
					else if (c == ',' && mdepth == 0)
					{
						msplit = true;
					}
				}
				if (!msplit) continue;
				String member = strip_scala_alias(inside[mstart:m - mstart].trim(" \t\r\n"));
				mstart = m + 1;
				if (member.len == 0 || member.compare_to("_") == 0 || member.compare_to("*") == 0) continue;
				if (prefix.len > 0)
				{
					out.push(string::format(allocator, "%s.%s", prefix, member));
				}
				else
				{
					out.push(member.copy(allocator));
				}
			}
		}
		else
		{
			clause = strip_scala_alias(clause);
			if (clause.len == 0) continue;
			clause = import_trim_end_matching(clause, "._");
			clause = import_trim_end_matching(clause, ".*");
			if (clause.len > 0) out.push(clause.copy(allocator));
		}
	}
}