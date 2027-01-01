module yun::render;

const int RENDER_SPV_MATERIAL_ROUNDED_FRAG_WORDS      = 1195;
const int RENDER_SPV_MATERIAL_INNER_SHADOW_FRAG_WORDS = 1384;
const int RENDER_SPV_MATERIAL_GLASS_FRAG_WORDS        = 2668;

fn void render_spv_material_rounded_frag_fill(uint* out)
{
	usz offset = 0;
	foreach (word : RENDER_SPV_MATERIAL_ROUNDED_FRAG_0) out[offset++] = word;
	foreach (word : RENDER_SPV_MATERIAL_ROUNDED_FRAG_1) out[offset++] = word;
	foreach (word : RENDER_SPV_MATERIAL_ROUNDED_FRAG_2) out[offset++] = word;
}

fn void render_spv_material_inner_shadow_frag_fill(uint* out)
{
	usz offset = 0;
	foreach (word : RENDER_SPV_MATERIAL_INNER_SHADOW_FRAG_0) out[offset++] = word;
	foreach (word : RENDER_SPV_MATERIAL_INNER_SHADOW_FRAG_1) out[offset++] = word;
	foreach (word : RENDER_SPV_MATERIAL_INNER_SHADOW_FRAG_2) out[offset++] = word;
	foreach (word : RENDER_SPV_MATERIAL_INNER_SHADOW_FRAG_3) out[offset++] = word;
}

fn void render_spv_material_glass_frag_fill(uint* out)
{
	usz offset = 0;
	foreach (word : RENDER_SPV_MATERIAL_GLASS_FRAG_0) out[offset++] = word;
	foreach (word : RENDER_SPV_MATERIAL_GLASS_FRAG_1) out[offset++] = word;
	foreach (word : RENDER_SPV_MATERIAL_GLASS_FRAG_2) out[offset++] = word;
	foreach (word : RENDER_SPV_MATERIAL_GLASS_FRAG_3) out[offset++] = word;
	foreach (word : RENDER_SPV_MATERIAL_GLASS_FRAG_4) out[offset++] = word;
	foreach (word : RENDER_SPV_MATERIAL_GLASS_FRAG_5) out[offset++] = word;
	foreach (word : RENDER_SPV_MATERIAL_GLASS_FRAG_6) out[offset++] = word;
}