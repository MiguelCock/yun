module yun::settings_panel;

import yun::image_picker;
import yun::settings;
import yun::skin;

fn String skin_item_label(SkinItem item)
{
	switch (item)
	{
		case SkinItem.PRESET:
			return "Preset";
		case SkinItem.CARD_STYLE:
			return "Card style";
		case SkinItem.FOLDER_STYLE:
			return "Folder style";
		case SkinItem.CLOSED_HEIGHT:
			return "Closed height";
		case SkinItem.LANGUAGE_COLORS:
			return "Language colors";
		case SkinItem.IMAGE_SCOPE:
			return "Wallpaper scope";
		case SkinItem.CARD_LAYOUT:
			return "Card layout";
		case SkinItem.SURFACE:
			return "Surface";
		case SkinItem.IMAGE:
			return "Image";
		case SkinItem.BROWSE:
			return "Browse for image…";
		case SkinItem.FIT:
			return "Fit";
		case SkinItem.OPACITY:
			return "Opacity";
		case SkinItem.TINT:
			return "Tint";
		case SkinItem.SCRIM:
			return "Scrim";
		case SkinItem.SPEED:
			return "Speed";
		case SkinItem.FPS:
			return "FPS";
		case SkinItem.RELOAD:
			return "Reload skin";
		case SkinItem.RESET:
			return "Reset skin page";
		case SkinItem.COUNT:
			return "";
	}
}

fn String skin_item_key(SkinItem item)
{
	switch (item)
	{
		case SkinItem.PRESET:
			return "skin_preset";
		case SkinItem.CARD_STYLE:
			return "skin_card_style";
		case SkinItem.FOLDER_STYLE:
			return "skin_folder_style";
		case SkinItem.CLOSED_HEIGHT:
			return "skin_closed_height";
		case SkinItem.LANGUAGE_COLORS:
			return "skin_language_colors";
		case SkinItem.IMAGE_SCOPE:
			return "skin_image_scope";
		case SkinItem.CARD_LAYOUT:
			return "canvas_card_layout";
		case SkinItem.SURFACE:
			return "skin_surface";
		case SkinItem.IMAGE:
			return "skin_surface_image";
		case SkinItem.BROWSE:
			return "skin_surface_browse";
		case SkinItem.FIT:
			return "skin_surface_fit";
		case SkinItem.OPACITY:
			return "skin_surface_opacity";
		case SkinItem.TINT:
			return "skin_surface_tint";
		case SkinItem.SCRIM:
			return "skin_surface_scrim";
		case SkinItem.SPEED:
			return "skin_surface_speed";
		case SkinItem.FPS:
			return "skin_surface_fps";
		case SkinItem.RELOAD:
			return "skin_reload";
		case SkinItem.RESET:
			return "skin_reset";
		case SkinItem.COUNT:
			return "";
	}
}

fn String skin_item_description(SkinItem item)
{
	switch (item)
	{
		case SkinItem.PRESET:
			return "Style profile: Swiss classic, paper stationery, blueprint, or CRT terminal. Follows the active theme palette and polarity.";
		case SkinItem.CARD_STYLE:
			return "Card shell: Swiss flat, paper, blueprint, or terminal. Derived from the active theme palette and polarity.";
		case SkinItem.FOLDER_STYLE:
			return "Folder silhouette: classic, explorer file folder, desk letter tray, or archive box. Shell material follows the style.";
		case SkinItem.CLOSED_HEIGHT:
			return "Height of closed file cards in pixels (40-240).";
		case SkinItem.LANGUAGE_COLORS:
			return "Tint card accents by the file language.";
		case SkinItem.IMAGE_SCOPE:
			return "Show card and folder wallpapers on the selection only, or on everything.";
		case SkinItem.CARD_LAYOUT:
			return "Arrange cards as a grid, a cascading deck, or a fanned deck.";
		case SkinItem.SURFACE:
			return "Choose which UI surface the fields below edit.";
		case SkinItem.IMAGE:
			return "Relative paths resolve from the config folder. Drop a PNG, JPG, JPEG, GIF, or BMP here.";
		case SkinItem.BROWSE:
			return "Pick a PNG, JPG, JPEG, GIF, or BMP image, starting from the project or config images folder when present.";
		case SkinItem.FIT:
			return "How the image fills the surface: cover, contain, stretch, or tile.";
		case SkinItem.OPACITY:
			return "Surface image opacity (0-1).";
		case SkinItem.TINT:
			return "Tint colour as #rrggbb or #rrggbbaa.";
		case SkinItem.SCRIM:
			return "Overlay colour as #rrggbb or #rrggbbaa.";
		case SkinItem.SPEED:
			return "Animation speed multiplier (0 stops animated images).";
		case SkinItem.FPS:
			return "Frame rate for animated images.";
		case SkinItem.RELOAD:
			return "Re-read the global and project skin sections from disk.";
		case SkinItem.RESET:
			return "Clear every skin override in the current scope.";
		case SkinItem.COUNT:
			return "";
	}
}

fn bool skin_item_is_text(SkinItem item)
{
	return item == SkinItem.IMAGE || item == SkinItem.TINT || item == SkinItem.SCRIM;
}

fn bool image_path_supported(String path)
{
	return image_picker::image_path_supported(path);
}

fn int skin_field_for(SkinItem item)
{
	switch (item)
	{
		case SkinItem.IMAGE:
			return (int)skin::SurfaceField.IMAGE;
		case SkinItem.FIT:
			return (int)skin::SurfaceField.FIT;
		case SkinItem.OPACITY:
			return (int)skin::SurfaceField.OPACITY;
		case SkinItem.TINT:
			return (int)skin::SurfaceField.TINT;
		case SkinItem.SCRIM:
			return (int)skin::SurfaceField.SCRIM;
		case SkinItem.SPEED:
			return (int)skin::SurfaceField.SPEED;
		case SkinItem.FPS:
			return (int)skin::SurfaceField.FPS;
		default:
			return -1;
	}
}

fn bool skin_item_matches(SkinItem item, String query)
{
	return matches("skin", skin_item_label(item), skin_item_key(item), skin_item_description(item), query);
}

fn void Panel.push_skin_rows(&self, String group, SkinItem[] items, String query)
{
	bool wrote_header = false;
	foreach (SkinItem item : items)
	{
		if (!skin_item_matches(item, query)) continue;
		if (!wrote_header)
		{
			self.rows.push({ .kind = RowKind.HEADER, .section = group, .page = settings::SettingPage.SKIN });
			wrote_header = true;
		}
		self.rows.push(
			{
				.kind = RowKind.SKIN,
				.skin = item,
				.section = group,
				.page = settings::SettingPage.SKIN,
			}
		);
	}
}

fn void Panel.build_skin_rows(&self, String query)
{
	self.push_skin_rows("Style", SKIN_STYLE_ITEMS, query);
	self.push_skin_rows("Surface", SKIN_SURFACE_ITEMS, query);
	self.push_skin_rows("Actions", SKIN_ACTION_ITEMS, query);
}