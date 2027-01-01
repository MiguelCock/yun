module yun::accessibility;

import std::io::path;
import std::os::env;
import yun::ui;

enum AccessibilityPlatform : int
{
	OTHER,
	LINUX,
	MACOS,
	WINDOWS,
}

enum AccessibilityBridgeStatus : int
{
	DISABLED,
	UNSUPPORTED,
	UNAVAILABLE,
	ADAPTER_READY,
	CONNECTED,
}

const int ACCESSIBILITY_DETAIL_MAX   = 160;
const int ACCESSIBILITY_ADAPTER_NAME = 48;

struct AccessibilityCapabilities
{
	bool semantic_tree;
	bool actions;
	bool announcements;
	bool focus_tracking;
	bool native_transport;
	bool session_bus;
	bool atspi;
}

struct AccessibilityEnvironment
{
	bool no_at_bridge;
	bool session_bus;
}

alias AccessibilityConnectFn = fn bool(void* ctx, AccessibilityCapabilities capabilities);
alias AccessibilityDisconnectFn = fn void(void* ctx);
alias AccessibilityUpdateFn = fn bool(
	void* ctx,
	ulong revision,
	ulong signature,
	String tree_json,
	int node_count,
	int actionable_count
);
alias AccessibilityAnnounceFn = fn bool(void* ctx, String message);
alias AccessibilityFocusFn = fn bool(void* ctx, ui::WidgetId id);

struct AccessibilityAdapter
{
	void* ctx;
	String name;
	AccessibilityPlatform platform;
	AccessibilityConnectFn connect;
	AccessibilityDisconnectFn disconnect;
	AccessibilityUpdateFn update;
	AccessibilityAnnounceFn announce;
	AccessibilityFocusFn focus;
}

fn AccessibilityPlatform accessibility_platform_current()
{
	$if env::LINUX:
		return AccessibilityPlatform.LINUX;
	$else
		$if env::DARWIN:
			return AccessibilityPlatform.MACOS;
		$else
			$if env::WIN32:
				return AccessibilityPlatform.WINDOWS;
			$else
				return AccessibilityPlatform.OTHER;
			$endif
		$endif
	$endif
}

fn String accessibility_platform_name(AccessibilityPlatform platform)
{
	switch (platform)
	{
		case AccessibilityPlatform.LINUX:
			return "linux";
		case AccessibilityPlatform.MACOS:
			return "macos";
		case AccessibilityPlatform.WINDOWS:
			return "windows";
		case AccessibilityPlatform.OTHER:
			return "other";
	}
}

fn String accessibility_bridge_status_name(AccessibilityBridgeStatus status)
{
	switch (status)
	{
		case AccessibilityBridgeStatus.DISABLED:
			return "disabled";
		case AccessibilityBridgeStatus.UNSUPPORTED:
			return "unsupported";
		case AccessibilityBridgeStatus.UNAVAILABLE:
			return "unavailable";
		case AccessibilityBridgeStatus.ADAPTER_READY:
			return "adapter-ready";
		case AccessibilityBridgeStatus.CONNECTED:
			return "connected";
	}
}

fn bool accessibility_env_enabled(String name)
{
	@pool()
	{
		String? value = env::get_var(tmem, name);
		if (catch err = value) return false;
		if (value.len == 0) return false;
		if (value.len == 1 && value[0] == '0') return false;
		if (value.compare_to_ignore_case("false") == 0) return false;
		if (value.compare_to_ignore_case("no") == 0) return false;
		return true;
	};
}

fn bool accessibility_atspi_disabled_by_env()
{
	return accessibility_env_enabled("NO_AT_BRIDGE");
}

fn bool accessibility_linux_session_bus_present()
{
	@pool()
	{
		String? address = env::get_var(tmem, "DBUS_SESSION_BUS_ADDRESS");
		if (try value = address)
		{
			if (value.len > 0) return true;
		}
		String? runtime = env::get_var(tmem, "XDG_RUNTIME_DIR");
		if (try dir = runtime)
		{
			if (dir.len > 0)
			{
				String bus = string::format(tmem, "%s/bus", dir);
				return path::exists((Path)bus);
			}
		}
		return false;
	};
}

fn AccessibilityEnvironment accessibility_environment_current()
{
	return {
		.no_at_bridge = accessibility_atspi_disabled_by_env(),
		.session_bus = accessibility_linux_session_bus_present(),
	};
}

fn AccessibilityCapabilities accessibility_detect_capabilities_for(
	AccessibilityPlatform platform,
	AccessibilityEnvironment environment
)
{
	return {
		.semantic_tree = true,
		.actions = true,
		.announcements = true,
		.focus_tracking = true,
		.native_transport = false,
		.session_bus = platform == AccessibilityPlatform.LINUX && !environment.no_at_bridge && environment.session_bus,
		.atspi = false,
	};
}

fn AccessibilityCapabilities accessibility_detect_capabilities()
{
	return accessibility_detect_capabilities_for(accessibility_platform_current(), accessibility_environment_current());
}