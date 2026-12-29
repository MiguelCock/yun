module yun::update;

import std::os::env;
import std::os::process;
import std::thread::channel;
import yun::config;
import yun::settings;

fn void UpdateCheck.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.worker_running = false;
	self.active_manual = false;
	self.cancel.store(false);
	self.results = null;
	self.last_error = "";
	self.curl_path = "";
	self.opener_active = false;
	UnboundedChannel{UpdateFetchResult}*? created = channel::create_unbounded{UpdateFetchResult}(self.allocator);
	if (try value = created) self.results = value;
}

fn void update_drain_results(UpdateCheck* self)
{
	if (self.results == null) return;
	while (true)
	{
		UpdateFetchResult? maybe = self.results.try_pop();
		if (catch err = maybe) break;
		UpdateFetchResult result = maybe;
		update_result_free(&result);
	}
}

fn void UpdateCheck.stop_worker(&self)
{
	if (!self.worker_running) return;
	self.cancel.store(true);
	(void)self.worker.join();
	self.worker_running = false;
	self.active_manual = false;
	update_drain_results(self);
}

fn bool update_reap_opener(UpdateCheck* self)
{
	if (!self.opener_active) return false;
	bool? running = self.opener.is_running();
	bool alive    = true;
	if (try value = running)
	{
		alive = value;
	}
	else
	{
		alive = false;
	}
	if (alive) return true;
	(void)self.opener.join();
	(void)self.opener.destroy();
	self.opener_active = false;
	return false;
}

fn void UpdateCheck.destroy(&self)
{
	self.stop_worker();
	update_drain_results(self);
	if (self.results != null)
	{
		self.results.destroy();
		self.results = null;
	}
	if (self.opener_active)
	{
		(void)self.opener.terminate();
		(void)self.opener.join();
		(void)self.opener.destroy();
		self.opener_active = false;
	}
	if (self.last_error.len > 0)
	{
		self.last_error.free(self.allocator);
		self.last_error = "";
	}
	if (self.curl_path.len > 0)
	{
		self.curl_path.free(self.allocator);
		self.curl_path = "";
	}
}

fn void UpdateCheck.set_curl_path(&self, String path)
{
	if (self.curl_path.len > 0) self.curl_path.free(self.allocator);
	self.curl_path = path.len > 0 ? path.copy(self.allocator) : "";
}

fn bool update_start_check(UpdateCheck* self, bool manual)
{
	if (self.worker_running) return false;
	if (self.results == null) return false;
	self.cancel.store(false);
	self.active_manual = manual;
	update_set_error(self, "");
	if (catch err = self.worker.create(&update_worker_main, self))
	{
		self.active_manual = false;
		update_set_error(self, "Could not start update check");
		return false;
	}
	self.worker_running = true;
	return true;
}

fn void update_save_state(config::Config* config)
{
	if (config.global_config_loaded) (void)config.save_global();
}

fn void update_record_success(UpdateCheck* self, config::Config* config, long now_sec, String tag, String url)
{
	config.update_last_check = now_sec;
	config.update_failures = 0;
	if (update_newer_than_current(tag))
	{
		config.set_update_available(tag, url);
	}
	else
	{
		config.set_update_available("", "");
	}
	update_set_error(self, "");
	update_save_state(config);
}

fn void update_record_failure(UpdateCheck* self, config::Config* config, long now_sec, String message)
{
	config.update_last_check = now_sec;
	config.update_failures = update_next_failures(config.update_failures);
	update_set_error(self, message);
	update_save_state(config);
}

fn UpdateEvent update_handle_result(UpdateCheck* self, config::Config* config, long now_sec)
{
	if (!self.worker_running || self.results == null) return UpdateEvent.NONE;
	UpdateFetchResult? maybe = self.results.try_pop();
	if (catch err = maybe) return UpdateEvent.NONE;
	UpdateFetchResult result = maybe;
	(void)self.worker.join();
	self.worker_running = false;
	bool manual = self.active_manual;
	self.active_manual = false;
	UpdateEvent event = UpdateEvent.NONE;
	if (result.ok)
	{
		update_record_success(self, config, now_sec, result.tag, result.url);
		if (manual)
		{
			event = update_newer_than_current(result.tag)
				? UpdateEvent.MANUAL_AVAILABLE
				: UpdateEvent.MANUAL_UP_TO_DATE;
		}
	}
	else
	{
		update_record_failure(self, config, now_sec, result.error);
		if (manual) event = UpdateEvent.MANUAL_FAILED;
	}
	update_result_free(&result);
	return event;
}

fn UpdateEvent UpdateCheck.tick(&self, config::Config* config, long now_sec, bool allow_network)
{
	(void)update_reap_opener(self);
	bool enabled = config.settings.get_bool(settings::SettingId.APP_UPDATES_ENABLED);
	if (!enabled)
	{
		if (self.worker_running) self.stop_worker();
		return UpdateEvent.NONE;
	}
	if (!allow_network)
	{
		if (self.worker_running) self.stop_worker();
		return UpdateEvent.NONE;
	}
	UpdateEvent event = update_handle_result(self, config, now_sec);
	if (event != UpdateEvent.NONE) return event;
	if (!self.worker_running && update_due(now_sec, config.update_last_check, config.update_failures))
	{
		if (!update_start_check(self, false))
		{
			update_record_failure(self, config, now_sec, self.last_error);
		}
	}
	return UpdateEvent.NONE;
}

fn UpdateManualResult UpdateCheck.request_manual(&self, config::Config* config, long now_sec)
{
	if (!config.settings.get_bool(settings::SettingId.APP_UPDATES_ENABLED)) return UpdateManualResult.DISABLED;
	if (self.worker_running) return UpdateManualResult.BUSY;
	if (!update_start_check(self, true))
	{
		update_record_failure(self, config, now_sec, self.last_error);
		return UpdateManualResult.FAILED;
	}
	return UpdateManualResult.STARTED;
}

fn String UpdateCheck.error(&self)
{
	return self.last_error;
}

fn Process? update_spawn_opener(String url)
{
	process::SpawnOptions options = process::SpawnOptions.INHERIT_ENV | process::SpawnOptions.INHERIT_STDIO;
	$if env::WIN32:
		options = options | process::SpawnOptions.NO_WINDOW;
		String[] argv = { "cmd", "/c", "start", "", url };
		return process::spawn(argv, options, { });
	$else
		$if env::DARWIN:
			String[] argv = { "open", url };
			return process::spawn(argv, options, { });
		$else
			String[] argv = { "xdg-open", url };
			return process::spawn(argv, options, { });
		$endif
	$endif
}

fn bool UpdateCheck.open_url(&self, String url)
{
	if (!release_url_valid(url)) return false;
	if (update_reap_opener(self)) return false;
	Process? spawned = update_spawn_opener(url);
	if (catch err = spawned) return false;
	self.opener = spawned;
	self.opener_active = true;
	return true;
}