module yun::accessibility;

import yun::ui;

struct AccessibilityBridge
{
	bool initialized;
	bool enabled;
	AccessibilityPlatform platform;
	AccessibilityBridgeStatus status;
	AccessibilityCapabilities capabilities;
	AccessibilityAdapter adapter;
	bool adapter_connected;
	bool custom_adapter;
	ulong revision;
	ulong published_signature;
	bool has_published;
	int update_count;
	int announce_count;
	int focus_count;
	ulong last_focused;
	int rejected_updates;
	char[ACCESSIBILITY_DETAIL_MAX] detail;
	int detail_len;
	char[ACCESSIBILITY_ADAPTER_NAME] adapter_name;
	int adapter_name_len;
	char[128] last_announcement;
	int last_announcement_len;
}

AccessibilityBridge g_accessibility;

fn void accessibility_bridge_reset()
{
	g_accessibility = { };
	g_accessibility.enabled = true;
	g_accessibility.initialized = true;
	g_accessibility.platform = accessibility_platform_current();
	g_accessibility.status = AccessibilityBridgeStatus.UNAVAILABLE;
	g_accessibility.capabilities = accessibility_detect_capabilities();
	g_accessibility.custom_adapter = false;
	accessibility_bridge_refresh_state();
}

fn void accessibility_bridge_detail_set(String text)
{
	g_accessibility.detail_len = 0;
	int limit = (int)text.len;
	if (limit > ACCESSIBILITY_DETAIL_MAX - 1) limit = ACCESSIBILITY_DETAIL_MAX - 1;
	for (int i = 0; i < limit; i++) g_accessibility.detail[i] = text[(usz)i];
	g_accessibility.detail_len = limit;
}

fn String accessibility_bridge_detail()
{
	return (String)g_accessibility.detail[0:(usz)g_accessibility.detail_len];
}

fn String accessibility_bridge_adapter_name()
{
	if (g_accessibility.adapter_name_len <= 0)
	{
		if (g_accessibility.adapter.name.len > 0) return g_accessibility.adapter.name;
		return "none";
	}
	return (String)g_accessibility.adapter_name[0:(usz)g_accessibility.adapter_name_len];
}

fn void accessibility_bridge_adapter_name_set(String name)
{
	g_accessibility.adapter_name_len = 0;
	int limit = (int)name.len;
	if (limit > ACCESSIBILITY_ADAPTER_NAME - 1) limit = ACCESSIBILITY_ADAPTER_NAME - 1;
	for (int i = 0; i < limit; i++) g_accessibility.adapter_name[i] = name[(usz)i];
	g_accessibility.adapter_name_len = limit;
}

fn void accessibility_bridge_refresh_state()
{
	if (!g_accessibility.initialized) accessibility_bridge_reset();
	if (!g_accessibility.enabled)
	{
		g_accessibility.status = AccessibilityBridgeStatus.DISABLED;
		accessibility_bridge_detail_set("accessibility bridge disabled");
		return;
	}
	if (g_accessibility.platform != AccessibilityPlatform.LINUX)
	{
		g_accessibility.status = AccessibilityBridgeStatus.UNSUPPORTED;
		accessibility_bridge_detail_set("platform bridge not implemented; semantic inspector available");
		return;
	}
	if (accessibility_atspi_disabled_by_env())
	{
		g_accessibility.status = AccessibilityBridgeStatus.UNAVAILABLE;
		accessibility_bridge_detail_set("NO_AT_BRIDGE disables AT-SPI; semantic inspector available");
		return;
	}
	if (!accessibility_linux_session_bus_present())
	{
		g_accessibility.status = AccessibilityBridgeStatus.UNAVAILABLE;
		accessibility_bridge_detail_set("no AT-SPI session bus; semantic inspector available");
		return;
	}
	g_accessibility.status = AccessibilityBridgeStatus.ADAPTER_READY;
	accessibility_bridge_detail_set("AT-SPI session bus detected; D-Bus transport adapter pending");
}

fn void accessibility_bridge_init()
{
	accessibility_bridge_reset();
}

fn void accessibility_bridge_shutdown()
{
	if (g_accessibility.adapter_connected && g_accessibility.adapter.disconnect != null)
	{
		g_accessibility.adapter.disconnect(g_accessibility.adapter.ctx);
	}
	g_accessibility = { };
}

fn void accessibility_bridge_set_enabled(bool enabled)
{
	if (!g_accessibility.initialized) accessibility_bridge_reset();
	g_accessibility.enabled = enabled;
	if (!enabled && g_accessibility.adapter_connected && g_accessibility.adapter.disconnect != null)
	{
		g_accessibility.adapter.disconnect(g_accessibility.adapter.ctx);
		g_accessibility.adapter_connected = false;
	}
	accessibility_bridge_refresh_state();
}

fn bool accessibility_bridge_enabled()
{
	return g_accessibility.enabled;
}

fn AccessibilityBridgeStatus accessibility_bridge_status()
{
	if (!g_accessibility.initialized) accessibility_bridge_reset();
	return g_accessibility.status;
}

fn AccessibilityPlatform accessibility_bridge_platform()
{
	if (!g_accessibility.initialized) accessibility_bridge_reset();
	return g_accessibility.platform;
}

fn AccessibilityCapabilities accessibility_bridge_capabilities()
{
	if (!g_accessibility.initialized) accessibility_bridge_reset();
	AccessibilityCapabilities caps = g_accessibility.capabilities;
	if (g_accessibility.adapter_connected) caps.native_transport = true;
	return caps;
}

fn bool accessibility_bridge_has_consumer()
{
	return g_accessibility.initialized && g_accessibility.enabled && g_accessibility.adapter_connected;
}

fn AccessibilityAdapter accessibility_null_adapter()
{
	return { };
}

fn bool accessibility_bridge_set_adapter(AccessibilityAdapter adapter)
{
	if (!g_accessibility.initialized) accessibility_bridge_reset();
	if (g_accessibility.adapter_connected && g_accessibility.adapter.disconnect != null)
	{
		g_accessibility.adapter.disconnect(g_accessibility.adapter.ctx);
	}
	g_accessibility.adapter = adapter;
	g_accessibility.adapter_connected = false;
	g_accessibility.custom_adapter = true;
	accessibility_bridge_adapter_name_set(adapter.name);
	if (!g_accessibility.enabled || adapter.connect == null)
	{
		g_accessibility.status = AccessibilityBridgeStatus.DISABLED;
		accessibility_bridge_detail_set("adapter unavailable");
		return false;
	}
	AccessibilityCapabilities caps = accessibility_bridge_capabilities();
	bool connected                 = adapter.connect(adapter.ctx, caps);
	if (connected)
	{
		g_accessibility.adapter_connected = true;
		g_accessibility.status = AccessibilityBridgeStatus.CONNECTED;
		accessibility_bridge_detail_set("adapter connected");
		return true;
	}
	g_accessibility.status = AccessibilityBridgeStatus.UNAVAILABLE;
	accessibility_bridge_detail_set("adapter connect failed; fallback to inspector");
	return false;
}

fn void accessibility_bridge_clear_adapter()
{
	if (g_accessibility.adapter_connected && g_accessibility.adapter.disconnect != null)
	{
		g_accessibility.adapter.disconnect(g_accessibility.adapter.ctx);
	}
	g_accessibility.adapter = { };
	g_accessibility.adapter_connected = false;
	g_accessibility.custom_adapter = false;
	g_accessibility.adapter_name_len = 0;
	accessibility_bridge_refresh_state();
}

fn void accessibility_bridge_sync()
{
	if (!g_accessibility.initialized) accessibility_bridge_reset();
	if (!g_accessibility.enabled) return;
	ui::semantic_finalize();
	ulong signature = ui::semantic_tree_signature();
	bool changed    = !g_accessibility.has_published || signature != g_accessibility.published_signature;
	if (changed)
	{
		g_accessibility.published_signature = signature;
		g_accessibility.has_published = true;
		g_accessibility.revision++;
	}
	if (!changed) return;
	if (!g_accessibility.adapter_connected || g_accessibility.adapter.update == null) return;
	int node_count = ui::semantic_count();
	int actionable = ui::semantic_actionable_count();
	@pool()
	{
		String json = ui::semantic_dump_json(tmem);
		bool ok = g_accessibility.adapter.update(
			g_accessibility.adapter.ctx,
			g_accessibility.revision,
			signature,
			json,
			node_count,
			actionable
		);
		if (ok)
		{
			g_accessibility.update_count++;
		}
		else
		{
			g_accessibility.rejected_updates++;
		}
	};
}

fn void accessibility_bridge_publish_if_needed()
{
	if (!g_accessibility.initialized) accessibility_bridge_reset();
	if (!g_accessibility.enabled) return;
	ulong signature = ui::semantic_tree_signature();
	if (!g_accessibility.has_published || signature != g_accessibility.published_signature)
	{
		accessibility_bridge_sync();
	}
}

fn void accessibility_bridge_note_focus(ui::WidgetId id)
{
	if (!g_accessibility.initialized) accessibility_bridge_reset();
	if (!g_accessibility.enabled || id == g_accessibility.last_focused) return;
	g_accessibility.last_focused = id;
	g_accessibility.focus_count++;
	if (g_accessibility.adapter_connected && g_accessibility.adapter.focus != null)
	{
		(void)g_accessibility.adapter.focus(g_accessibility.adapter.ctx, id);
	}
}

fn bool accessibility_bridge_announce(String message)
{
	if (!g_accessibility.initialized) accessibility_bridge_reset();
	if (!g_accessibility.enabled || message.len == 0) return false;
	g_accessibility.announce_count++;
	if (g_accessibility.adapter_connected && g_accessibility.adapter.announce != null)
	{
		(void)g_accessibility.adapter.announce(g_accessibility.adapter.ctx, message);
	}
	int limit = (int)message.len;
	if (limit > 127) limit = 127;
	for (int i = 0; i < limit; i++) g_accessibility.last_announcement[i] = message[(usz)i];
	g_accessibility.last_announcement_len = limit;
	return true;
}

fn int accessibility_bridge_revision()
{
	if (!g_accessibility.initialized) return 0;
	return (int)(g_accessibility.revision % 1000000);
}

fn ulong accessibility_bridge_revision_raw()
{
	if (!g_accessibility.initialized) return 0;
	return g_accessibility.revision;
}

fn int accessibility_bridge_update_count()
{
	if (!g_accessibility.initialized) return 0;
	return g_accessibility.update_count;
}

fn int accessibility_bridge_rejected_update_count()
{
	if (!g_accessibility.initialized) return 0;
	return g_accessibility.rejected_updates;
}

fn int accessibility_bridge_focus_count()
{
	if (!g_accessibility.initialized) return 0;
	return g_accessibility.focus_count;
}

fn int accessibility_bridge_announce_count()
{
	if (!g_accessibility.initialized) return 0;
	return g_accessibility.announce_count;
}

fn String accessibility_bridge_last_announcement()
{
	if (!g_accessibility.initialized) return "";
	return (String)g_accessibility.last_announcement[0:(usz)g_accessibility.last_announcement_len];
}

fn String accessibility_bridge_dump_json(Allocator allocator)
{
	if (!g_accessibility.initialized) accessibility_bridge_reset();
	ui::semantic_finalize();
	AccessibilityCapabilities caps = accessibility_bridge_capabilities();
	@pool()
	{
		String tree = ui::semantic_dump_json(tmem);
		return string::format(
			allocator,
			"{\n  \"platform\": \"%s\",\n  \"status\": \"%s\",\n  \"enabled\": %s,\n  \"adapter\": \"%s\",\n  \"detail\": \"%s\",\n  \"capabilities\": {\"semantic_tree\": true, \"actions\": %s, \"announcements\": %s, \"focus_tracking\": %s, \"native_transport\": %s, \"atspi\": %s},\n  \"revision\": %d,\n  \"updates\": %d,\n  \"rejected_updates\": %d,\n  \"focus_events\": %d,\n  \"announcements\": %d,\n  \"tree_signature\": %d,\n  \"tree\": %s}\n",
			accessibility_platform_name(g_accessibility.platform),
			accessibility_bridge_status_name(g_accessibility.status),
			g_accessibility.enabled ? "true" : "false",
			accessibility_bridge_adapter_name(),
			accessibility_bridge_detail(),
			caps.actions ? "true" : "false",
			caps.announcements ? "true" : "false",
			caps.focus_tracking ? "true" : "false",
			caps.native_transport ? "true" : "false",
			caps.atspi ? "true" : "false",
			(long)accessibility_bridge_revision(),
			(long)g_accessibility.update_count,
			(long)g_accessibility.rejected_updates,
			(long)g_accessibility.focus_count,
			(long)g_accessibility.announce_count,
			(long)(g_accessibility.published_signature % 1000000000),
			tree
		);
	};
}