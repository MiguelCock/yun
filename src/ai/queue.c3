module yun::ai;

import std::collections::list;
import std::math;

struct AiEventQueue
{
	Allocator allocator;
	List{AiEvent} items;
	usz capacity;
	ulong dropped;
}

fn void AiEventQueue.init(&self, Allocator allocator, usz capacity)
{
	self.allocator = allocator;
	self.items.init(allocator);
	self.capacity = math::max(capacity, (usz)1);
	self.dropped = 0;
}

fn void AiEventQueue.clear(&self)
{
	for (sz i = 0; i < self.items.len(); i++)
	{
		self.items[i].destroy(self.allocator);
	}
	self.items.clear();
}

fn void AiEventQueue.destroy(&self)
{
	self.clear();
	self.items.free();
}

fn bool ai_event_queue_is_terminal(AiEventKind kind)
{
	return kind == AiEventKind.ERROR || kind == AiEventKind.PROMPT_DONE;
}

fn bool AiEventQueue.push(&self, AiEvent event)
{
	if (self.items.len() < (sz)self.capacity)
	{
		self.items.push(event);
		return true;
	}
	if (ai_event_queue_is_terminal(event.kind))
	{
		sz victim = -1;
		for (sz i = 0; i < self.items.len(); i++)
		{
			if (!ai_event_queue_is_terminal(self.items[i].kind))
			{
				victim = i;
				break;
			}
		}
		if (victim < 0 && self.items.len() > 0) victim = 0;
		if (victim >= 0)
		{
			self.items[victim].destroy(self.allocator);
			self.items.remove_at(victim);
			self.dropped++;
		}
		self.items.push(event);
		return true;
	}
	event.destroy(self.allocator);
	self.dropped++;
	return false;
}

fn bool AiEventQueue.take_last_error(&self, long request_id, long generation, AiEvent* out)
{
	for (sz i = self.items.len() - 1; i >= 0; i--)
	{
		AiEvent item = self.items[i];
		if (item.kind != AiEventKind.ERROR || item.request_id != request_id || item.generation != generation) continue;
		*out = item;
		self.items.remove_at(i);
		return true;
	}
	return false;
}

fn bool AiEventQueue.pop(&self, AiEvent* out)
{
	if (self.items.len() == 0) return false;
	*out = self.items[0];
	self.items.remove_at(0);
	return true;
}

fn sz AiEventQueue.len(&self)
{
	return self.items.len();
}