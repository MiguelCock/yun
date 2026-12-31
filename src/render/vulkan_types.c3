module yun::render;

alias VulkanInstance = void*;
alias VulkanPhysicalDevice = void*;
alias VulkanDevice = void*;
alias VulkanQueue = void*;
alias VulkanCommandBuffer = void*;
alias VulkanImage = ulong;
alias VulkanImageView = ulong;
alias VulkanDeviceMemory = ulong;
alias VulkanBuffer = ulong;
alias VulkanRenderPass = ulong;
alias VulkanFramebuffer = ulong;
alias VulkanShaderModule = ulong;
alias VulkanPipelineLayout = ulong;
alias VulkanPipeline = ulong;
alias VulkanCommandPool = ulong;
alias VulkanResult = int;
alias VulkanDeviceSize = ulong;

const int VK_SUCCESS                                                  = 0;
const int VK_STRUCTURE_TYPE_APPLICATION_INFO                          = 0;
const int VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO                      = 1;
const int VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO                  = 2;
const int VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO                        = 3;
const int VK_STRUCTURE_TYPE_SUBMIT_INFO                               = 4;
const int VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO                      = 5;
const int VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO                        = 12;
const int VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO                         = 14;
const int VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO                    = 15;
const int VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO                 = 16;
const int VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO         = 18;
const int VK_STRUCTURE_TYPE_PIPELINE_VERTEX_INPUT_STATE_CREATE_INFO   = 19;
const int VK_STRUCTURE_TYPE_PIPELINE_INPUT_ASSEMBLY_STATE_CREATE_INFO = 20;
const int VK_STRUCTURE_TYPE_PIPELINE_VIEWPORT_STATE_CREATE_INFO       = 22;
const int VK_STRUCTURE_TYPE_PIPELINE_RASTERIZATION_STATE_CREATE_INFO  = 23;
const int VK_STRUCTURE_TYPE_PIPELINE_MULTISAMPLE_STATE_CREATE_INFO    = 24;
const int VK_STRUCTURE_TYPE_PIPELINE_COLOR_BLEND_STATE_CREATE_INFO    = 26;
const int VK_STRUCTURE_TYPE_PIPELINE_DYNAMIC_STATE_CREATE_INFO        = 27;
const int VK_STRUCTURE_TYPE_GRAPHICS_PIPELINE_CREATE_INFO             = 28;
const int VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO               = 30;
const int VK_STRUCTURE_TYPE_FRAMEBUFFER_CREATE_INFO                   = 37;
const int VK_STRUCTURE_TYPE_RENDER_PASS_CREATE_INFO                   = 38;
const int VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO                  = 39;
const int VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO              = 40;
const int VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO                 = 42;
const int VK_STRUCTURE_TYPE_RENDER_PASS_BEGIN_INFO                    = 43;

const int VK_IMAGE_TYPE_2D                                 = 1;
const int VK_FORMAT_R8G8B8A8_UNORM                         = 37;
const int VK_FORMAT_R32G32_SFLOAT                          = 103;
const int VK_FORMAT_R32G32B32A32_SFLOAT                    = 109;
const int VK_IMAGE_TILING_OPTIMAL                          = 0;
const int VK_SHARING_MODE_EXCLUSIVE                        = 0;
const int VK_IMAGE_LAYOUT_UNDEFINED                        = 0;
const int VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL         = 2;
const int VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL             = 6;
const int VK_IMAGE_VIEW_TYPE_2D                            = 1;
const int VK_COMPONENT_SWIZZLE_IDENTITY                    = 0;
const int VK_IMAGE_ASPECT_COLOR_BIT                        = 0x1;
const int VK_SAMPLE_COUNT_1_BIT                            = 0x1;
const uint VK_IMAGE_USAGE_TRANSFER_SRC_BIT                 = 0x1;
const uint VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT             = 0x10;
const uint VK_BUFFER_USAGE_TRANSFER_DST_BIT                = 0x2;
const uint VK_BUFFER_USAGE_VERTEX_BUFFER_BIT               = 0x80;
const uint VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT             = 0x1;
const uint VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT             = 0x2;
const uint VK_MEMORY_PROPERTY_HOST_COHERENT_BIT            = 0x4;
const uint VK_QUEUE_GRAPHICS_BIT                           = 0x1;
const uint VK_SHADER_STAGE_VERTEX_BIT                      = 0x1;
const uint VK_SHADER_STAGE_FRAGMENT_BIT                    = 0x10;
const uint VK_PIPELINE_STAGE_TOP_OF_PIPE_BIT               = 0x1;
const uint VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT   = 0x400;
const uint VK_PIPELINE_STAGE_TRANSFER_BIT                  = 0x1000;
const uint VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT            = 0x100;
const uint VK_ACCESS_TRANSFER_READ_BIT                     = 0x800;
const uint VK_ACCESS_TRANSFER_WRITE_BIT                    = 0x1000;
const int VK_PIPELINE_BIND_POINT_GRAPHICS                  = 0;
const int VK_ATTACHMENT_LOAD_OP_CLEAR                      = 1;
const int VK_ATTACHMENT_LOAD_OP_DONT_CARE                  = 2;
const int VK_ATTACHMENT_STORE_OP_STORE                     = 0;
const int VK_ATTACHMENT_STORE_OP_DONT_CARE                 = 1;
const int VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST              = 3;
const int VK_POLYGON_MODE_FILL                             = 0;
const int VK_CULL_MODE_NONE                                = 0;
const int VK_FRONT_FACE_COUNTER_CLOCKWISE                  = 0;
const int VK_VERTEX_INPUT_RATE_VERTEX                      = 0;
const int VK_DYNAMIC_STATE_VIEWPORT                        = 0;
const int VK_DYNAMIC_STATE_SCISSOR                         = 1;
const uint VK_SUBPASS_EXTERNAL                             = 0xFFFFFFFF;
const int VK_SUBPASS_CONTENTS_INLINE                       = 0;
const uint VK_COMMAND_POOL_CREATE_RESET_COMMAND_BUFFER_BIT = 0x2;
const uint VK_COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT     = 0x1;
const int VK_COMMAND_BUFFER_LEVEL_PRIMARY                  = 0;
const int VK_PHYSICAL_DEVICE_TYPE_CPU                      = 4;

struct VulkanApplicationInfo
{
	int s_type;
	void* p_next;
	ZString application_name;
	uint application_version;
	ZString engine_name;
	uint engine_version;
	uint api_version;
}

struct VulkanInstanceCreateInfo
{
	int s_type;
	void* p_next;
	uint flags;
	VulkanApplicationInfo* application_info;
	uint enabled_layer_count;
	void* enabled_layer_names;
	uint enabled_extension_count;
	void* enabled_extension_names;
}

struct VulkanExtent2D
{
	uint width;
	uint height;
}

struct VulkanExtent3D
{
	uint width;
	uint height;
	uint depth;
}

struct VulkanOffset2D
{
	int x;
	int y;
}

struct VulkanOffset3D
{
	int x;
	int y;
	int z;
}

struct VulkanRect2D
{
	VulkanOffset2D offset;
	VulkanExtent2D extent;
}

struct VulkanMemoryType
{
	uint property_flags;
	uint heap_index;
}

struct VulkanMemoryHeap
{
	ulong size;
	uint flags;
}

struct VulkanPhysicalDeviceMemoryProperties
{
	uint memory_type_count;
	VulkanMemoryType[32] memory_types;
	uint memory_heap_count;
	VulkanMemoryHeap[16] memory_heaps;
}

struct VulkanPhysicalDeviceProperties
{
	uint api_version;
	uint driver_version;
	uint vendor_id;
	uint device_id;
	int device_type;
	char[256] device_name;
	char[16] pipeline_cache_uuid;
	uint limits_pad;
	uint max_image_dimension_1d;
	uint max_image_dimension_2d;
	uint max_image_dimension_3d;
	uint max_image_dimension_cube;
	uint max_image_array_layers;
	ulong[240] limits_padding;
}

struct VulkanQueueFamilyProperties
{
	uint queue_flags;
	uint queue_count;
	uint timestamp_valid_bits;
	VulkanExtent3D min_image_transfer_granularity;
}

struct VulkanDeviceQueueCreateInfo
{
	int s_type;
	void* p_next;
	uint flags;
	uint queue_family_index;
	uint queue_count;
	float* queue_priorities;
}

struct VulkanDeviceCreateInfo
{
	int s_type;
	void* p_next;
	uint flags;
	uint queue_create_info_count;
	VulkanDeviceQueueCreateInfo* queue_create_infos;
	uint enabled_layer_count;
	void* enabled_layer_names;
	uint enabled_extension_count;
	void* enabled_extension_names;
	void* enabled_features;
}

struct VulkanMemoryRequirements
{
	ulong size;
	ulong alignment;
	uint memory_type_bits;
}

struct VulkanMemoryAllocateInfo
{
	int s_type;
	void* p_next;
	ulong allocation_size;
	uint memory_type_index;
}

struct VulkanSubresourceLayers
{
	uint aspect_mask;
	uint mip_level;
	uint base_array_layer;
	uint layer_count;
}

struct VulkanImageSubresourceRange
{
	uint aspect_mask;
	uint base_mip_level;
	uint level_count;
	uint base_array_layer;
	uint layer_count;
}

struct VulkanComponentMapping
{
	int r;
	int g;
	int b;
	int a;
}

struct VulkanImageCreateInfo
{
	int s_type;
	void* p_next;
	uint flags;
	int image_type;
	int format;
	VulkanExtent3D extent;
	uint mip_levels;
	uint array_layers;
	int samples;
	int tiling;
	uint usage;
	int sharing_mode;
	uint queue_family_index_count;
	uint* queue_family_indices;
	int initial_layout;
}

struct VulkanImageViewCreateInfo
{
	int s_type;
	void* p_next;
	uint flags;
	VulkanImage image;
	int view_type;
	int format;
	VulkanComponentMapping components;
	VulkanImageSubresourceRange subresource_range;
}

struct VulkanBufferCreateInfo
{
	int s_type;
	void* p_next;
	uint flags;
	ulong size;
	uint usage;
	int sharing_mode;
	uint queue_family_index_count;
	uint* queue_family_indices;
}

struct VulkanBufferImageCopy
{
	ulong buffer_offset;
	uint buffer_row_length;
	uint buffer_image_height;
	VulkanSubresourceLayers image_subresource;
	VulkanOffset3D image_offset;
	VulkanExtent3D image_extent;
}

struct VulkanShaderModuleCreateInfo
{
	int s_type;
	void* p_next;
	uint flags;
	usz code_size;
	uint* code;
}