module yun::render;

import vulkan;

const vk::VkImageUsageFlags RENDER_VK_IMAGE_USAGE_TARGET              = (vk::VkImageUsageFlags)(vk::VkImageUsageFlagBits.COLOR_ATTACHMENT_BIT
	| vk::VkImageUsageFlagBits.TRANSFER_SRC_BIT);
const vk::VkBufferUsageFlags RENDER_VK_BUFFER_USAGE_TRANSFER_DST      = (vk::VkBufferUsageFlags)vk::VkBufferUsageFlagBits.TRANSFER_DST_BIT;
const vk::VkBufferUsageFlags RENDER_VK_BUFFER_USAGE_VERTEX            = (vk::VkBufferUsageFlags)vk::VkBufferUsageFlagBits.VERTEX_BUFFER_BIT;
const vk::VkMemoryPropertyFlags RENDER_VK_MEMORY_DEVICE_LOCAL         = (vk::VkMemoryPropertyFlags)vk::VkMemoryPropertyFlagBits.DEVICE_LOCAL_BIT;
const vk::VkMemoryPropertyFlags RENDER_VK_MEMORY_HOST_VISIBLE         = (vk::VkMemoryPropertyFlags)(vk::VkMemoryPropertyFlagBits.HOST_VISIBLE_BIT
	| vk::VkMemoryPropertyFlagBits.HOST_COHERENT_BIT);
const vk::VkImageAspectFlags RENDER_VK_ASPECT_COLOR                   = (vk::VkImageAspectFlags)vk::VkImageAspectFlagBits.COLOR_BIT;
const vk::VkColorComponentFlags RENDER_VK_COLOR_WRITE_ALL             = (vk::VkColorComponentFlags)(vk::VkColorComponentFlagBits.R_BIT
	| vk::VkColorComponentFlagBits.G_BIT
	| vk::VkColorComponentFlagBits.B_BIT
	| vk::VkColorComponentFlagBits.A_BIT);
const vk::VkCullModeFlags RENDER_VK_CULL_NONE                         = (vk::VkCullModeFlags)vk::VkCullModeFlagBits.NONE;
const vk::VkQueueFlags RENDER_VK_QUEUE_GRAPHICS                       = (vk::VkQueueFlags)vk::VkQueueFlagBits.GRAPHICS_BIT;
const vk::VkCommandPoolCreateFlags RENDER_VK_COMMAND_POOL_RESET       = (vk::VkCommandPoolCreateFlags)vk::VkCommandPoolCreateFlagBits.RESET_COMMAND_BUFFER_BIT;
const vk::VkCommandBufferUsageFlags RENDER_VK_COMMAND_BUFFER_ONE_TIME = (vk::VkCommandBufferUsageFlags)vk::VkCommandBufferUsageFlagBits.ONE_TIME_SUBMIT_BIT;
const vk::VkPipelineStageFlags RENDER_VK_STAGE_TOP                    = (vk::VkPipelineStageFlags)vk::VkPipelineStageFlagBits.TOP_OF_PIPE_BIT;
const vk::VkPipelineStageFlags RENDER_VK_STAGE_COLOR_OUTPUT           = (vk::VkPipelineStageFlags)vk::VkPipelineStageFlagBits.COLOR_ATTACHMENT_OUTPUT_BIT;
const vk::VkPipelineStageFlags RENDER_VK_STAGE_TRANSFER               = (vk::VkPipelineStageFlags)vk::VkPipelineStageFlagBits.TRANSFER_BIT;
const vk::VkAccessFlags RENDER_VK_ACCESS_COLOR_WRITE                  = (vk::VkAccessFlags)vk::VkAccessFlagBits.COLOR_ATTACHMENT_WRITE_BIT;
const vk::VkAccessFlags RENDER_VK_ACCESS_TRANSFER_READ                = (vk::VkAccessFlags)vk::VkAccessFlagBits.TRANSFER_READ_BIT;