module yun::ai;

import std::collections::object;

fn bool AcpClient.send_initialize_request(&self)
{
	long id = -1;
	@pool()
	{
		Object* params = acp_initialize_params(tmem);
		id = self.send_request_raw("initialize", params);
	};
	if (id < 0) return false;
	self.init_request_id = id;
	return true;
}

fn void AcpClient.stop(&self)
{
	self.teardown_io(true);
	if (self.attached)
	{
		self.attached = false;
		self.transport = { };
	}
	self.clear_pending();
	self.clear_pending_permissions();
	self.clear_tool_cache();
	self.clear_caps();
	self.clear_session_id();
	self.handshake_done = false;
	self.initialized = false;
	self.init_request_id = -1;
	self.generation++;
	self.status = AcpStatus.STOPPED;
	self.restart_scheduled = false;
	self.restart_at_ms = 0;
	self.backoff_ms = 0;
	self.init_failures = 0;
	self.inbound_closed = false;
}

fn void AcpClient.shutdown(&self)
{
	self.stop();
}

fn bool AcpClient.start(&self)
{
	if (self.status != AcpStatus.STOPPED || self.incoming != null || self.process != null)
	{
		self.stop();
	}
	self.attached = false;
	self.retry_allowed = true;
	self.restart_scheduled = false;
	self.restart_at_ms = 0;
	self.backoff_ms = 0;
	self.init_failures = 0;
	self.generation++;
	self.handshake_done = false;
	self.initialized = false;
	self.clear_session_id();
	self.clear_caps();
	self.clear_tool_cache();
	if (self.argv.len() == 0)
	{
		self.status = AcpStatus.ERROR;
		self.retry_allowed = false;
		self.init_failures = 1;
		self.emit_error_event(-1, "", AiErrorKind.CONFIG, 0, false, "failed to start ACP agent: empty command");
		return false;
	}
	if (!self.spawn_process())
	{
		self.status = AcpStatus.ERROR;
		self.init_failures = 1;
		String message = self.last_error.len > 0 ? self.last_error : "failed to start ACP agent process";
		self.emit_error_event(-1, "", AiErrorKind.TRANSPORT, 0, true, message);
		return false;
	}
	if (!self.start_threads())
	{
		self.teardown_io(true);
		self.status = AcpStatus.ERROR;
		self.init_failures = 1;
		String message = self.last_error.len > 0 ? self.last_error : "failed to start ACP agent threads";
		self.emit_error_event(-1, "", AiErrorKind.INTERNAL, 0, true, message);
		return false;
	}
	self.status = AcpStatus.STARTING;
	if (!self.send_initialize_request())
	{
		if (self.status == AcpStatus.STARTING) self.status = AcpStatus.ERROR;
		if (self.init_failures == 0) self.init_failures = 1;
		return false;
	}
	return true;
}

fn bool AcpClient.attach(&self, AiTransport transport)
{
	if (self.status != AcpStatus.STOPPED || self.incoming != null || self.process != null)
	{
		self.stop();
	}
	self.attached = true;
	self.transport = transport;
	self.retry_allowed = true;
	self.restart_scheduled = false;
	self.restart_at_ms = 0;
	self.backoff_ms = 0;
	self.init_failures = 0;
	self.generation++;
	self.handshake_done = false;
	self.initialized = false;
	self.clear_session_id();
	self.clear_caps();
	self.clear_tool_cache();
	self.status = AcpStatus.STARTING;
	if (!self.send_initialize_request())
	{
		self.status = AcpStatus.ERROR;
		self.init_failures = 1;
		return false;
	}
	return true;
}

fn bool AcpClient.restart(&self)
{
	self.restart_scheduled = false;
	self.restart_at_ms = 0;
	self.teardown_io(false);
	self.clear_pending();
	self.clear_pending_permissions();
	self.clear_tool_cache();
	self.clear_caps();
	self.clear_session_id();
	self.handshake_done = false;
	self.initialized = false;
	self.init_request_id = -1;
	self.generation++;
	self.status = AcpStatus.STOPPED;
	if (self.attached)
	{
		if (self.transport.write == null)
		{
			self.status = AcpStatus.ERROR;
			self.set_last_error("ACP transport is not connected");
			return false;
		}
		self.status = AcpStatus.STARTING;
		if (!self.send_initialize_request())
		{
			self.status = AcpStatus.ERROR;
			return false;
		}
		return true;
	}
	if (self.argv.len() == 0)
	{
		self.status = AcpStatus.ERROR;
		self.set_last_error("failed to start ACP agent: empty command");
		return false;
	}
	if (!self.spawn_process())
	{
		self.status = AcpStatus.ERROR;
		return false;
	}
	if (!self.start_threads())
	{
		self.teardown_io(true);
		self.status = AcpStatus.ERROR;
		return false;
	}
	self.status = AcpStatus.STARTING;
	if (!self.send_initialize_request())
	{
		if (self.status == AcpStatus.STARTING) self.status = AcpStatus.ERROR;
		return false;
	}
	return true;
}