module yun::render;

fn bool render_atlas_page_plan(
	RenderFontPage* page,
	int width,
	int height,
	int row_height,
	int* out_shelf,
	int* out_x,
	int* out_y,
	int* out_new_y
)
{
	int pad     = page.padding > 0 ? page.padding : RENDER_TEXT_ATLAS_PADDING;
	int spacing = pad > RENDER_TEXT_ATLAS_PADDING ? pad * 2 : pad;
	if (pad > RENDER_TEXT_ATLAS_PADDING)
	{
		if (width <= 0 || height <= 0 || width + pad * 2 > page.width || height + pad * 2 > page.height) return false;
		if (page.shelves.len() > 0)
		{
			RenderAtlasShelf last = page.shelves.get(page.shelves.len() - 1);
			if (last.cursor_x < page.width - width - pad * 2)
			{
				*out_shelf = (int)page.shelves.len() - 1;
				*out_x = last.cursor_x;
				*out_y = last.y;
				*out_new_y = 0;
				return true;
			}
			int next_y = last.y + last.height + spacing;
			if (next_y + row_height + pad > page.height) return false;
			*out_shelf = -1;
			*out_x = pad;
			*out_y = next_y;
			*out_new_y = next_y;
			return true;
		}
		if (pad + row_height + pad > page.height) return false;
		*out_shelf = -1;
		*out_x = pad;
		*out_y = pad;
		*out_new_y = pad;
		return true;
	}
	for (sz i = 0; i < page.shelves.len(); i++)
	{
		RenderAtlasShelf shelf = page.shelves.get(i);
		if (height <= shelf.height && shelf.cursor_x + width <= page.width - pad)
		{
			*out_shelf = (int)i;
			*out_x = shelf.cursor_x;
			*out_y = shelf.y;
			*out_new_y = 0;
			return true;
		}
	}
	int next_y = pad;
	if (page.shelves.len() > 0)
	{
		RenderAtlasShelf last = page.shelves.get(page.shelves.len() - 1);
		next_y = last.y + last.height + spacing;
	}
	if (next_y + height > page.height - pad) return false;
	*out_shelf = -1;
	*out_x = pad;
	*out_y = next_y;
	*out_new_y = next_y;
	return true;
}

fn void render_atlas_page_commit(RenderFontPage* page, int shelf_index, int x, int row_height, int width, int new_y)
{
	int pad     = page.padding > 0 ? page.padding : RENDER_TEXT_ATLAS_PADDING;
	int spacing = pad > RENDER_TEXT_ATLAS_PADDING ? pad * 2 : pad;
	if (shelf_index >= 0)
	{
		RenderAtlasShelf* shelf = page.shelves.get_ref(shelf_index);
		shelf.cursor_x = x + width + spacing;
		return;
	}
	page.shelves.push(
		{
			.y = new_y,
			.height = row_height,
			.cursor_x = x + width + spacing,
		}
	);
}