package game

import "core:fmt"

import rl "vendor:raylib"

victory_timer : f32

start_victory :: proc() {
  victory_timer = 0
  level_select.key_index = 1
  if play_recording.total_time > 0 {
    play_recording.total_time = player.ship_clock
    if player.ship_clock < persistent.personal_bests[level_select.level_id][level_select.difficulty].total_time || persistent.personal_bests[level_select.level_id][level_select.difficulty].total_time <= 0 {
      persistent.personal_bests[level_select.level_id][level_select.difficulty] = play_recording
      persistent.personal_bests[level_select.level_id][level_select.difficulty].index = 0
    }
    last_recordings[level_select.level_id][level_select.difficulty] = play_recording
    last_recordings[level_select.level_id][level_select.difficulty].index = 0
    update_selected_ghost()
  }

  // Difficulty
  switch level_select.difficulty {
    case .Normal:
      persistent.money += 25
    case .Advanced:
      persistent.money += 50
    case .Expert:
      persistent.money += 100
  }

  // Beat Rivals
  if player.ship_clock >= rival_recordings[level_select.level_id][level_select.difficulty][2].total_time {
    persistent.money += 1000
  } else if player.ship_clock >= rival_recordings[level_select.level_id][level_select.difficulty][1].total_time {
    persistent.money += 500
  } else if player.ship_clock >= rival_recordings[level_select.level_id][level_select.difficulty][0].total_time {
    persistent.money += 100
  }

  persistent.play_count[level_select.level_id][level_select.difficulty] += 1
  if persistent.play_count[level_select.level_id][level_select.difficulty] == 1 {
    // First Attempt
    persistent.money += 500
  } else {
    if player.ship_clock <= persistent.personal_bests[level_select.level_id][level_select.difficulty].total_time {
      // New PB
      persistent.money += 750
    }
  }
  update_save()
}

update_and_draw_victory :: proc() {
  victory_timer += delta_time

  rect := rect_screen()
  rl.DrawRectangleRec(rect, { 0, 0, 0, 50 })

  text_rect : Rect
  text_rect = rect_cut_top(&rect, 0.15*rect.h)
  draw_text("Finished", rect_center(text_rect), text_rect.h, rl.YELLOW, rl.BLACK)

  menu_op_height := 0.1 * rect.h
  menu_op_spacing := 0.5 * menu_op_height
  menu_width := 7*menu_op_height
  menu_height := MENU_OP * (menu_op_height+menu_op_spacing) + menu_op_spacing
  right_rect := rect_cut_right(&rect, min(rect.w, menu_width))

  // Left:
    left_rect := rect
    pay_line_height := min(0.05*f32(left_rect.w), 0.075*f32(left_rect.h))
    pay_line_spacing := 0.1*pay_line_height
    line_rect : Rect
    // Time:
      line_rect = rect_cut_top(&left_rect, 2.5*pay_line_height)
      draw_timer(rect_center(line_rect), player.ship_clock, .Full, line_rect.h, rl.WHITE, rl.BLACK, { 0.5, 0.5 })
      text_rect = rect_cut_top(&left_rect, 1.5*pay_line_height)
      if player.ship_clock <= persistent.personal_bests[level_select.level_id][level_select.difficulty].total_time &&
         persistent.play_count[level_select.level_id][level_select.difficulty] > 1
      {
        if int(2 * victory_timer) % 2 == 0 {
          draw_text("New Personal Best", rect_center(text_rect), text_rect.h, rl.GOLD, rl.RED)
        } else {
          draw_text("New Personal Best", rect_center(text_rect), text_rect.h, rl.RED, rl.GOLD)
        }
      }
      rect_cut_top(&left_rect, 0.5*pay_line_height)

    // Payout:
      PAYMENT_LINES :: 6
      payment_height := PAYMENT_LINES*(pay_line_height+pay_line_spacing)
      left_rect = rect_anchored(rect_center(left_rect), { left_rect.w, payment_height })
      line_rect = rect_cut_top(&left_rect, pay_line_height)

      total_gain := 0
      text_rect = rect_cut_left(&line_rect, 0.75*line_rect.w)
      switch level_select.difficulty {
        case .Normal:
          draw_text("Completed Standard Race", rect_center(text_rect), text_rect.h, rl.LIGHTGRAY, rl.DARKGRAY)
          draw_text("+$25", rect_center(line_rect), line_rect.h, rl.WHITE, rl.DARKGRAY)
          total_gain += 25
        case .Advanced:
          draw_text("Completed Advanced Race", rect_center(text_rect), text_rect.h, rl.LIGHTGRAY, rl.DARKGRAY)
          draw_text("+$50", rect_center(line_rect), line_rect.h, rl.WHITE, rl.DARKGRAY)
          total_gain += 50
        case .Expert:
          draw_text("Completed Expert Race", rect_center(text_rect), text_rect.h, rl.LIGHTGRAY, rl.DARKGRAY)
          draw_text("+$100", rect_center(line_rect), line_rect.h, rl.WHITE, rl.DARKGRAY)
          total_gain += 100
      }

      rect_cut_top(&left_rect, pay_line_spacing)
      line_rect = rect_cut_top(&left_rect, pay_line_height)
      if player.ship_clock <= persistent.personal_bests[level_select.level_id][level_select.difficulty].total_time &&
         persistent.play_count[level_select.level_id][level_select.difficulty] > 1
      {
        text_rect = rect_cut_left(&line_rect, 0.75*line_rect.w)
        draw_text("New Personal Best", rect_center(text_rect), text_rect.h, rl.LIGHTGRAY, rl.DARKGRAY)
        draw_text("+$750", rect_center(line_rect), line_rect.h, rl.WHITE, rl.DARKGRAY)
        total_gain += 750
      }

      rect_cut_top(&left_rect, pay_line_spacing)
      line_rect = rect_cut_top(&left_rect, pay_line_height)
      if player.ship_clock >= rival_recordings[level_select.level_id][level_select.difficulty][2].total_time {
        text_rect = rect_cut_left(&line_rect, 0.75*line_rect.w)
        draw_text("Beat Challenge Rival", rect_center(text_rect), text_rect.h, rl.LIGHTGRAY, rl.DARKGRAY)
        draw_text("+$1000", rect_center(line_rect), line_rect.h, rl.WHITE, rl.DARKGRAY)
        total_gain += 1000
      } else if player.ship_clock >= rival_recordings[level_select.level_id][level_select.difficulty][1].total_time {
        text_rect = rect_cut_left(&line_rect, 0.75*line_rect.w)
        draw_text("Beat Upgraded Rival", rect_center(text_rect), text_rect.h, rl.LIGHTGRAY, rl.DARKGRAY)
        draw_text("+$500", rect_center(line_rect), line_rect.h, rl.WHITE, rl.DARKGRAY)
        total_gain += 500
      } else if player.ship_clock >= rival_recordings[level_select.level_id][level_select.difficulty][0].total_time {
        text_rect = rect_cut_left(&line_rect, 0.75*line_rect.w)
        draw_text("Beat Standard Rival", rect_center(text_rect), text_rect.h, rl.LIGHTGRAY, rl.DARKGRAY)
        draw_text("+$100", rect_center(line_rect), line_rect.h, rl.WHITE, rl.DARKGRAY)
        total_gain += 100
      }

      rect_cut_top(&left_rect, pay_line_spacing)
      line_rect = rect_cut_top(&left_rect, pay_line_height)
      if persistent.play_count[level_select.level_id][level_select.difficulty] == 1 {
        text_rect = rect_cut_left(&line_rect, 0.75*line_rect.w)
        draw_text("First Attempt", rect_center(text_rect), text_rect.h, rl.LIGHTGRAY, rl.DARKGRAY)
        draw_text("+$500", rect_center(line_rect), line_rect.h, rl.WHITE, rl.DARKGRAY)
        total_gain += 500
      }

      rect_cut_top(&left_rect, pay_line_spacing)
      line_rect = rect_cut_top(&left_rect, pay_line_height)
      text_rect = rect_cut_left(&line_rect, 0.75*line_rect.w)
      draw_text("Total", rect_center(text_rect), text_rect.h, rl.LIGHTGRAY, rl.DARKGRAY)
      draw_text(fmt.ctprintf("+$%d", total_gain), rect_center(line_rect), line_rect.h, rl.WHITE, rl.DARKGRAY)

      rect_cut_top(&left_rect, 2 * pay_line_spacing)
      line_rect = rect_cut_top(&left_rect, pay_line_height)
      text_rect = rect_cut_left(&line_rect, 0.75*line_rect.w)
      draw_text("Banked", rect_center(text_rect), text_rect.h, rl.LIGHTGRAY, rl.DARKGRAY)
      draw_text(fmt.ctprintf("$%d", persistent.money), rect_center(line_rect), line_rect.h, rl.WHITE, rl.DARKGRAY)

  // Right/Menu:
    MENU_OP :: 2
    if victory_timer > 1 {
      right_rect = rect_anchored(rect_center(right_rect), { 0.75 * menu_width, menu_height })
      rl.DrawRectangleRec(right_rect, { 0, 0, 0, 100 })
      rect_cut_top(&right_rect, menu_op_spacing)
      if button("Retry", rect_cut_top(&right_rect, menu_op_height), menu_current = &level_select.key_index, menu_index = 0) {
        end_level(.Restart)
        start_level()
      }
      rect_cut_top(&right_rect, menu_op_spacing)
      if button("Exit", rect_cut_top(&right_rect, menu_op_height), menu_current = &level_select.key_index, menu_index = 1) {
        end_level(.Victory)
      }
    }

}
