module yun::highlight;

import std::collections::list;
import std::core::dstring;
import tree_sitter;
import yun::language;

struct InjectionProps
{
	bool combined;
	bool dynamic_language;
	uint language_capture;
	language::Language language;
}

fn InjectionProps injection_props(TSQuery* query, TSQueryMatch* match)
{
	InjectionProps props;
	uint step_count             = 0;
	TSQueryPredicateStep* steps = tree_sitter::ts_query_predicates_for_pattern(query, match.pattern_index, &step_count);
	uint i                      = 0;
	while (i < step_count)
	{
		if (steps[i].type != TSQueryPredicateStepType.TS_PREDICATE_STEP_TYPE_STRING)
		{
			i++;
			continue;
		}
		String name = query_string_value(query, steps[i].value_id);
		i++;
		uint args_start = i;
		while (i < step_count && steps[i].type != TSQueryPredicateStepType.TS_PREDICATE_STEP_TYPE_DONE) i++;
		if (name.compare_to(
			"set!"
		) == 0 && args_start < i && steps[args_start].type == TSQueryPredicateStepType.TS_PREDICATE_STEP_TYPE_STRING)
		{
			String key = query_string_value(query, steps[args_start].value_id);
			if (key.compare_to("injection.language") == 0 && args_start + 1 < i)
			{
				if (steps[args_start + 1].type == TSQueryPredicateStepType.TS_PREDICATE_STEP_TYPE_STRING)
				{
					props.language = language::language_for_name(
						query_string_value(query, steps[args_start + 1].value_id)
					);
				}
				else if (steps[args_start + 1].type == TSQueryPredicateStepType.TS_PREDICATE_STEP_TYPE_CAPTURE)
				{
					props.dynamic_language = true;
					props.language_capture = steps[args_start + 1].value_id;
				}
			}
			else if (key.compare_to("injection.combined") == 0)
			{
				props.combined = true;
			}
		}
		if (i < step_count) i++;
	}
	return props;
}

struct InjectionSegment
{
	uint combined_start;
	uint combined_end;
	uint original_start;
}

fn void collect_highlights(TSQuery* query, TSNode root, String source, uint base_offset, List{Span}* out)
{
	if (!query) return;
	TSQueryCursor* cursor = tree_sitter::ts_query_cursor_new();
	if (!cursor) return;
	tree_sitter::ts_query_cursor_exec(cursor, query, root);

	TSQueryMatch match;
	while (tree_sitter::ts_query_cursor_next_match(cursor, &match))
	{
		for (ushort i = 0; i < match.capture_count; i++)
		{
			TSQueryCapture capture = match.captures[i];
			SyntaxRole role        = role_for_capture(query, capture.index);
			if (role == SyntaxRole.NONE) continue;
			uint start = tree_sitter::ts_node_start_byte(capture.node) + base_offset;
			uint end   = tree_sitter::ts_node_end_byte(capture.node) + base_offset;
			if (end <= start) continue;
			out.push({ .start = start, .end = end, .role = role });
		}
	}
	tree_sitter::ts_query_cursor_delete(cursor);
}

fn void collect_spans(
	Allocator allocator,
	language::Language language,
	TSTree* tree,
	String source,
	uint base_offset,
	List{Span}* out,
	int depth
)
{
	TSNode root = tree_sitter::ts_tree_root_node(tree);
	collect_highlights(query_for(language), root, source, base_offset, out);

	if (depth >= MAX_INJECTION_DEPTH) return;
	TSQuery* injections = injection_query_for(language);
	if (!injections) return;

	TSQueryCursor* cursor = tree_sitter::ts_query_cursor_new();
	if (!cursor) return;
	tree_sitter::ts_query_cursor_exec(cursor, injections, root);

	List{TSNode}[language::LANGUAGE_COUNT] combined_nodes;
	bool[language::LANGUAGE_COUNT] combined_used;
	bool any_combined = false;

	TSQueryMatch match;
	while (tree_sitter::ts_query_cursor_next_match(cursor, &match))
	{
		if (!eval_predicates(injections, &match, source)) continue;

		InjectionProps props = injection_props(injections, &match);

		bool dynamic          = props.dynamic_language;
		uint language_capture = props.language_capture;
		if (!dynamic)
		{
			for (ushort i = 0; i < match.capture_count; i++)
			{
				TSQueryCapture capture = match.captures[i];
				if (query_capture_name(injections, capture.index).compare_to("injection.language") == 0)
				{
					dynamic = true;
					language_capture = capture.index;
					break;
				}
			}
		}

		language::Language target = props.language;
		if (dynamic)
		{
			target = language::language_for_name(capture_text(&match, language_capture, source));
		}
		if (target == language::Language.NONE) continue;

		List{TSNode} content;
		content.init(allocator);
		for (ushort i = 0; i < match.capture_count; i++)
		{
			TSQueryCapture capture = match.captures[i];
			if (query_capture_name(injections, capture.index).compare_to("injection.content") == 0)
			{
				content.push(capture.node);
			}
		}
		if (content.len() == 0)
		{
			content.free();
			continue;
		}

		if (props.combined)
		{
			int target_index = (int)target;
			if (!combined_used[target_index])
			{
				combined_nodes[target_index].init(allocator);
				combined_used[target_index] = true;
			}
			foreach (TSNode node : content)
			{
				combined_nodes[target_index].push(node);
			}
			any_combined = true;
			content.free();
			continue;
		}

		TSParser* parser = injection_parser_for(target);
		if (parser)
		{
			foreach (TSNode node : content)
			{
				uint start = tree_sitter::ts_node_start_byte(node);
				uint end   = tree_sitter::ts_node_end_byte(node);
				if (end <= start || (usz)end > source.len) continue;
				TSTree* child = tree_sitter::ts_parser_parse_string(
					parser,
					null,
					(char*)source.ptr + start,
					end - start
				);
				if (child)
				{
					collect_spans(
						allocator,
						target,
						child,
						source[start:end - start],
						base_offset + start,
						out,
						depth + 1
					);
					tree_sitter::ts_tree_delete(child);
				}
			}
		}
		content.free();
	}
	tree_sitter::ts_query_cursor_delete(cursor);

	if (!any_combined) return;
	for (int i = 1; i < language::LANGUAGE_COUNT; i++)
	{
		if (!combined_used[i]) continue;
		List{TSNode}* nodes = &combined_nodes[i];

		DString combined;
		combined.init(allocator, 256);
		List{InjectionSegment} segments;
		segments.init(allocator);
		for (sz k = 0; k < nodes.len(); k++)
		{
			TSNode node = (*nodes)[(usz)k];
			uint start  = tree_sitter::ts_node_start_byte(node);
			uint end    = tree_sitter::ts_node_end_byte(node);
			if (end <= start || (usz)end > source.len) continue;
			uint combined_start = (uint)combined.len();
			combined.append_string(source[start:end - start]);
			combined.append_char('\n');
			segments.push(
				{ .combined_start = combined_start, .combined_end = (uint)combined.len() - 1, .original_start = start }
			);
		}

		String combined_text = combined.str_view();
		TSParser* parser     = injection_parser_for((language::Language)i);
		if (parser && combined_text.len > 0)
		{
			TSTree* child = tree_sitter::ts_parser_parse_string(
				parser,
				null,
				(char*)combined_text.ptr,
				(uint)combined_text.len
			);
			if (child)
			{
				List{Span} child_spans;
				child_spans.init(allocator);
				collect_spans(allocator, (language::Language)i, child, combined_text, 0, &child_spans, depth + 1);
				foreach (Span span : child_spans)
				{
					foreach (InjectionSegment segment : segments)
					{
						uint start = span.start > segment.combined_start ? span.start : segment.combined_start;
						uint end   = span.end < segment.combined_end ? span.end : segment.combined_end;
						if (end > start)
						{
							out.push(
								{
									.start = segment.original_start + (start - segment.combined_start),
									.end = segment.original_start + (end - segment.combined_start),
									.role = span.role,
								}
							);
						}
					}
				}
				child_spans.free();
				tree_sitter::ts_tree_delete(child);
			}
		}
		combined.free();
		segments.free();
		nodes.free();
	}
}