module yun;
import std::io;

import raylib6::rl;
import yun::accessibility;
import yun::input;
import yun::theme;
import yun::topbar;
import yun::ui;
import std::math::geometry;

<* Draws the F3 diagnostics overlay inline at its draw-block position. *>
macro void @draw_diagnostics(s)
{
	if (input::key_down(rl::RLKeyboardKey.F3))
	{
		Rect content = topbar::content_rect();
		rl::draw_fps((int)content.x + 10, (int)content.y + 10);
		if (s.project_open)
		{
			@pool()
			{
				String counter = string::format(
					tmem,
					"editors: %d awake / %d asleep",
					(long)s.project.awake_count,
					(long)s.project.asleep_count
				);
				ui::text_draw_ex(
					s.font,
					counter.zstr_tcopy(),
					{ content.x + (float)ui::px(10), content.y + (float)ui::px(54) },
					(float)ui::tpx(14),
					0.0f,
					theme::current().panel_dim
				);
				String cards_stat = string::format(
					tmem,
					"cards: %d in view / %d hidden by folder / %d culled",
					(long)s.project.stat_visible_cards,
					(long)s.project.stat_hidden_cards,
					(long)s.project.stat_culled_cards
				);
				ui::text_draw_ex(
					s.font,
					cards_stat.zstr_tcopy(),
					{ content.x + (float)ui::px(10), content.y + (float)ui::px(94) },
					(float)ui::tpx(14),
					0.0f,
					theme::current().panel_dim
				);
				String perf = string::format(
					tmem,
					"frame %.2fms  update %.2f  draw %.2f  scan %.2f",
					s.prof_frame,
					s.prof_update,
					s.prof_draw,
					s.prof_scan
				);
				ui::text_draw_ex(
					s.font,
					perf.zstr_tcopy(),
					{ content.x + (float)ui::px(10), content.y + (float)ui::px(74) },
					(float)ui::tpx(14),
					0.0f,
					theme::current().panel_dim
				);
				String semantics = string::format(
					tmem,
					"semantics: %d nodes / %d actionable  bridge=%s",
					(long)ui::semantic_count(),
					(long)ui::semantic_actionable_count(),
					accessibility::accessibility_bridge_status_name(accessibility::accessibility_bridge_status())
				);
				ui::text_draw_ex(
					s.font,
					semantics.zstr_tcopy(),
					{ content.x + (float)ui::px(10), content.y + (float)ui::px(114) },
					(float)ui::tpx(14),
					0.0f,
					theme::current().panel_dim
				);
			};
		}
	}
}

<* Updates smoothed frame/update/draw/scan profile averages inline. *>
macro void @frame_profile(s)
{
	s.prof_update += (s.update_ms - s.prof_update) * 0.1;
	s.prof_draw += (s.draw_ms - s.prof_draw) * 0.1;
	s.prof_scan += (s.scan_ms - s.prof_scan) * 0.1;
	s.prof_frame += ((rl::get_time() - s.frame_start) * 1000.0 - s.prof_frame) * 0.1;
}

<* Samples/prints the render benchmark and returns true when the frame loop should stop. *>
macro bool @frame_benchmark(s)
{
	if (s.benchmark_on && !s.bench_ready && s.frame_count > 20000)
	{
		io::printn("benchmark: project did not finish opening; aborting");
		return true;
	}
	if (s.bench_ready && s.frame_count > s.bench_warmup)
	{
		double ms = (rl::get_time() - s.frame_start) * 1000.0;
		s.bench_sum += ms;
		if (ms > s.bench_max) s.bench_max = ms;
		if (ms < s.bench_min) s.bench_min = ms;
		if (ms > 16.7) s.bench_over++;
		s.bench_samples++;
		if (s.bench_samples >= s.benchmark_frames)
		{
			double avg = s.bench_sum / (double)s.bench_samples;
			io::printfn(
				"benchmark: %d cards | %d folders | %d frames | avg %.2f ms  min %.2f  max %.2f  | over 16.7ms: %d  (%.1f fps)",
				(int)s.project.cards.len(),
				(int)s.project.folders.len(),
				(int)s.bench_samples,
				avg,
				s.bench_min,
				s.bench_max,
				(int)s.bench_over,
				1000.0 / avg
			);
			return true;
		}
	}
	return false;
}