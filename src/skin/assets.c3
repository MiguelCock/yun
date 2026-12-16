module yun::skin;

import raylib6::rl;
import std::collections::list;
import yun::image;

struct Asset
{
	String path;
	List{RLTexture2D} frames;
	usz texture_bytes;
	ulong last_used;
	int source_frames;
	int loaded_limit;
	int frame_width;
	int frame_height;
	int refs;
	bool attempted;
	bool ok;
}

List{Asset} g_assets;
usz g_asset_texture_bytes = 0;
ulong g_asset_tick        = 0;

fn ulong next_asset_tick()
{
	g_asset_tick++;
	return g_asset_tick;
}

fn void touch_asset(Asset* entry)
{
	entry.last_used = next_asset_tick();
}

fn void trim_asset_frames(Asset* entry, int keep)
{
	if (keep < 0) keep = 0;
	while (entry.frames.len() > (sz)keep)
	{
		sz last         = entry.frames.len() - 1;
		RLTexture2D tex = entry.frames[last];
		usz bytes       = image::texture_memory_bytes(tex.width, tex.height);
		if (g_graphics_ready && tex.is_valid()) rl::unload_texture(tex);
		entry.frames.remove_at(last);
		if (bytes <= entry.texture_bytes)
		{
			entry.texture_bytes -= bytes;
		}
		else
		{
			entry.texture_bytes = 0;
		}
		if (bytes <= g_asset_texture_bytes)
		{
			g_asset_texture_bytes -= bytes;
		}
		else
		{
			g_asset_texture_bytes = 0;
		}
	}
	if (entry.loaded_limit > keep) entry.loaded_limit = keep;
	entry.ok = entry.frames.len() > 0;
}

fn void unload_asset_frames(Asset* entry)
{
	trim_asset_frames(entry, 0);
	entry.loaded_limit = 0;
}

fn void clear_assets()
{
	if (!g_state_ready) return;
	for (sz i = 0; i < g_assets.len(); i++)
	{
		Asset* entry = &g_assets[i];
		unload_asset_frames(entry);
		entry.frames.free();
		if (entry.path.len) entry.path.free(g_allocator);
		entry.path = "";
	}
	g_assets.clear();
	g_asset_texture_bytes = 0;
}

fn void retry_failed_assets()
{
	if (!g_state_ready) return;
	for (sz i = 0; i < g_assets.len(); i++)
	{
		Asset* entry = &g_assets[i];
		if (entry.ok) continue;
		unload_asset_frames(entry);
		entry.attempted = false;
		entry.source_frames = 0;
		entry.loaded_limit = 0;
		entry.frame_width = 0;
		entry.frame_height = 0;
		entry.ok = false;
	}
}

fn void forget_failed_assets()
{
	if (!g_state_ready) return;
	for (sz i = g_assets.len(); i > 0; i--)
	{
		Asset* entry = &g_assets[i - 1];
		if (entry.refs > 0 || !entry.attempted || entry.ok || entry.source_frames > 0 || entry.frames.len() > 0)
		{
			continue;
		}
		unload_asset_frames(entry);
		entry.frames.free();
		if (entry.path.len) entry.path.free(g_allocator);
		g_assets.remove_at(i - 1);
	}
}

fn RLImage frame_view(RLImage image, int index)
{
	int frame_bytes = rl::get_pixel_data_size(image.width, image.height, image.format);
	return {
		.data = (char*)image.data + (usz)index * (usz)frame_bytes,
		.width = image.width,
		.height = image.height,
		.mipmaps = 1,
		.format = image.format,
	};
}

fn bool fits_texture_budget(usz needed_bytes)
{
	if (g_asset_texture_bytes > TEXTURE_BUDGET_BYTES) return false;
	return needed_bytes <= TEXTURE_BUDGET_BYTES - g_asset_texture_bytes;
}

fn sz lru_unreferenced_index()
{
	sz best         = -1;
	ulong best_used =  0;
	for (sz i = 0; i < g_assets.len(); i++)
	{
		Asset* entry = &g_assets[i];
		if (entry.refs > 0) continue;
		if (entry.frames.len() == 0 && entry.texture_bytes == 0) continue;
		if (best < 0 || entry.last_used < best_used)
		{
			best = i;
			best_used = entry.last_used;
		}
	}
	return best;
}

fn bool evict_asset_at(sz index)
{
	if (index < 0 || index >= g_assets.len()) return false;
	Asset* entry = &g_assets[index];
	if (entry.refs > 0) return false;
	unload_asset_frames(entry);
	entry.frames.free();
	if (entry.path.len) entry.path.free(g_allocator);
	g_assets.remove_at(index);
	return true;
}

fn bool evict_unreferenced_to_fit(usz needed_bytes)
{
	while (!fits_texture_budget(needed_bytes))
	{
		sz index = lru_unreferenced_index();
		if (index < 0) return false;
		if (!evict_asset_at(index)) return false;
	}
	return true;
}

fn Asset* find_asset(String path)
{
	for (sz i = 0; i < g_assets.len(); i++)
	{
		if (g_assets[i].path.compare_to(path) == 0) return &g_assets[i];
	}
	return null;
}

fn Asset* append_asset_stub(String path)
{
	Asset entry;
	entry.path = path.copy(g_allocator);
	entry.frames.init(g_allocator);
	entry.last_used = next_asset_tick();
	g_assets.push(entry);
	return &g_assets[g_assets.len() - 1];
}

fn Asset* find_or_add_asset(String path)
{
	Asset* found = find_asset(path);
	if (!found) return append_asset_stub(path);
	return found;
}

fn int sync_asset_refs()
{
	for (sz i = 0; i < g_assets.len(); i++) g_assets[i].refs = 0;
	int active = 0;
	for (int i = 0; i < (int)SurfaceId.COUNT; i++)
	{
		String path = g_skin.surfaces[i].path;
		if (path.len == 0) continue;
		Asset* entry = find_or_add_asset(path);
		if (entry.refs == 0) active++;
		entry.refs++;
	}
	return active;
}

fn RLImage prepare_frame(RLImage frame, bool* copied)
{
	*copied = false;
	if (frame.format != rl::RLPixelFormat.UNCOMPRESSED_R8G8B8A8)
	{
		frame = rl::image_copy(frame);
		*copied = true;
		rl::image_format(&frame, rl::RLPixelFormat.UNCOMPRESSED_R8G8B8A8);
	}
	if (frame.width > MAX_GIF_DIM || frame.height > MAX_GIF_DIM)
	{
		if (!*copied)
		{
			frame = rl::image_copy(frame);
			*copied = true;
		}
		int width  = 0;
		int height = 0;
		image::scaled_dimensions(frame.width, frame.height, MAX_GIF_DIM, &width, &height);
		rl::image_resize(&frame, width, height);
	}
	return frame;
}

fn void load_asset_entry(String path, usz budget)
{
	Asset* entry = find_asset(path);
	if (!entry) return;

	image::DecodedAnimation? decoded = image::load_animation(path);
	if (catch err = decoded)
	{
		unload_asset_frames(entry);
		entry.attempted = true;
		entry.source_frames = 0;
		entry.frame_width = 0;
		entry.frame_height = 0;
		entry.loaded_limit = 0;
		entry.ok = false;
		return;
	}
	image::DecodedAnimation animation = decoded;
	int source_frames                 = animation.frames;
	if (source_frames > MAX_GIF_FRAMES) source_frames = MAX_GIF_FRAMES;
	int frame_width  = 0;
	int frame_height = 0;
	image::scaled_dimensions(animation.image.width, animation.image.height, MAX_GIF_DIM, &frame_width, &frame_height);

	entry.attempted = true;
	entry.source_frames = source_frames;
	entry.frame_width = frame_width;
	entry.frame_height = frame_height;

	usz frame_bytes = image::texture_memory_bytes(frame_width, frame_height);
	int limit       = frame_limit_for_budget(frame_width, frame_height, source_frames, budget);
	if (frame_width <= 0 || frame_height <= 0 || source_frames <= 0 || limit <= 0 || frame_bytes == 0)
	{
		unload_asset_frames(entry);
		entry.loaded_limit = 0;
		entry.ok = false;
		animation.free();
		return;
	}

	unload_asset_frames(entry);
	usz planned = frames_memory_bytes(frame_width, frame_height, limit);
	(void)evict_unreferenced_to_fit(planned);
	if (!fits_texture_budget(planned))
	{
		usz available = g_asset_texture_bytes < TEXTURE_BUDGET_BYTES ? TEXTURE_BUDGET_BYTES - g_asset_texture_bytes : 0;
		usz fit       = available / frame_bytes;
		if (fit < (usz)limit) limit = (int)fit;
		if (limit <= 0)
		{
			animation.free();
			return;
		}
		planned = frames_memory_bytes(frame_width, frame_height, limit);
		(void)evict_unreferenced_to_fit(planned);
	}

	Asset* refound = find_asset(path);
	if (!refound)
	{
		animation.free();
		return;
	}
	entry = refound;
	for (int f = 0; f < limit; f++)
	{
		RLImage frame = frame_view(animation.image, f);
		bool copied   = false;
		frame = prepare_frame(frame, &copied);
		usz bytes = image::texture_memory_bytes(frame.width, frame.height);
		if (!fits_texture_budget(bytes))
		{
			if (copied) rl::unload_image(frame);
			break;
		}
		RLTexture2D texture = rl::load_texture_from_image(frame);
		if (texture.is_valid())
		{
			texture.set_filter(rl::RLTextureFilter.BILINEAR);
			usz texture_bytes = image::texture_memory_bytes(texture.width, texture.height);
			if (fits_texture_budget(texture_bytes))
			{
				entry.frames.push(texture);
				entry.texture_bytes += texture_bytes;
				g_asset_texture_bytes += texture_bytes;
			}
			else if (g_graphics_ready)
			{
				rl::unload_texture(texture);
			}
		}
		if (copied) rl::unload_image(frame);
	}
	entry.loaded_limit = limit;
	entry.ok = entry.frames.len() > 0;
	if (!entry.ok)
	{
		entry.source_frames = 0;
		entry.frame_width = 0;
		entry.frame_height = 0;
	}
	animation.free();
}

fn void ensure_asset_loaded(String path, usz budget)
{
	Asset* entry = find_asset(path);
	if (!entry) return;
	if (entry.refs <= 0) return;
	if (entry.frames.len() > 0)
	{
		int source = entry.source_frames > 0 ? entry.source_frames : (int)entry.frames.len();
		int target = frame_limit_for_budget(entry.frame_width, entry.frame_height, source, budget);
		if (target <= 0)
		{
			unload_asset_frames(entry);
			entry.loaded_limit = 0;
			return;
		}
		if ((int)entry.frames.len() > target)
		{
			trim_asset_frames(entry, target);
			entry.loaded_limit = target;
			return;
		}
		if (entry.loaded_limit == target) return;
		if (target < entry.loaded_limit)
		{
			entry.loaded_limit = target;
			return;
		}
		load_asset_entry(path, budget);
		return;
	}
	if (entry.attempted)
	{
		if (entry.source_frames <= 0) return;
		if (entry.frame_width <= 0 || entry.frame_height <= 0) return;
		int target = frame_limit_for_budget(entry.frame_width, entry.frame_height, entry.source_frames, budget);
		if (target <= 0)
		{
			entry.loaded_limit = 0;
			return;
		}
		load_asset_entry(path, budget);
		return;
	}
	load_asset_entry(path, budget);
}

fn void prepare_referenced_assets(int active_assets)
{
	if (active_assets <= 0)
	{
		(void)evict_unreferenced_to_fit(0);
		return;
	}
	usz budget = texture_budget_for_assets(active_assets);
	for (sz i = 0; i < g_assets.len(); i++)
	{
		Asset* entry = &g_assets[i];
		if (entry.refs <= 0) continue;
		if (entry.frames.len() == 0) continue;
		int source = entry.source_frames > 0 ? entry.source_frames : (int)entry.frames.len();
		int target = frame_limit_for_budget(entry.frame_width, entry.frame_height, source, budget);
		if (target <= 0)
		{
			unload_asset_frames(entry);
			entry.loaded_limit = 0;
			continue;
		}
		if ((int)entry.frames.len() > target) trim_asset_frames(entry, target);
	}
	for (int i = 0; i < (int)SurfaceId.COUNT; i++)
	{
		String path = g_skin.surfaces[i].path;
		if (path.len == 0) continue;
		ensure_asset_loaded(path, budget);
	}
	(void)evict_unreferenced_to_fit(0);
}

fn void probe_asset_entry(Asset* entry)
{
	if (!entry || entry.attempted) return;
	image::DecodedAnimation? decoded = image::load_animation(entry.path);
	if (catch err = decoded)
	{
		entry.attempted = true;
		entry.ok = false;
		entry.source_frames = 0;
		entry.frame_width = 0;
		entry.frame_height = 0;
		entry.loaded_limit = 0;
		return;
	}
	image::DecodedAnimation animation = decoded;
	int source_frames                 = animation.frames;
	if (source_frames > MAX_GIF_FRAMES) source_frames = MAX_GIF_FRAMES;
	int frame_width  = 0;
	int frame_height = 0;
	image::scaled_dimensions(animation.image.width, animation.image.height, MAX_GIF_DIM, &frame_width, &frame_height);
	entry.attempted = true;
	entry.source_frames = source_frames;
	entry.frame_width = frame_width;
	entry.frame_height = frame_height;
	entry.loaded_limit = 0;
	entry.ok = frame_width > 0 && frame_height > 0 && source_frames > 0;
	animation.free();
}

fn bool asset_ready(Asset* entry)
{
	if (!entry) return false;
	if (g_graphics_ready) return entry.ok && entry.frames.len() > 0;
	if (!entry.attempted) probe_asset_entry(entry);
	return entry.ok;
}

fn void sync_assets()
{
	if (!g_state_ready) return;
	int active = sync_asset_refs();
	if (!g_graphics_ready) return;
	prepare_referenced_assets(active);
}