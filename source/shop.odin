package game

import "core:fmt"
import "core:math"
import "core:math/linalg"

import rl "vendor:raylib"
import "vendor:raylib/rlgl"

PlayerUpgrades :: bit_set[UpgradeID; u32]
UpgradeID :: enum {
  Second_Boost,
  Third_Boost,
  Starting_Boost,
  Faster_Boost_Charging,
  Fastest_Boost_Charging,
  Stronger_Boost,
  Fast_Engines,
  Faster_Engines,
  Fastest_Engines,
  Sharper_Turning,
}
@(rodata)
UpgradeID_name := [UpgradeID]string{
  .Second_Boost = "Second Boost",
  .Third_Boost = "Third Boost",
  .Starting_Boost = "Starting Boost",
  .Faster_Boost_Charging = "Faster Boost Charging",
  .Fastest_Boost_Charging = "Fastest Boost Charging",
  .Stronger_Boost = "Stronger Boost",
  .Fast_Engines = "Fast Engines",
  .Faster_Engines = "Faster Engines",
  .Fastest_Engines = "Fastest Engines",
  .Sharper_Turning = "Sharper Turning",
}
@(rodata)
UpgradeID_prereqs := [UpgradeID]PlayerUpgrades{
  .Second_Boost = {  },
  .Third_Boost = { .Second_Boost },
  .Starting_Boost = { .Second_Boost },
  .Faster_Boost_Charging = {  },
  .Fastest_Boost_Charging = { .Faster_Boost_Charging },
  .Stronger_Boost = {  },
  .Fast_Engines = {  },
  .Faster_Engines = { .Fast_Engines },
  .Fastest_Engines = { .Faster_Engines },
  .Sharper_Turning = {  },
}
@(rodata)
UpgradeID_cost := [UpgradeID]int{
  .Second_Boost = 1000,
  .Third_Boost = 2000,
  .Starting_Boost = 3000,
  .Faster_Boost_Charging = 1500,
  .Fastest_Boost_Charging = 3000,
  .Stronger_Boost = 5000,
  .Fast_Engines = 1000,
  .Faster_Engines = 2000,
  .Fastest_Engines = 4000,
  .Sharper_Turning = 2000,
}

ShipID :: enum u8 {
  Nomad_MkI,
  Dart_8,
  NullVector,
}
ShipID_model := [ShipID]^rl.Model{
  .Nomad_MkI = &player_nomad_model,
  .Dart_8 = &player_dart_model,
  .NullVector = &player_vector_model,
}

update_player_upgrades :: proc() {
  switch persistent.ship_select {
    case .Nomad_MkI:
      player_ship = {
        max_boosts = 1,
        boost_start_charge = 0.25,
        boost_charge_speed = 0.0375,
        boost_impulse = 100,
        boost_half_life = 0.5,
        turn_speed = 5,
        turn_half_life = 0.5,
        ship_speed = 15,
        display_speed = 0.15,
        display_handling = 0.25,
      }
    case .Dart_8:
      player_ship = {
        max_boosts = 1,
        boost_start_charge = 0.5,
        boost_charge_speed = 0.0475,
        boost_impulse = 125,
        boost_half_life = 0.45,
        turn_speed = 4,
        turn_half_life = 0.6,
        ship_speed = 20,
        display_speed = 0.22,
        display_handling = 0.2,
      }
    case .NullVector:
      player_ship = {
        max_boosts = 1,
        boost_start_charge = 0.25,
        boost_charge_speed = 0.0375,
        boost_impulse = 100,
        boost_half_life = 0.5,
        turn_speed = 10,
        turn_half_life = 0.333,
        ship_speed = 12,
        display_speed = 0.12,
        display_handling = 0.45,
      }
  }
  for upgrade in persistent.enabled_upgrades {
    if upgrade_preqs_met(upgrade) {
      switch upgrade {
        case .Second_Boost:
          player_ship.max_boosts += 1
        case .Third_Boost:
          player_ship.max_boosts += 1
        case .Starting_Boost:
          player_ship.boost_start_charge = 1
        case .Faster_Boost_Charging:
          player_ship.boost_charge_speed *= 1.33
        case .Fastest_Boost_Charging:
          player_ship.boost_charge_speed *= 1.33
        case .Stronger_Boost:
          player_ship.boost_impulse *= 1.25
          player_ship.boost_half_life *= 1.5
        case .Fast_Engines:
          player_ship.ship_speed *= 1.33
          player_ship.display_speed *= 1.33
        case .Faster_Engines:
          player_ship.ship_speed *= 1.33
          player_ship.display_speed *= 1.33
        case .Fastest_Engines:
          player_ship.ship_speed *= 1.33
          player_ship.display_speed *= 1.33          
        case .Sharper_Turning:
          player_ship.turn_speed *= 1.5
          player_ship.turn_half_life *= 0.5
          player_ship.display_handling *= 3
      }
    }
  }
}

upgrade_preqs_met :: proc(upgrade : UpgradeID, ttl := 10) -> bool {
  if ttl <= 0 {
    return false
  }

  if UpgradeID_prereqs[upgrade] & persistent.enabled_upgrades != UpgradeID_prereqs[upgrade] {
    return false
  }
  for prereq in UpgradeID_prereqs[upgrade] {
    if !upgrade_preqs_met(prereq, ttl-1) {
      return false
    }
  }
  return true
}

update_and_draw_ship_configure :: proc() {
  camera = rl.Camera3D {
    position   = { -4.5+f32(math.sin(0.25*animation_time)), 3.25+f32(math.sin(0.66*animation_time)), 0 },
    target     = { 0, -0.5, -2 },
    up         = { 0, 1, 0 },
    fovy       = 60,
    projection = .PERSPECTIVE,
  }
  rl.BeginMode3D(camera)
    rl.ClearBackground({ 50, 0, 50, 0 })
    rot := 15*f32(animation_time)
    forward := V3{ math.sin(RAD_PER_DEG * rot), 0, math.cos(RAD_PER_DEG * rot) }
    right := V3{ -forward.z, 0, forward.x }
    grid_min := V3{ 0, -0.25, 0 }

    CELLS_PER_GRID :: 5
    cell_size := f32(0.5)
    for _ in 0..<6 {
      for x := f32(-CELLS_PER_GRID)/2; x <= f32(CELLS_PER_GRID)/2; x += 1 {
        rl.DrawLine3D(grid_min +
            -f32(CELLS_PER_GRID)/2*cell_size*forward +
            cell_size*f32(x)*right,
          grid_min +
            f32(CELLS_PER_GRID)/2*cell_size*forward +
            cell_size*f32(x)*right, rl.GREEN)
      }
      for z := f32(-CELLS_PER_GRID)/2; z <= f32(CELLS_PER_GRID)/2; z += 1 {
        rl.DrawLine3D(grid_min +
            -f32(CELLS_PER_GRID)/2*cell_size*right +
            cell_size*f32(z)*forward,
          grid_min +
          f32(CELLS_PER_GRID)/2*cell_size*right +
          cell_size*f32(z)*forward, rl.GREEN)
      }
      cell_size *= CELLS_PER_GRID
    }
    rlgl.DrawRenderBatchActive()

    rlgl.PushMatrix()
      player_trs := rl.Matrix(linalg.matrix4_rotate(-RAD_PER_DEG * rot, { 0, 1, 0 }))
      rlgl.MultMatrixf(&player_trs[0][0])
      rl.DrawModel(ShipID_model[persistent.ship_select]^, 0, 2, rl.WHITE)
    rlgl.PopMatrix()
  rl.EndMode3D()

  // GUI:
    r_menu := rect_screen()
    op_size := (0.8/(1.5*OP_COUNT)) * r_menu.h
    op_spacing := 0.5 * op_size
    menu_width := 20 * op_size
    menu_height := OP_COUNT*(op_size+op_spacing) + 2*op_spacing

    r_preview := r_menu
    r_menu = rect_cut_left(&r_preview, min(r_menu.w, menu_width))
    rl.DrawRectangleRec(ray_rect(r_menu), { 0, 0, 0, 100 })

    time_size := 0.045*r_menu.h
    r_time := rect_cut_top(&r_menu, time_size)
    time := now()
    s_time := fmt.ctprintf("%d:%02d %s", (((time.hour + 11) % 12) + 1), time.minute, (time.hour >= 12) ? "PM" : "AM")
    r_time_text := rl.MeasureTextEx(rl.GetFontDefault(), s_time, time_size, 2)
    rl.DrawTextEx(rl.GetFontDefault(), s_time, rect_center(r_time) - r_time_text/2, time_size, 2, rl.WHITE)

    draw_text(fmt.ctprintf("$%d", persistent.money), { (f32(rl.GetScreenWidth()) + r_menu.w)/2, 48 }, 64, rl.WHITE, rl.BLACK)

    current_speed, current_handling := player_ship.display_speed, player_ship.display_handling
    preview_speed, preview_handling := current_speed, current_handling

    r_menu = rect_anchored(rect_center(r_menu), { r_menu.w, menu_height })
    STATIC_OP_COUNT :: 5
    OP_COUNT :: STATIC_OP_COUNT + len(UpgradeID)
    rect_cut_top(&r_menu, op_spacing)
    if button("< Main Menu", rect_cut_top(&r_menu, op_size), rl.WHITE, rl.RED, menu_current = &level_select.key_index, menu_index = 0) {
      update_save()
      rl.PlaySound(sounds.ui_select)
      level_select.key_index = 1
      mode = .Level_Select
    }
    rect_cut_top(&r_menu, 2*op_spacing)
    switch purchase_toggle_option("Recolor Ship", 100, false, true, false, false, rect_cut_top(&r_menu, op_size), 1) {
      case .None, .Toggle:
        // nop
      case .Error:
        rl.PlaySound(sounds.ui_error)
      case .Purchase:
        persistent.money -= 100
        hsv := rl.ColorToHSV(persistent.ship_colors[persistent.ship_select])
        h := hsv[0] + 100
        if h > 360 {
          h -= 360
        }
        persistent.ship_colors[persistent.ship_select] = rl.ColorFromHSV(h, 1, 1)
        rl.PlaySound(sounds.ui_select)
        update_save()
    }
    rect_cut_top(&r_menu, op_spacing)
    // Preview Nomad:
    if level_select.key_index == 2 {
      old_ship := persistent.ship_select
      persistent.ship_select = .Nomad_MkI
      update_player_upgrades()
      preview_speed = player_ship.display_speed
      preview_handling = player_ship.display_handling
      persistent.ship_select = old_ship
      update_player_upgrades()
    }
    switch purchase_toggle_option("Ship: Nomad Mk I", 0, true, true, persistent.ship_select == .Nomad_MkI, false, rect_cut_top(&r_menu, op_size), 2, no_enabled_text = true) {
      case .None:
        // nop
      case .Toggle:
        rl.PlaySound(sounds.ui_select)
        persistent.ship_select = .Nomad_MkI
      case .Error:
        rl.PlaySound(sounds.ui_error)
      case .Purchase:
        // nop
    }
    rect_cut_top(&r_menu, op_spacing)
    // Preview Dart:
    if level_select.key_index == 3 {
      old_ship := persistent.ship_select
      persistent.ship_select = .Dart_8
      update_player_upgrades()
      preview_speed = player_ship.display_speed
      preview_handling = player_ship.display_handling
      persistent.ship_select = old_ship
      update_player_upgrades()
    }
    switch purchase_toggle_option("Ship: Dart.8", 1000, .Dart_8 in persistent.purchased_ships, true, persistent.ship_select == .Dart_8, false, rect_cut_top(&r_menu, op_size), 3, no_enabled_text = true) {
      case .None:
        // nop
      case .Toggle:
        rl.PlaySound(sounds.ui_select)
        persistent.ship_select = .Dart_8
      case .Error:
        rl.PlaySound(sounds.ui_error)
      case .Purchase:
        persistent.money -= 1000
        persistent.purchased_ships += { .Dart_8 }
        persistent.ship_select = .Dart_8
        rl.PlaySound(sounds.ui_select)
        update_save()
    }
    rect_cut_top(&r_menu, op_spacing)
    // Preview Vector:
    if level_select.key_index == 4 {
      old_ship := persistent.ship_select
      persistent.ship_select = .NullVector
      update_player_upgrades()
      preview_speed = player_ship.display_speed
      preview_handling = player_ship.display_handling
      persistent.ship_select = old_ship
      update_player_upgrades()
    }
    switch purchase_toggle_option("Ship: Null Vector", 1000, .NullVector in persistent.purchased_ships, true, persistent.ship_select == .NullVector, false, rect_cut_top(&r_menu, op_size), 4, no_enabled_text = true) {
      case .None:
        // nop
      case .Toggle:
        rl.PlaySound(sounds.ui_select)
        persistent.ship_select = .NullVector
      case .Error:
        rl.PlaySound(sounds.ui_error)
      case .Purchase:
        persistent.money -= 1000
        persistent.purchased_ships += { .NullVector }
        persistent.ship_select = .NullVector
        rl.PlaySound(sounds.ui_select)
        update_save()
    }
    rect_cut_top(&r_menu, op_spacing)
    menu_idx := STATIC_OP_COUNT
    for upgrade in UpgradeID {
      rect_cut_top(&r_menu, op_spacing)
      defer menu_idx += 1

      // Preview:
      if level_select.key_index == menu_idx {
        old_enabled := persistent.enabled_upgrades
        persistent.enabled_upgrades ~= { upgrade }
        update_player_upgrades()
        preview_speed = player_ship.display_speed
        preview_handling = player_ship.display_handling
        persistent.enabled_upgrades = old_enabled
        update_player_upgrades()
      }

      switch purchase_toggle_option(UpgradeID_name[upgrade], UpgradeID_cost[upgrade], upgrade in persistent.purchased_upgrades, upgrade_preqs_met(upgrade), upgrade in persistent.enabled_upgrades, UpgradeID_prereqs[upgrade] & persistent.purchased_upgrades != UpgradeID_prereqs[upgrade], rect_cut_top(&r_menu, op_size), menu_idx) {
        case .None:
          // nop
        case .Error:
          rl.PlaySound(sounds.ui_error)
        case .Toggle:
          rl.PlaySound(sounds.ui_select)
          persistent.enabled_upgrades ~= { upgrade }
        case .Purchase:
          rl.PlaySound(sounds.ui_select)
          persistent.money -= UpgradeID_cost[upgrade]
          persistent.purchased_upgrades += { upgrade }
          persistent.enabled_upgrades += { upgrade }
          update_save()
      }
    }
    // Stats preview (over the ship model):
    r_stats := rect_anchored({ rect_center(r_preview).x, r_preview.y + 0.85 * r_preview.h },
                             { 0.6 * r_preview.w, 0.18 * r_preview.h })
    r_speed := rect_cut_top(&r_stats, 0.45 * r_stats.h)
    rect_cut_top(&r_stats, 0.1 * r_stats.h)
    r_handling := r_stats
    draw_stat_bar("Speed", r_speed, current_speed, preview_speed)
    draw_stat_bar("Handling", r_handling, current_handling, preview_handling)
}

draw_stat_bar :: proc(label: cstring, r: Rect, current, preview: f32) {
  r := r
  r_label := rect_cut_top(&r, 0.45 * r.h)
  r_bar := r

  rl.DrawTextEx(rl.GetFontDefault(), label, { r_label.x, r_label.y }, r_label.h, 2, rl.WHITE)
  rl.DrawRectangleRec(ray_rect(r_bar), { 0, 0, 0, 160 })

  x0 := r_bar.x
  x_lo := r_bar.x + r_bar.w * clamp(min(current, preview), 0, 1)
  x_hi := r_bar.x + r_bar.w * clamp(max(current, preview), 0, 1)

  rl.DrawRectangleRec({ x0, r_bar.y, x_lo - x0, r_bar.h }, rl.WHITE)
  rl.DrawRectangleRec({ x_lo, r_bar.y, x_hi - x_lo, r_bar.h }, (preview > current) ? rl.GREEN : rl.RED)
  rl.DrawRectangleLinesEx(ray_rect(r_bar), 2, rl.WHITE)
}

update_and_draw_key_configure :: proc() {
  camera = rl.Camera3D {
    position   = { 14, 6, 6 },
    target     = { 0, -1, 0 },
    up         = { 0, 1, 0 },
    fovy       = 30,
    projection = .PERSPECTIVE,
  }
  rl.BeginMode3D(camera)
    rl.ClearBackground({ 0, 150, 0, 0 })
    forward := V3{ 0, 0, -1 }
    right := V3{ -forward.z, 0, forward.x }
    grid_min := V3{ 0, -0.25, 0 }

    CELLS_PER_GRID :: 5
    _, t := math.modf(0.3*animation_time)
    cell_size := 6.25 * math.pow(f32(CELLS_PER_GRID), f32(t))
    for _ in 0..<6 {
      for x := f32(-CELLS_PER_GRID)/2; x <= f32(CELLS_PER_GRID)/2; x += 1 {
        rl.DrawLine3D(grid_min +
            -f32(CELLS_PER_GRID)/2*cell_size*forward +
            cell_size*f32(x)*right,
          grid_min +
            f32(CELLS_PER_GRID)/2*cell_size*forward +
            cell_size*f32(x)*right, rl.BLACK)
      }
      for z := f32(-CELLS_PER_GRID)/2; z <= f32(CELLS_PER_GRID)/2; z += 1 {
        rl.DrawLine3D(grid_min +
            -f32(CELLS_PER_GRID)/2*cell_size*right +
            cell_size*f32(z)*forward,
          grid_min +
          f32(CELLS_PER_GRID)/2*cell_size*right +
          cell_size*f32(z)*forward, rl.BLACK)
      }
      cell_size /= CELLS_PER_GRID
    }
    rlgl.DrawRenderBatchActive()
  rl.EndMode3D()

  // GUI:
    r_menu := rect_screen()
    op_size := (0.8/(1.5*OP_COUNT)) * r_menu.h
    op_spacing := 0.5 * op_size
    menu_width := 24 * op_size
    menu_height := OP_COUNT*(op_size+op_spacing) + op_spacing + op_spacing

    r_menu = rect_anchored(rect_center(r_menu), { min(r_menu.w, menu_width), menu_height })
    rl.DrawRectangleRec(ray_rect(r_menu), { 0, 0, 0, 100 })

    OP_COUNT :: 18
    rect_cut_top(&r_menu, op_spacing)
    if button("< Main Menu", rect_cut_top(&r_menu, op_size), rl.WHITE, rl.RED, menu_current = &level_select.key_index, menu_index = 0) {
      update_save()
      rl.PlaySound(sounds.ui_select)
      level_select.key_index = 2
      mode = .Level_Select
    }
    rect_cut_top(&r_menu, 2*op_spacing)
    if persistent.y_inversion {
      if button("Invert Y-Axis : Enabled", rect_cut_top(&r_menu, op_size), rl.WHITE, rl.YELLOW, menu_current = &level_select.key_index, menu_index = 1) {
        rl.PlaySound(sounds.ui_select)
        persistent.y_inversion = false
      }
    } else {
      if button("Invert Y-Axis : Disabled", rect_cut_top(&r_menu, op_size), rl.WHITE, rl.YELLOW, menu_current = &level_select.key_index, menu_index = 1) {
        rl.PlaySound(sounds.ui_select)
        persistent.y_inversion = true
      }
    }
    rect_cut_top(&r_menu, op_spacing)
    do_keymaping(rect_cut_top(&r_menu, op_size), persistent.y_inversion ? "Menu Up / Turn Down" : "Menu Up / Turn Up", &persistent.keys.up, 2)
    rect_cut_top(&r_menu, op_spacing)
    do_keymaping(rect_cut_top(&r_menu, op_size), persistent.y_inversion ? "Menu Down / Turn Up" : "Menu Down / Turn Down", &persistent.keys.down, 3)
    rect_cut_top(&r_menu, op_spacing)
    do_keymaping(rect_cut_top(&r_menu, op_size), "Turn Left", &persistent.keys.left, 4)
    rect_cut_top(&r_menu, op_spacing)
    do_keymaping(rect_cut_top(&r_menu, op_size), "Turn Right", &persistent.keys.right, 5)
    rect_cut_top(&r_menu, op_spacing)
    do_keymaping(rect_cut_top(&r_menu, op_size), "Roll CCW", &persistent.keys.roll_left, 6)
    rect_cut_top(&r_menu, op_spacing)
    do_keymaping(rect_cut_top(&r_menu, op_size), "Roll CW", &persistent.keys.roll_right, 7)
    rect_cut_top(&r_menu, op_spacing)
    do_keymaping(rect_cut_top(&r_menu, op_size), "Thrust / Menu Select", &persistent.keys.thrust, 8)
    rect_cut_top(&r_menu, op_spacing)
    do_keymaping(rect_cut_top(&r_menu, op_size), "Break", &persistent.keys.halt, 9)
    rect_cut_top(&r_menu, op_spacing)
    do_keymaping(rect_cut_top(&r_menu, op_size), "Alpha Drive", &persistent.keys.low_gear, 10)
    rect_cut_top(&r_menu, op_spacing)
    do_keymaping(rect_cut_top(&r_menu, op_size), "Beta Drive", &persistent.keys.mid_gear, 11)
    rect_cut_top(&r_menu, op_spacing)
    do_keymaping(rect_cut_top(&r_menu, op_size), "Gamma Drive", &persistent.keys.high_gear, 12)
    rect_cut_top(&r_menu, op_spacing)
    do_keymaping(rect_cut_top(&r_menu, op_size), "Boost", &persistent.keys.boost, 13)
    rect_cut_top(&r_menu, op_spacing)
    do_keymaping(rect_cut_top(&r_menu, op_size), "Rear View", &persistent.keys.look_back, 14)
    rect_cut_top(&r_menu, op_spacing)
    do_keymaping(rect_cut_top(&r_menu, op_size), "Nav. Gimbal", &persistent.keys.view_gimbal, 15)
    rect_cut_top(&r_menu, op_spacing)
    do_keymaping(rect_cut_top(&r_menu, op_size), "Pause", &persistent.keys.menu, 16)
    rect_cut_top(&r_menu, op_spacing)
    if button("Load Defaults", rect_cut_top(&r_menu, op_size), rl.WHITE, rl.YELLOW, menu_current = &level_select.key_index, menu_index = 17) {
      rl.PlaySound(sounds.ui_select)
      load_default_keybindings()
    }
    do_keymaping :: proc(rect : Rect, name : string, key : ^rl.KeyboardKey, menu_index : int) {
      @static focused_key : int = -1
      rect := rect
      NAME_RATION :: 0.6

      if focused_key >= 0 {
        level_select.key_index = focused_key
      }

      if focused_key == menu_index {
        press := rl.GetKeyPressed()
        if press != .KEY_NULL {
          if press == .ESCAPE || press == .ENTER || press == .KP_ENTER {
            rl.PlaySound(sounds.ui_error)
            focused_key = -1
          } else {
            key^ = press
            rl.PlaySound(sounds.ui_select)
            focused_key = -1
          }
        } else if button(fmt.ctprint(name), rect_cut_left(&rect, NAME_RATION*rect.w), rl.WHITE, rl.GREEN, menu_current = &level_select.key_index, menu_index = menu_index) ||
                  button("<Press Key>", rect, rl.WHITE, rl.GREEN, menu_current = &level_select.key_index, menu_index = menu_index, linked_button = true)
        {
          rl.PlaySound(sounds.ui_error)
          focused_key = -1
        }
      } else {
        if button(fmt.ctprint(name), rect_cut_left(&rect, NAME_RATION*rect.w), rl.WHITE, rl.YELLOW, menu_current = &level_select.key_index, menu_index = menu_index) ||
           button(fmt.ctprint(key^), rect, rl.WHITE, rl.YELLOW, menu_current = &level_select.key_index, menu_index = menu_index, linked_button = true)
        {
          rl.PlaySound(sounds.ui_select)
          focused_key = menu_index
        }
      }
    }
}

purchase_toggle_option :: proc(name : string, cost : int, purchased : bool, pereqs : bool, enabled : bool, locked : bool, rect : Rect, menu_idx : int, no_enabled_text := false) -> enum { None, Toggle, Purchase, Error } {
  if purchased {
    // Enable/Disable:
    color, hover_color := rl.LIGHTGRAY, rl.WHITE
    if !pereqs {
      color, hover_color = rl.DARKGRAY, rl.GRAY
    }
    if enabled {
      color.rb /= 2
      hover_color.rb /= 2
    } else {
      color.gb /= 2
      hover_color.gb /= 2
    }
    if no_enabled_text {
      if button(fmt.ctprint(name), rect, color, hover_color, menu_current = &level_select.key_index, menu_index = menu_idx) {
        return .Toggle
      }
    } else {
      if button(fmt.ctprintf("%s: %s", name, (enabled) ? "Enabled" : "Disabled"), rect, color, hover_color, menu_current = &level_select.key_index, menu_index = menu_idx) {
        return .Toggle
      }
    }
  } else {
    // Buy:
    if pereqs {
      if button(fmt.ctprintf("%s ($%d)", name, cost), rect, rl.LIGHTGRAY, (persistent.money >= cost) ? rl.GREEN : rl.RED, menu_current = &level_select.key_index, menu_index = menu_idx) {
        if persistent.money >= cost {
          return .Purchase
        } else {
          return .Error
        }
      }
    } else {
      if button(fmt.ctprintf("%s (locked)", name), rect, rl.DARKGRAY, rl.GRAY, menu_current = &level_select.key_index, menu_index = menu_idx) {
        return .Error
      }
    }
  }
  return .None
}
