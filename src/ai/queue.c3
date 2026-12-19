module yun::ai;

import std::collections::list;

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
	self.capacity = capacity > 0 ? capacity : 1;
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

fn bool AiEventQueue.push(&self, AiEvent event)
{
	if (self.items.len() >= (sz)self.capacity)
	{
		AiEvent dropped_event = event;
		dropped_event.destroy(self.allocator);
		self.dropped++;
		return false;
	}
	self.items.push(event);
	return true;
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