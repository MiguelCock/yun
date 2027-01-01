module yun::skin;

import yun::image;

const usz TEXTURE_BUDGET_BYTES = 128 * 1024 * 1024;

fn usz texture_budget_for_assets(int active_assets)
{
	if (active_assets <= 0) return TEXTURE_BUDGET_BYTES;
	return TEXTURE_BUDGET_BYTES / (usz)active_assets;
}

fn int frame_limit_for_budget(int width, int height, int source_frames, usz budget)
{
	if (source_frames <= 0) return 0;
	if (source_frames > MAX_GIF_FRAMES) source_frames = MAX_GIF_FRAMES;
	usz frame_bytes = image::texture_memory_bytes(width, height);
	if (frame_bytes == 0) return 0;
	usz fit = budget / frame_bytes;
	if (fit == 0) return 0;
	if (fit > (usz)source_frames) return source_frames;
	return (int)fit;
}

fn int frame_limit_for_asset(int width, int height, int source_frames, int active_assets)
{
	return frame_limit_for_budget(width, height, source_frames, texture_budget_for_assets(active_assets));
}

fn usz frames_memory_bytes(int width, int height, int frames)
{
	if (frames <= 0) return 0;
	usz frame_bytes = image::texture_memory_bytes(width, height);
	if (frame_bytes == 0) return 0;
	return frame_bytes * (usz)frames;
}
struct TextureBudget
{
	usz limit;
	usz used;
}

fn void texture_budget_init(TextureBudget* budget, usz limit)
{
	if (budget == null) return;
	budget.limit = limit;
	budget.used = 0;
}

fn bool texture_budget_reserve(TextureBudget* budget, usz bytes)
{
	if (budget == null) return false;
	if (budget.used > budget.limit) return false;
	if (bytes > budget.limit - budget.used) return false;
	budget.used += bytes;
	return true;
}

fn void texture_budget_release(TextureBudget* budget, usz bytes)
{
	if (budget == null) return;
	if (bytes >= budget.used)
	{
		budget.used = 0;
		return;
	}
	budget.used -= bytes;
}

fn usz texture_budget_remaining(TextureBudget* budget)
{
	if (budget == null || budget.used >= budget.limit) return 0;
	return budget.limit - budget.used;
}