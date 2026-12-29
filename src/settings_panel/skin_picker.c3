module yun::settings_panel;

import std::io::path;
import yun::config;
import yun::image_picker;
import yun::notify;
import yun::settings;
import yun::skin;

fn bool picker_dir_exists(String path)
{
	return path.len > 0 && path::is_dir((Path)path);
}

fn bool picker_images_dir(String base, String* out)
{
	if (base.len == 0) return false;
	Path? candidate = ((Path)base).append(tmem, "images");
	if (try dir = candidate)
	{
		if (!picker_dir_exists((String)dir)) return false;
		*out = (String)dir;
		return true;
	}
	return false;
}

fn void Panel.open_image_picker(&self, bool project_open, String project_root)
{
	settings::SettingLayer layer = self.scope;
	if (!project_open) layer = settings::SettingLayer.GLOBAL;
	bool project_scope = project_open && layer == settings::SettingLayer.PROJECT;
	@pool()
	{
		String start        = "";
		bool found          = false;
		String root         = project_root;
		String project_base = skin::layer_base(settings::SettingLayer.PROJECT);
		if (project_scope && root.len == 0 && project_base.len > 0)
		{
			String parent;
			if (image_picker::path_parent(project_base, &parent) && parent.len > 0) root = parent;
		}
		if (project_scope)
		{
			found = picker_images_dir(root, &start);
		}
		else
		{
			found = picker_images_dir(skin::layer_base(settings::SettingLayer.GLOBAL), &start);
		}
		if (!found)
		{
			settings::SettingLayer current_layer = project_scope
				? settings::SettingLayer.PROJECT
				: settings::SettingLayer.GLOBAL;
			String current                       = skin::surface_layer_path(tmem, self.skin_surface, current_layer);
			if (current.len > 0)
			{
				if (picker_dir_exists(current))
				{
					start = current;
					found = true;
				}
				else
				{
					String parent;
					if (image_picker::path_parent(current, &parent) && picker_dir_exists(parent))
					{
						start = parent;
						found = true;
					}
				}
			}
		}
		if (!found)
		{
			if (project_scope)
			{
				if (picker_dir_exists(project_base))
				{
					start = project_base;
					found = true;
				}
				else if (picker_dir_exists(root))
				{
					start = root;
					found = true;
				}
			}
			else
			{
				String global_base = skin::layer_base(settings::SettingLayer.GLOBAL);
				if (picker_dir_exists(global_base))
				{
					start = global_base;
					found = true;
				}
			}
		}
		if (!found || start.len == 0) start = ".";
		(void)self.image_picker.open_at(start);
	};
}

fn void Panel.accept_image_picker(
	&self,
	config::Config* config,
	bool project_open,
	String project_root,
	notify::Notifier* notifier
)
{
	String selected = self.image_picker.result_view();
	if (selected.len == 0) return;
	settings::SettingLayer layer = self.scope;
	if (!project_open) layer = settings::SettingLayer.GLOBAL;
	skin::set_surface_image(self.skin_surface, selected, layer);
	self.persist(config, project_open, project_root);
	if (notifier != null) notifier.push("Skin image updated");
	self.image_picker.cancel();
}

fn void Panel.reset_skin_selected(
	&self,
	config::Config* config,
	bool project_open,
	String project_root,
	notify::Notifier* notifier
)
{
	int index = self.selected_skin();
	if (index < 0) return;
	SkinItem item                = (SkinItem)index;
	settings::SettingLayer layer = self.scope;
	if (!project_open) layer = settings::SettingLayer.GLOBAL;
	switch (item)
	{
		case SkinItem.PRESET:
			skin::clear_preset(layer);
		case SkinItem.CARD_STYLE:
			skin::clear_card_style(layer);
		case SkinItem.FOLDER_STYLE:
			skin::clear_folder_style(layer);
		case SkinItem.CLOSED_HEIGHT:
			skin::clear_closed_height(layer);
		case SkinItem.LANGUAGE_COLORS:
			skin::clear_language_colors(layer);
		case SkinItem.IMAGE_SCOPE:
			skin::clear_image_scope(layer);
		case SkinItem.CARD_LAYOUT:
			if (config == null) return;
			config.settings.clear(settings::SettingId.CANVAS_CARD_LAYOUT, layer);
		case SkinItem.SURFACE:
			skin::clear_surface(self.skin_surface, layer);
		case SkinItem.BROWSE:
			return;
		case SkinItem.IMAGE:
		case SkinItem.FIT:
		case SkinItem.OPACITY:
		case SkinItem.TINT:
		case SkinItem.SCRIM:
		case SkinItem.SPEED:
		case SkinItem.FPS:
			{
				int field = skin_field_for(item);
				if (field < 0) return;
				skin::clear_surface_field(self.skin_surface, (skin::SurfaceField)field, layer);
			}
		case SkinItem.RELOAD:
			return;
		case SkinItem.RESET:
			skin::clear_layer(layer);
		case SkinItem.COUNT:
			return;
	}
	self.persist(config, project_open, project_root);
	if (notifier != null) notifier.push("Skin override cleared");
}