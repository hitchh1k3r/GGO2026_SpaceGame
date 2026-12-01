package game

import "core:fmt"
import "core:math/linalg"

import rl "vendor:raylib"

level_select : LevelSelect
LevelSelect :: struct {
  level_id : LevelID,
  difficulty : Difficulty,
  rival : RivalID,
  animation : f32,
  key_index : int,
  ghost_playback_timer : f32,
}

RivalID :: enum {
  Basic,
  Upgraded,
  Challenge,
  Personal_Best,
  Last_Attempt,
}

start_level :: proc() {
  mode = .Flight

  animation_time = 0
  play_recording = {}
  play_recording.ship_id = persistent.ship_select
  play_recording.ship_color = persistent.ship_colors[persistent.ship_select]
  ghost_playback.index = 0
  level.sim_time = 0
  update_player_upgrades()
  launch_player(true)
  rl.UnloadMusicStream(sounds.music)
  switch level_select.level_id {
    case .Space_Station:
      sounds.music = rl.LoadMusicStream("assets/music/PX9 Chaoz Impact.mp3")
    case .Planetary_Ring:
      sounds.music = rl.LoadMusicStream("assets/music/PX9 HyperioxX.mp3")
    // case .Tutorial:
      // sounds.music = rl.LoadMusicStream("assets/music/KMC Furious Freak.mp3")
  }
  rl.PlayMusicStream(sounds.music)
}

end_level :: proc(reason : enum { Exit, Restart, Victory }) {
  animation_time = 0
  switch reason {
    case .Restart:
      // nop
    case .Exit:
      rl.UnloadMusicStream(sounds.music)
      sounds.music = rl.LoadMusicStream("assets/music/KMC Galactic Rap.mp3")
      rl.PlayMusicStream(sounds.music)
      mode = .Level_Select
    case .Victory:
      rl.UnloadMusicStream(sounds.music)
      sounds.music = rl.LoadMusicStream("assets/music/KMC Galactic Rap.mp3")
      rl.PlayMusicStream(sounds.music)
      level_select.key_index = 0
      mode = .Ship_Configure
      update_save()
  }

  tail := player.tail
  if tail != nil {
    tail^ = {}
  }
  player = {}
  player.tail = tail
  ghost_tail := ghost.tail
  if ghost_tail != nil {
    ghost_tail^ = {}
  }
  ghost = {}
  ghost.tail = ghost_tail
  for &cp in level.checkpoints {
    cp.collected = false
    cp.ghost_collected = false
  }
  level_select.key_index = 0
}

update_level_select :: proc(level_select : ^LevelSelect) {
  level_select.animation += 3 * delta_time
  if level_select.animation > 4 {
    level_select.animation = 0
  }
  update_level(&level, delta_time)
}

draw_level_select :: proc(level_select : ^LevelSelect) {
  {
    cam_rotation := linalg.quaternion_angle_axis(-0.1*level.sim_time, { 0, 1, 0 })
    cam_pos := linalg.mul(cam_rotation, level.camera.pos)
    cam_forward := linalg.mul(cam_rotation, level.camera.forward)
    cam_up := linalg.mul(cam_rotation, level.camera.up)
    camera = rl.Camera3D {
      position = cam_pos,
      target = cam_pos + cam_forward,
      up = cam_up,
      fovy = 80,
      projection = .PERSPECTIVE,
    }
  }
  rl.BeginMode3D(camera)
    draw_world(no_dust = true)
  rl.EndMode3D()

  // GUI:

    when PLATFORM == .Desktop {
      op_count := f32(7)
    } else {
      op_count := f32(6)
    }

    r_menu := rect_screen()
    op_size := (0.8/(1.5*op_count)) * r_menu.h
    op_spacing := 0.5 * op_size
    menu_width := 12 * op_size

    // if !persistent.finished_tutorial {
      // op_count -= 3
    // }
    menu_height := op_count*(op_size+op_spacing) - op_spacing + 0.75*op_size

    r_menu = rect_cut_right(&r_menu, min(r_menu.w, menu_width))
    rl.DrawRectangleRec(ray_rect(r_menu), { 0, 0, 0, 100 })

    time_size := 0.045*r_menu.h
    r_time := rect_cut_top(&r_menu, time_size)
    time := now()
    s_time := fmt.ctprintf("%d:%02d %s", (((time.hour + 11) % 12) + 1), time.minute, (time.hour >= 12) ? "PM" : "AM")
    r_time_text := rl.MeasureTextEx(rl.GetFontDefault(), s_time, time_size, 2)
    rl.DrawTextEx(rl.GetFontDefault(), s_time, rect_center(r_time) - r_time_text/2, time_size, 2, rl.WHITE)

    r_menu = rect_anchored(rect_center(r_menu), { menu_width, menu_height })
    // rl.DrawRectangleRec(r_menu, rl.ORANGE)
    // if persistent.finished_tutorial {
      if button("Start", rect_cut_top(&r_menu, op_size), rl.WHITE, rl.GREEN, menu_current = &level_select.key_index, menu_index = 0) {
        rl.PlaySound(sounds.ui_select)
        start_level()
      }
    // } else {
      // if button("Tutorial", rect_cut_top(&r_menu, op_size), rl.WHITE, rl.GREEN, menu_current = &level_select.key_index, menu_index = 0) {
        // rl.PlaySound(sounds.ui_select)
        // start_level()
      // }
    // }
    rect_cut_top(&r_menu, op_spacing)
    if button("Upgrades", rect_cut_top(&r_menu, op_size), rl.WHITE, rl.GREEN, menu_current = &level_select.key_index, menu_index = 1) {
      rl.PlaySound(sounds.ui_select)
      level_select.key_index = 0
      mode = .Ship_Configure
    }
    rect_cut_top(&r_menu, op_spacing)
    if button("Controls", rect_cut_top(&r_menu, op_size), rl.WHITE, rl.GREEN, menu_current = &level_select.key_index, menu_index = 2) {
      rl.PlaySound(sounds.ui_select)
      level_select.key_index = 0
      mode = .Keymap_Configure
    }
    // if persistent.finished_tutorial {
      rect_cut_top(&r_menu, op_spacing)
      switch level_select.level_id {
        // case .Tutorial:
          // if button("Level: Tutorial", rect_cut_top(&r_menu, op_size), rl.WHITE, rl.YELLOW, menu_current = &level_select.key_index, menu_index = 3) {
            // rl.PlaySound(sounds.ui_change)
            // level_select.level_id = .Space_Station
            // update_selected_level()
          // }
        case .Space_Station:
          if button("Level: Space Station", rect_cut_top(&r_menu, op_size), rl.WHITE, rl.YELLOW, menu_current = &level_select.key_index, menu_index = 3) {
            rl.PlaySound(sounds.ui_change)
            level_select.level_id = .Planetary_Ring
            update_selected_level()
          }
        case .Planetary_Ring:
          if button("Level: Planetary Ring", rect_cut_top(&r_menu, op_size), rl.WHITE, rl.YELLOW, menu_current = &level_select.key_index, menu_index = 3) {
            rl.PlaySound(sounds.ui_change)
            level_select.level_id = .Space_Station
            update_selected_level()
          }
      }
      rect_cut_top(&r_menu, op_spacing)
      switch level_select.difficulty {
        case .Normal:
          if button("Circuit: Standard", rect_cut_top(&r_menu, op_size), rl.WHITE, rl.YELLOW, menu_current = &level_select.key_index, menu_index = 4) {
            rl.PlaySound(sounds.ui_change)
            level_select.difficulty = .Advanced
            update_selected_difficulty()
          }
        case .Advanced:
          if button("Circuit: Advanced", rect_cut_top(&r_menu, op_size), rl.WHITE, rl.YELLOW, menu_current = &level_select.key_index, menu_index = 4) {
            rl.PlaySound(sounds.ui_change)
            level_select.difficulty = .Expert
            update_selected_difficulty()
          }
        case .Expert:
          if button("Circuit: Expert", rect_cut_top(&r_menu, op_size), rl.WHITE, rl.YELLOW, menu_current = &level_select.key_index, menu_index = 4) {
            rl.PlaySound(sounds.ui_change)
            level_select.difficulty = .Normal
            update_selected_difficulty()
          }
      }
      rect_cut_top(&r_menu, op_spacing)
      switch level_select.rival {
        case .Basic:
          if button("Rival: Standard", rect_cut_top(&r_menu, op_size), rl.WHITE, rl.YELLOW, menu_current = &level_select.key_index, menu_index = 5) {
            rl.PlaySound(sounds.ui_change)
            level_select.rival = .Upgraded
            update_selected_ghost()
          }
        case .Upgraded:
          if button("Rival: Upgraded Ship", rect_cut_top(&r_menu, op_size), rl.WHITE, rl.YELLOW, menu_current = &level_select.key_index, menu_index = 5) {
            rl.PlaySound(sounds.ui_change)
            level_select.rival = .Challenge
            update_selected_ghost()
          }
        case .Challenge:
          if button("Rival: Challenge", rect_cut_top(&r_menu, op_size), rl.WHITE, rl.YELLOW, menu_current = &level_select.key_index, menu_index = 5) {
            rl.PlaySound(sounds.ui_change)
            level_select.rival = .Personal_Best
            /*
            if persistent.personal_bests[level_select.level_id][level_select.difficulty].total_time <= 0 {
              level_select.rival = .Last_Attempt
              if last_recordings[level_select.level_id][level_select.difficulty].total_time <= 0 {
                level_select.rival = .Basic
              }
            }
            */
            update_selected_ghost()
          }
        case .Personal_Best:
          if button("Rival: Personal Best", rect_cut_top(&r_menu, op_size), rl.WHITE, rl.YELLOW, menu_current = &level_select.key_index, menu_index = 5) {
            rl.PlaySound(sounds.ui_change)
            level_select.rival = .Last_Attempt
            /*
            if last_recordings[level_select.level_id][level_select.difficulty].total_time <= 0 {
              level_select.rival = .Basic
            }
            */
            update_selected_ghost()
          }
        case .Last_Attempt:
          if button("Rival: Last Attempt", rect_cut_top(&r_menu, op_size), rl.WHITE, rl.YELLOW, menu_current = &level_select.key_index, menu_index = 5) {
            rl.PlaySound(sounds.ui_change)
            level_select.rival = .Basic
            update_selected_ghost()
          }
      }
      if ghost_playback.total_time <= 0 {
        draw_text("---", rect_center(rect_cut_top(&r_menu, 0.75*op_size)), 0.75*op_size, rl.GRAY, rl.BLACK)
      } else {
        draw_timer(rect_center(rect_cut_top(&r_menu, 0.75*op_size)), ghost_playback.total_time, .Full, 0.75*op_size, rl.GRAY, rl.BLACK, { 0.5, 0.5 })
      }
    // }
    when PLATFORM == .Desktop {
      rect_cut_top(&r_menu, op_spacing)
      if button("Quit", rect_cut_top(&r_menu, op_size), rl.WHITE, rl.RED, menu_current = &level_select.key_index, menu_index = 6) {
        run = false
      }
    }
}

update_selected_level :: proc() {
  switch level_select.level_id {
    // case .Tutorial:
      // load_level(&level, "assets/levels/tutorial.glb")
    case .Space_Station:
      load_level(&level, "assets/levels/space_station.glb")
    case .Planetary_Ring:
      load_level(&level, "assets/levels/planetary_ring.glb")
  }
  level_select.difficulty = .Normal
  if persistent.personal_bests[level_select.level_id][.Normal].total_time > 0 &&
     persistent.personal_bests[level_select.level_id][.Normal].total_time <=
     rival_recordings[level_select.level_id][.Normal][2].total_time
  {
    if persistent.personal_bests[level_select.level_id][.Advanced].total_time > 0 &&
       persistent.personal_bests[level_select.level_id][.Advanced].total_time <=
       rival_recordings[level_select.level_id][.Advanced][2].total_time
    {
      if persistent.personal_bests[level_select.level_id][.Expert].total_time > 0 &&
         persistent.personal_bests[level_select.level_id][.Expert].total_time <=
         rival_recordings[level_select.level_id][.Expert][2].total_time
      {
        // NOTE player is the fastest, so we will leave difficulty at Normal
      } else {
        level_select.difficulty = .Expert
      }
    } else {
      level_select.difficulty = .Advanced
    }
  }
  update_selected_difficulty()
}

update_selected_difficulty :: proc() {
  level_select.rival = .Basic
  if persistent.personal_bests[level_select.level_id][level_select.difficulty].total_time > 0 &&
     persistent.personal_bests[level_select.level_id][level_select.difficulty].total_time <=
     rival_recordings[level_select.level_id][level_select.difficulty][0].total_time
  {
    if persistent.personal_bests[level_select.level_id][level_select.difficulty].total_time > 0 &&
       persistent.personal_bests[level_select.level_id][level_select.difficulty].total_time <=
       rival_recordings[level_select.level_id][level_select.difficulty][1].total_time
    {
      if persistent.personal_bests[level_select.level_id][level_select.difficulty].total_time > 0 &&
         persistent.personal_bests[level_select.level_id][level_select.difficulty].total_time <=
         rival_recordings[level_select.level_id][level_select.difficulty][2].total_time
      {
        level_select.rival = .Personal_Best
      } else {
        level_select.rival = .Challenge
      }
    } else {
      level_select.rival = .Upgraded
    }
  }
  update_selected_ghost()
}

update_selected_ghost :: proc() {
  ghost_playback = {}
  switch level_select.rival {
    case .Basic:
      ghost_playback = rival_recordings[level_select.level_id][level_select.difficulty][0]
    case .Upgraded:
      ghost_playback = rival_recordings[level_select.level_id][level_select.difficulty][1]
    case .Challenge:
      ghost_playback = rival_recordings[level_select.level_id][level_select.difficulty][2]
    case .Personal_Best:
      ghost_playback = persistent.personal_bests[level_select.level_id][level_select.difficulty]
    case .Last_Attempt:
      ghost_playback = last_recordings[level_select.level_id][level_select.difficulty]
  }
  ghost_playback.index = 0
}

button :: proc(text : cstring, rect : Rect, color := rl.GRAY, color_hover := rl.WHITE, shadow := rl.BLANK, background := rl.BLANK, menu_current : ^int = nil, menu_index : int = 0, linked_button := false) -> bool {
  mouse_over := rect_contains(rect, rl.GetMousePosition())
  selected := mouse_over
  if menu_current != nil {
    selected = (menu_current^ == menu_index) || mouse_over
    if mouse_over {
      menu_current^ = menu_index
    }
    if !linked_button {
      if menu_current^ == -9 {
        menu_current^ = menu_index
      } else if menu_current^ <= -10 {
        if -10-menu_index < menu_current^ {
          menu_current^ = -10-menu_index
        } else {
          menu_current^ = -(menu_current^+10)
        }
      } else {
        if menu_current^ == -1 {
          if is_key(.Pressed, persistent.keys.up, .UP, { .UP, .DOWN, .ENTER }) {
            menu_current^ = -10-menu_index
          }
          if is_key(.Pressed, persistent.keys.down, .DOWN, { .UP, .DOWN, .ENTER }) {
            menu_current^ = menu_index
          }
        } else if selected {
          if any_key(.Pressed, { persistent.keys.thrust }, .ENTER, { .UP, .DOWN, .ENTER }) {
            return true
          }
          if is_key(.Pressed, persistent.keys.up, .UP, { .UP, .DOWN, .ENTER }) {
            menu_current^ = menu_index - 1
            if menu_current^ == -1 {
              menu_current^ = -10-menu_index
            }
          }
          if is_key(.Pressed, persistent.keys.down, .DOWN, { .UP, .DOWN, .ENTER }) {
            menu_current^ = -9
          }
        }
      }
    }
  }
  if background != rl.BLANK {
    rl.DrawRectangleRec(ray_rect(rect), background)
  }
  draw_text(text, rect_center(rect), rect.h, selected ? color_hover : color, shadow)
  return mouse_over && rl.IsMouseButtonPressed(.LEFT)
}
