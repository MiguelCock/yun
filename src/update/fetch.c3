module yun::update;

import std::atomic::types;
import std::core::dstring;
import std::os::env;
import std::os::posix;
import std::os::process;
import std::thread;
import std::thread::channel;
import std::time::clock;
import yun::config;
import yun::settings;
import yun::version;

const int POLL_MS            = 2;
const int FETCH_TIMEOUT_MS   = 15000;
const int READ_CHUNK         = 4096;
const int MAX_RESPONSE_BYTES = 1048576;
const int MAX_STDERR_BYTES   = 4096;

enum UpdateEvent : int
{
	NONE,
	MANUAL_AVAILABLE,
	MANUAL_UP_TO_DATE,
	MANUAL_FAILED,
}

enum UpdateManualResult : int
{
	STARTED,
	DISABLED,
	BUSY,
	FAILED,
}

struct UpdateFetchResult
{
	bool ok;
	String tag;
	String url;
	String error;
}

struct UpdateCheck
{
	Allocator allocator;
	Thread worker;
	bool worker_running;
	bool active_manual;
	Atomic{bool} cancel;
	UnboundedChannel{UpdateFetchResult}* results;
	String last_error;
	String curl_path;
	Process opener;
	bool opener_active;
}

fn void update_result_free(UpdateFetchResult* result)
{
	if (result.tag.len > 0) result.tag.free(mem);
	if (result.url.len > 0) result.url.free(mem);
	if (result.error.len > 0) result.error.free(mem);
	result.tag = "";
	result.url = "";
	result.error = "";
}

fn void update_set_error(UpdateCheck* self, String message)
{
	if (self.last_error.len > 0) self.last_error.free(self.allocator);
	self.last_error = message.len > 0 ? message.copy(self.allocator) : "";
}

fn void update_set_result_error(UpdateFetchResult* result, String message)
{
	if (result.error.len > 0) result.error.free(mem);
	result.error = message.copy(mem);
}

fn int update_drain_process(Process* process, DString* out, DString* err, bool* oversized)
{
	char[READ_CHUNK] chunk;
	while (true)
	{
		sz? read = process.read_stdout(&chunk[0], (sz)chunk.len);
		sz got   = 0;
		if (try value = read) got = value;
		if (got <= 0) break;
		if ((sz)out.len() + got > MAX_RESPONSE_BYTES)
		{
			*oversized = true;
			break;
		}
		out.append_string((String)chunk[0:got]);
	}
	while (true)
	{
		sz? read = process.read_stderr(&chunk[0], (sz)chunk.len);
		sz got   = 0;
		if (try value = read) got = value;
		if (got <= 0) break;
		if ((sz)err.len() + got > MAX_STDERR_BYTES)
		{
			sz room = MAX_STDERR_BYTES - (sz)err.len();
			if (room > 0) err.append_string((String)chunk[0:room]);
		}
		else
		{
			err.append_string((String)chunk[0:got]);
		}
	}
	return 0;
}

fn bool update_fetch_release(UpdateCheck* self, UpdateFetchResult* result)
{
	result.ok = false;
	result.tag = "";
	result.url = "";
	result.error = "";
	DString user_agent_text;
	user_agent_text.init(self.allocator);
	user_agent_text.append_string("User-Agent: Yun/");
	user_agent_text.append_string(version::APP_VERSION);
	String user_agent = user_agent_text.str_view();
	String curl_exe   = self.curl_path.len > 0 ? self.curl_path : "curl";
	String[] argv = {
		curl_exe,
		"--fail",
		"--silent",
		"--show-error",
		"--location",
		"--max-redirs",
		"3",
		"--connect-timeout",
		"5",
		"--max-time",
		"10",
		"--max-filesize",
		"1048576",
		"--proto",
		"=https",
		"--header",
		"Accept: application/vnd.github+json",
		"--header",
		"X-GitHub-Api-Version: 2022-11-28",
		"--header",
		user_agent,
		"--url",
		RELEASE_API_URL,
	};
	process::SpawnOptions options = process::SpawnOptions.INHERIT_ENV | process::SpawnOptions.ASYNC_OUTPUT;
	$if env::WIN32:
		options = options | process::SpawnOptions.NO_WINDOW;
	$endif
	Process? spawned = process::spawn(argv, options, { }, process::CAPTURE, process::CAPTURE, process::CAPTURE);
	user_agent_text.free();
	if (catch err = spawned)
	{
		update_set_result_error(result, "Could not start curl; install curl to check for updates");
		return false;
	}
	Process process = spawned;
	defer (void)process.destroy();
	DString out;
	out.init(self.allocator);
	defer out.free();
	DString err;
	err.init(self.allocator);
	defer err.free();
	Clock start    =  clock::now();
	bool alive     =  true;
	bool timed_out =  false;
	bool cancelled =  false;
	bool oversized =  false;
	int exit_code  = -1;
	while (true)
	{
		(void)update_drain_process(&process, &out, &err, &oversized);
		if (oversized)
		{
			(void)process.terminate();
			break;
		}
		$if env::WIN32:
			bool? running = process.is_running();
			if (try value = running)
			{
				alive = value;
			}
			else
			{
				alive = false;
			}
			if (!alive) break;
		$else
			int status = 0;
			int child  = (int)process.child;
			int waited = child > 0 ? (int)posix::waitpid(child, &status, posix::WNOHANG) : -1;
			if (waited == 0)
			{
				alive = true;
			}
			else
			{
				if (waited == child)
				{
					exit_code = posix::wIFEXITED(status) ? (int)posix::wEXITSTATUS(status) : 1;
				}
				else
				{
					exit_code = -1;
				}
				process.return_status = exit_code;
				process.child = 0;
				process.is_alive = false;
				alive = false;
			}
			if (!alive) break;
		$endif
		if (self.cancel.load())
		{
			cancelled = true;
			(void)process.terminate();
			break;
		}
		if (start.to_now().to_ms() > FETCH_TIMEOUT_MS)
		{
			timed_out = true;
			(void)process.terminate();
			break;
		}
		thread::sleep_ms(POLL_MS);
	}
	if (cancelled)
	{
		$if env::WIN32:
			(void)process.terminate();
			(void)process.join();
		$else
			int child = (int)process.child;
			if (child > 0)
			{
				int status = 0;
				(void)posix::waitpid(child, &status, 0);
				process.child = 0;
				process.is_alive = false;
			}
		$endif
		return false;
	}
	if (oversized || timed_out)
	{
		$if env::WIN32:
			(void)process.join();
		$else
			int child = (int)process.child;
			if (child > 0)
			{
				int status = 0;
				(void)posix::waitpid(child, &status, 0);
				process.child = 0;
				process.is_alive = false;
			}
		$endif
		if (oversized)
		{
			update_set_result_error(result, "Release response too large");
		}
		else
		{
			update_set_result_error(result, "Update check timed out");
		}
		return false;
	}
	(void)update_drain_process(&process, &out, &err, &oversized);
	if (oversized)
	{
		update_set_result_error(result, "Release response too large");
		return false;
	}
	$if env::WIN32:
		int? joined = process.join();
		if (try value = joined) exit_code = (int)value;
	$else
		if (process.child != 0)
		{
			int status = 0;
			(void)posix::waitpid(process.child, &status, 0);
			exit_code = posix::wIFEXITED(status) ? (int)posix::wEXITSTATUS(status) : 1;
			process.child = 0;
			process.is_alive = false;
		}
	$endif
	if (exit_code != 0)
	{
		update_set_result_error(result, "Update check failed");
		return false;
	}
	String tag = "";
	String url = "";
	if (!release_json_parse(self.allocator, out.str_view(), &tag, &url))
	{
		update_set_result_error(result, "Invalid release response");
		return false;
	}
	result.ok = true;
	result.tag = tag;
	result.url = url;
	return true;
}

fn int update_worker_main(void* arg)
{
	UpdateCheck* self        = (UpdateCheck*)arg;
	UpdateFetchResult result = { };
	(void)update_fetch_release(self, &result);
	if (self.cancel.load())
	{
		update_result_free(&result);
		return 0;
	}
	if (self.results != null)
	{
		if (catch err = self.results.push(result))
		{
			update_result_free(&result);
		}
	}
	return 0;
}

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