module yun::markdown;

import std::collections::list;
import std::core::mem::alloc;

fn void layout_code_block(
	MdLayout* out,
	MdBlock* block,
	float x0,
	float* y,
	float cw,
	float lh,
	float size,
	float max_x
)
{
	float top    = *y;
	float code_x = x0 + CODE_PAD;
	String text  = block.text;
	usz i        = 0;
	uint src     = block.start;
	bool first   = true;
	while (i < text.len)
	{
		usz e = line_end_at(text, i);
		if (!first) *y += lh;
		sz before = out.runs.len();
		add_run(out, text[i:e - i], code_x, *y, size, MdStyle.CODE, false);
		if (out.runs.len() > before)
		{
			out.runs[out.runs.len() - 1].src_start = src;
			out.runs[out.runs.len() - 1].src_end = src + (uint)(e - i);
		}
		src += (uint)(e - i) + 1;
		first = false;
		i = e < text.len ? e + 1 : e;
	}
	*y += lh;
	float bottom = *y;
	out.rects.push(
		{
			.rect = { .x = x0, .y = top, .width = max_x - x0, .height = bottom - top + CODE_PAD },
			.kind = MdRectKind.CODE_BG,
		}
	);
}

fn MdLayout* layout(
	Allocator allocator,
	MdDocument* doc,
	float width,
	float char_width,
	float font_size,
	float line_height
)
{
	MdLayout* out = alloc::new(allocator, MdLayout);
	out.allocator = allocator;
	out.runs.init(allocator);
	out.rects.init(allocator);
	out.anchors.init(allocator);
	out.owned_text.init(allocator);
	out.max_rect_height = 0.0f;
	out.max_run_size = 0.0f;
	out.runs_sorted = true;
	out.rects_sorted = true;

	float y = 0.0f;
	foreach (MdBlock block : doc.blocks)
	{
		float block_y = y;
		switch (block.kind)
		{
			case MdBlockKind.HEADING:
				{
					float size = font_size * HEADING_SCALE[(block.level - 1) % 6];
					float cw   = char_width * size / font_size;
					float lh   = line_height * size / font_size;
					y += line_height * 0.5f;
					List{MdInline} inlines;
					parse_inlines(allocator, block.text, &inlines);
					layout_inline(out, &inlines, 0.0f, &y, cw, lh, size, width, MdStyle.HEADING, true);
					inlines.free();
					y += line_height * 0.25f;
				}
			case MdBlockKind.PARAGRAPH:
				{
					List{MdInline} inlines;
					parse_inlines(allocator, block.text, &inlines);
					layout_inline(
						out,
						&inlines,
						0.0f,
						&y,
						char_width,
						line_height,
						font_size,
						width,
						MdStyle.TEXT,
						false
					);
					inlines.free();
					y += line_height * BLOCK_GAP;
				}
			case MdBlockKind.LIST_ITEM:
				{
					float indent = LIST_INDENT * (float)block.level;
					if (block.ordered)
					{
						@pool()
						{
							String marker = string::format(tmem, "%d.", block.index);
							String owned  = marker.copy(allocator);
							out.owned_text.push(owned);
							sz before = out.runs.len();
							add_run(out, owned, indent - LIST_INDENT + 2.0f, y, font_size, MdStyle.TEXT, false);
							if (out.runs.len() > before)
							{
								out.runs[out.runs.len() - 1].list_marker = true;
							}
						};
					}
					else
					{
						out.rects.push(
							{
								.rect = {
									.x = indent - LIST_INDENT + 4.0f,
									.y = y + line_height * 0.35f,
									.width = char_width * 0.6f,
									.height = char_width * 0.6f
								},
								.kind = MdRectKind.BULLET,
							}
						);
					}
					List{MdInline} inlines;
					parse_inlines(allocator, block.text, &inlines);
					layout_inline(
						out,
						&inlines,
						indent,
						&y,
						char_width,
						line_height,
						font_size,
						width,
						MdStyle.TEXT,
						false
					);
					inlines.free();
					y += line_height * 0.2f;
				}
			case MdBlockKind.CODE:
				{
					y += line_height * 0.3f;
					layout_code_block(out, &block, 0.0f, &y, char_width, line_height, font_size, width);
					y += line_height * BLOCK_GAP;
				}
			case MdBlockKind.QUOTE:
				{
					float top = y;
					out.rects.push(
						{
							.rect = { .x = 2.0f, .y = top, .width = 3.0f, .height = line_height },
							.kind = MdRectKind.QUOTE_BAR,
						}
					);
					List{MdInline} inlines;
					parse_inlines(allocator, block.text, &inlines);
					layout_inline(
						out,
						&inlines,
						QUOTE_INDENT,
						&y,
						char_width,
						line_height,
						font_size,
						width,
						MdStyle.QUOTE,
						false
					);
					inlines.free();
					out.rects[out.rects.len() - 1].rect.height = y - top;
					y += line_height * BLOCK_GAP;
				}
			case MdBlockKind.RULE:
				{
					y += line_height * 0.5f;
					out.rects.push(
						{
							.rect = { .x = 0.0f, .y = y, .width = width, .height = 1.0f },
							.kind = MdRectKind.RULE,
						}
					);
					y += line_height * 0.5f;
				}
			case MdBlockKind.TABLE:
				{
					y += line_height * 0.3f;
					layout_table(out, &block, 0.0f, &y, char_width, line_height, font_size, width);
					y += line_height * BLOCK_GAP;
				}
		}
		out.anchors.push({ .y = block_y, .offset = block.start });
	}

	out.height = y;
	for (sz i = 0; i < out.runs.len(); i++)
	{
		MdRun run = out.runs[i];
		if (run.size > out.max_run_size) out.max_run_size = run.size;
		if (i > 0 && run.y < out.runs[i - 1].y) out.runs_sorted = false;
	}
	for (sz i = 0; i < out.rects.len(); i++)
	{
		MdRect rect = out.rects[i];
		if (rect.rect.height > out.max_rect_height) out.max_rect_height = rect.rect.height;
		if (i > 0 && rect.rect.y < out.rects[i - 1].rect.y) out.rects_sorted = false;
	}
	return out;
}

fn void free_layout(MdLayout* out, Allocator allocator)
{
	if (!out) return;
	for (sz i = 0; i < out.owned_text.len(); i++)
	{
		if (out.owned_text[i].len) out.owned_text[i].free(allocator);
	}
	out.owned_text.free();
	out.runs.free();
	out.rects.free();
	out.anchors.free();
	alloc::free(allocator, out);
}