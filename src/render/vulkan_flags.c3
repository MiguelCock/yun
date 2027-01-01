module yun::render;

import vulkan;

const VkImageUsageFlags RENDER_VK_IMAGE_USAGE_TARGET              = (VkImageUsageFlags)(VkImageUsageFlagBits.COLOR_ATTACHMENT_BIT
	| VkImageUsageFlagBits.TRANSFER_SRC_BIT);
const VkBufferUsageFlags RENDER_VK_BUFFER_USAGE_TRANSFER_DST      = (VkBufferUsageFlags)VkBufferUsageFlagBits.TRANSFER_DST_BIT;
const VkBufferUsageFlags RENDER_VK_BUFFER_USAGE_VERTEX            = (VkBufferUsageFlags)VkBufferUsageFlagBits.VERTEX_BUFFER_BIT;
const VkMemoryPropertyFlags RENDER_VK_MEMORY_DEVICE_LOCAL         = (VkMemoryPropertyFlags)VkMemoryPropertyFlagBits.DEVICE_LOCAL_BIT;
const VkMemoryPropertyFlags RENDER_VK_MEMORY_HOST_VISIBLE         = (VkMemoryPropertyFlags)(VkMemoryPropertyFlagBits.HOST_VISIBLE_BIT
	| VkMemoryPropertyFlagBits.HOST_COHERENT_BIT);
const VkImageAspectFlags RENDER_VK_ASPECT_COLOR                   = (VkImageAspectFlags)VkImageAspectFlagBits.COLOR_BIT;
const VkColorComponentFlags RENDER_VK_COLOR_WRITE_ALL             = (VkColorComponentFlags)(VkColorComponentFlagBits.R_BIT
	| VkColorComponentFlagBits.G_BIT
	| VkColorComponentFlagBits.B_BIT
	| VkColorComponentFlagBits.A_BIT);
const VkCullModeFlags RENDER_VK_CULL_NONE                         = (VkCullModeFlags)VkCullModeFlagBits.NONE;
const VkQueueFlags RENDER_VK_QUEUE_GRAPHICS                       = (VkQueueFlags)VkQueueFlagBits.GRAPHICS_BIT;
const VkCommandPoolCreateFlags RENDER_VK_COMMAND_POOL_RESET       = (VkCommandPoolCreateFlags)VkCommandPoolCreateFlagBits.RESET_COMMAND_BUFFER_BIT;
const VkCommandBufferUsageFlags RENDER_VK_COMMAND_BUFFER_ONE_TIME = (VkCommandBufferUsageFlags)VkCommandBufferUsageFlagBits.ONE_TIME_SUBMIT_BIT;
const VkPipelineStageFlags RENDER_VK_STAGE_TOP                    = (VkPipelineStageFlags)VkPipelineStageFlagBits.TOP_OF_PIPE_BIT;
const VkPipelineStageFlags RENDER_VK_STAGE_COLOR_OUTPUT           = (VkPipelineStageFlags)VkPipelineStageFlagBits.COLOR_ATTACHMENT_OUTPUT_BIT;
const VkPipelineStageFlags RENDER_VK_STAGE_TRANSFER               = (VkPipelineStageFlags)VkPipelineStageFlagBits.TRANSFER_BIT;
const VkPipelineStageFlags RENDER_VK_STAGE_BOTTOM                 = (VkPipelineStageFlags)VkPipelineStageFlagBits.BOTTOM_OF_PIPE_BIT;
const VkImageUsageFlags RENDER_VK_IMAGE_USAGE_COLOR_ATTACHMENT    = (VkImageUsageFlags)VkImageUsageFlagBits.COLOR_ATTACHMENT_BIT;
const VkImageUsageFlags RENDER_VK_IMAGE_USAGE_TRANSFER_SRC        = (VkImageUsageFlags)VkImageUsageFlagBits.TRANSFER_SRC_BIT;
const VkAccessFlags RENDER_VK_ACCESS_COLOR_WRITE                  = (VkAccessFlags)VkAccessFlagBits.COLOR_ATTACHMENT_WRITE_BIT;
const VkAccessFlags RENDER_VK_ACCESS_TRANSFER_READ                = (VkAccessFlags)VkAccessFlagBits.TRANSFER_READ_BIT;
const VkImageUsageFlags RENDER_VK_IMAGE_USAGE_TARGET_TEXTURE      = (VkImageUsageFlags)(VkImageUsageFlagBits.COLOR_ATTACHMENT_BIT
	| VkImageUsageFlagBits.TRANSFER_SRC_BIT
	| VkImageUsageFlagBits.SAMPLED_BIT);
const VkImageUsageFlags RENDER_VK_IMAGE_USAGE_DEPTH_STENCIL       = (VkImageUsageFlags)VkImageUsageFlagBits.DEPTH_STENCIL_ATTACHMENT_BIT;
const VkBufferUsageFlags RENDER_VK_BUFFER_USAGE_TRANSFER_SRC      = (VkBufferUsageFlags)VkBufferUsageFlagBits.TRANSFER_SRC_BIT;
const VkBufferUsageFlags RENDER_VK_BUFFER_USAGE_INDEX             = (VkBufferUsageFlags)VkBufferUsageFlagBits.INDEX_BUFFER_BIT;
const VkBufferUsageFlags RENDER_VK_BUFFER_USAGE_UNIFORM           = (VkBufferUsageFlags)VkBufferUsageFlagBits.UNIFORM_BUFFER_BIT;
const VkBufferUsageFlags RENDER_VK_BUFFER_USAGE_STORAGE           = (VkBufferUsageFlags)VkBufferUsageFlagBits.STORAGE_BUFFER_BIT;
const VkImageAspectFlags RENDER_VK_ASPECT_DEPTH_STENCIL           = (VkImageAspectFlags)(VkImageAspectFlagBits.DEPTH_BIT
	| VkImageAspectFlagBits.STENCIL_BIT);
const VkPipelineStageFlags RENDER_VK_STAGE_VERTEX                 = (VkPipelineStageFlags)VkPipelineStageFlagBits.VERTEX_SHADER_BIT;
const VkPipelineStageFlags RENDER_VK_STAGE_FRAGMENT               = (VkPipelineStageFlags)VkPipelineStageFlagBits.FRAGMENT_SHADER_BIT;
const VkPipelineStageFlags RENDER_VK_STAGE_EARLY_DEPTH            = (VkPipelineStageFlags)VkPipelineStageFlagBits.EARLY_FRAGMENT_TESTS_BIT;
const VkPipelineStageFlags RENDER_VK_STAGE_LATE_DEPTH             = (VkPipelineStageFlags)VkPipelineStageFlagBits.LATE_FRAGMENT_TESTS_BIT;
const VkAccessFlags RENDER_VK_ACCESS_SHADER_READ                  = (VkAccessFlags)VkAccessFlagBits.SHADER_READ_BIT;
const VkAccessFlags RENDER_VK_ACCESS_TRANSFER_WRITE               = (VkAccessFlags)VkAccessFlagBits.TRANSFER_WRITE_BIT;
const VkAccessFlags RENDER_VK_ACCESS_NONE                         = (VkAccessFlags)0;
const VkPipelineStageFlags RENDER_VK_STAGE_NONE                   = (VkPipelineStageFlags)0;
const VkPipelineStageFlags RENDER_VK_STAGE_HOST                   = (VkPipelineStageFlags)VkPipelineStageFlagBits.HOST_BIT;
const VkAccessFlags RENDER_VK_ACCESS_HOST_WRITE                   = (VkAccessFlags)VkAccessFlagBits.HOST_WRITE_BIT;
const VkAccessFlags RENDER_VK_ACCESS_HOST_READ                    = (VkAccessFlags)VkAccessFlagBits.HOST_READ_BIT;
const VkAccessFlags RENDER_VK_ACCESS_DEPTH_WRITE                  = (VkAccessFlags)VkAccessFlagBits.DEPTH_STENCIL_ATTACHMENT_WRITE_BIT;
const VkImageUsageFlags RENDER_VK_IMAGE_USAGE_TRANSFER_DST        = (VkImageUsageFlags)VkImageUsageFlagBits.TRANSFER_DST_BIT;
const VkPipelineStageFlags RENDER_VK_STAGE_ALL_COMMANDS           = (VkPipelineStageFlags)VkPipelineStageFlagBits.ALL_COMMANDS_BIT;
const VkAccessFlags RENDER_VK_ACCESS_MEMORY_READ                  = (VkAccessFlags)VkAccessFlagBits.MEMORY_READ_BIT;
const VkAccessFlags RENDER_VK_ACCESS_MEMORY_WRITE                 = (VkAccessFlags)VkAccessFlagBits.MEMORY_WRITE_BIT;
const VkImageUsageFlags RENDER_VK_IMAGE_USAGE_SAMPLED             = (VkImageUsageFlags)VkImageUsageFlagBits.SAMPLED_BIT;