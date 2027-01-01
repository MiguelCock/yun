module yun::ui;

import raylib6::rl;
import std::math;
import std::math::geometry;
import std::math::vector;
import yun::input;

struct SelectableTextPointerResult
{
	bool handled;
	bool clicked;
	bool selection_changed;
	bool started_drag;
}

struct SelectableTextKeyResult
{
	bool handled;
	bool copy;
}

fn usz selectable_text_pointer_offset(SelectableTextLayout* layout, Rect bounds, float scroll, Vec2 pointer)
{
	float x = pointer[0] - bounds.x;
	float y = pointer[1] - bounds.y + scroll;
	float h = layout.height > 0.0f ? layout.height : 0.0f;
	if (y < 0.0f) y = 0.0f;
	if (y > h) y = h;
	return selectable_text_offset_at(layout, x, y);
}

fn SelectableTextPointerResult selectable_text_pointer_update(
	SelectableTextState* state,
	SelectableTextLayout* layout,
	WidgetId id,
	Rect bounds,
	float scroll,
	double now,
	bool enabled = true
)
{
	SelectableTextPointerResult result = { };
	if (layout == null || state == null || id == 0) return result;
	if (!interaction_pointer_valid()) return result;
	if (enabled && !state.dragging && interaction_hover(id, bounds))
	{
		request_cursor(RLMouseCursor.IBEAM, 4);
	}
	bool left_down = interaction_pointer_down(rl::RLMouseButton.LEFT);
	Vec2 pointer   = interaction_pointer();
	if (state.dragging)
	{
		if (!interaction_pointer_captured_by(id))
		{
			state.dragging = false;
			result.handled = true;
			return result;
		}
		usz old_focus = state.selection.focus;
		float dx      = pointer[0] - state.drag_x;
		float dy      = pointer[1] - state.drag_y;
		bool moved    = dx * dx + dy * dy > 0.25f;
		if (moved) state.drag_moved = true;
		if (left_down)
		{
			if (state.drag_moved)
			{
				usz offset = selectable_text_pointer_offset(layout, bounds, scroll, pointer);
				text_selection_set(&state.selection, layout.buffer.str_view(), state.selection.anchor, offset);
				state.has_preferred_x = false;
			}
			result.selection_changed = old_focus != state.selection.focus;
			result.handled = true;
			interaction_consume_pointer();
			return result;
		}
		if (interaction_pointer_released(rl::RLMouseButton.LEFT))
		{
			if (state.drag_moved)
			{
				usz offset = selectable_text_pointer_offset(layout, bounds, scroll, pointer);
				text_selection_set(&state.selection, layout.buffer.str_view(), state.selection.anchor, offset);
				state.has_preferred_x = false;
			}
			result.selection_changed = old_focus != state.selection.focus;
			bool had_selection = selectable_text_state_has_selection(state, layout);
			state.dragging = false;
			state.drag_moved = false;
			if (interaction_pointer_captured_by(id)) interaction_release_pointer_capture();
			interaction_consume_pointer();
			result.handled = true;
			result.clicked = !had_selection;
			return result;
		}
		if (!interaction_pointer_down(rl::RLMouseButton.LEFT))
		{
			state.dragging = false;
			if (interaction_pointer_captured_by(id)) interaction_release_pointer_capture();
			result.handled = true;
		}
		return result;
	}
	if (!enabled || !interaction_pointer_pressed(rl::RLMouseButton.LEFT)) return result;
	if (!interaction_press(id, bounds, rl::RLMouseButton.LEFT)) return result;
	int click_count = interaction_click_count(id, pointer, now);
	usz offset      = selectable_text_pointer_offset(layout, bounds, scroll, pointer);
	String text     = layout.buffer.str_view();
	usz old_anchor  = state.selection.anchor;
	usz old_focus   = state.selection.focus;
	if (click_count >= 3)
	{
		selectable_text_state_select_line(state, layout, offset);
	}
	else if (click_count == 2)
	{
		selectable_text_state_select_word(state, layout, offset);
	}
	else if (g_interaction.input.shift_down)
	{
		usz anchor = text_selection_has(state.selection) ? state.selection.anchor : state.selection.focus;
		text_selection_set(&state.selection, text, anchor, offset);
		state.has_preferred_x = false;
	}
	else
	{
		selectable_text_state_set(state, layout, offset, offset);
	}
	state.dragging = true;
	state.drag_x = pointer[0];
	state.drag_y = pointer[1];
	state.drag_moved = false;
	interaction_capture_pointer(id, rl::RLMouseButton.LEFT);
	interaction_consume_pointer();
	result.handled = true;
	result.started_drag = true;
	result.selection_changed = old_anchor != state.selection.anchor || old_focus != state.selection.focus;
	return result;
}

fn bool selectable_text_ctrl_down()
{
	return input::key_down(rl::RLKeyboardKey.LEFT_CONTROL) || input::key_down(rl::RLKeyboardKey.RIGHT_CONTROL);
}

fn bool selectable_text_shift_down()
{
	return input::key_down(rl::RLKeyboardKey.LEFT_SHIFT) || input::key_down(rl::RLKeyboardKey.RIGHT_SHIFT);
}

fn SelectableTextKeyResult selectable_text_handle_keyboard(
	SelectableTextState* state,
	SelectableTextLayout* layout,
	bool focused,
	bool enabled = true
)
{
	SelectableTextKeyResult result = { };
	if (!focused || !enabled || state == null || layout == null) return result;
	bool ctrl  = selectable_text_ctrl_down();
	bool shift = selectable_text_shift_down();
	if (ctrl && input::key_pressed(rl::RLKeyboardKey.A))
	{
		selectable_text_state_select_all(state, layout);
		result.handled = true;
		return result;
	}
	if (ctrl && input::key_pressed(rl::RLKeyboardKey.C))
	{
		if (selectable_text_state_has_selection(state, layout))
		{
			result.handled = true;
			result.copy = true;
		}
		return result;
	}
	if (input::key_pressed_repeat(rl::RLKeyboardKey.LEFT))
	{
		selectable_text_state_move(state, layout, ctrl ? TextCaretMove.WORD_LEFT : TextCaretMove.LEFT, shift);
		result.handled = true;
		return result;
	}
	if (input::key_pressed_repeat(rl::RLKeyboardKey.RIGHT))
	{
		selectable_text_state_move(state, layout, ctrl ? TextCaretMove.WORD_RIGHT : TextCaretMove.RIGHT, shift);
		result.handled = true;
		return result;
	}
	if (input::key_pressed_repeat(rl::RLKeyboardKey.UP))
	{
		selectable_text_state_move(state, layout, TextCaretMove.UP, shift);
		result.handled = true;
		return result;
	}
	if (input::key_pressed_repeat(rl::RLKeyboardKey.DOWN))
	{
		selectable_text_state_move(state, layout, TextCaretMove.DOWN, shift);
		result.handled = true;
		return result;
	}
	if (input::key_pressed(rl::RLKeyboardKey.HOME))
	{
		selectable_text_state_move(state, layout, ctrl ? TextCaretMove.DOC_START : TextCaretMove.LINE_START, shift);
		result.handled = true;
		return result;
	}
	if (input::key_pressed(rl::RLKeyboardKey.END))
	{
		selectable_text_state_move(state, layout, ctrl ? TextCaretMove.DOC_END : TextCaretMove.LINE_END, shift);
		result.handled = true;
		return result;
	}
	return result;
}

fn String selectable_text_copy_selection(SelectableTextLayout* layout, SelectableTextState* state, Allocator allocator)
{
	if (layout == null || state == null) return "";
	return selectable_text_selected_text(layout, state.selection, allocator);
}

fn bool selectable_text_copy_to_clipboard(SelectableTextLayout* layout, SelectableTextState* state)
{
	bool copied = false;
	@pool()
	{
		String text = selectable_text_copy_selection(layout, state, tmem);
		if (text.len > 0)
		{
			clipboard_copy_text(text);
			copied = true;
		}
	};
	return copied;
}