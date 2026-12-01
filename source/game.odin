package game

import "core:c"
import "core:fmt"
import "core:math"
import "core:math/linalg"

import rl "vendor:raylib"
import "vendor:raylib/rlgl"

RECORDING_HELPERS :: false

run : bool

delta_time : f32
animation_time : f64
radio_static : f32
mode : GameMode
pause_menu_selection : int
GameMode :: enum {
  Level_Select,
  Ship_Configure,
  Keymap_Configure,
  Flight,
}

shader : rl.Shader
player_ship_shader : rl.Shader
player_ship_shader_color : i32
checkpoint_shader : rl.Shader
checkpoint_shader_time : i32
checkpoint_shader_viewpos : i32
static_shader : rl.Shader
static_shader_intensity : i32
static_shader_time : i32
particle_shader : rl.Shader
ring_planet_shader : rl.Shader
ring_planet_shader_time : i32
water_planet_shader : rl.Shader
water_planet_shader_time : i32
planet_clouds_shader : rl.Shader
planet_clouds_shader_time : i32
booster_shader : rl.Shader
booster_shader_time : i32
booster_shader_viewpos : i32
ring_dust_shader : rl.Shader
ring_dust_shader_time : i32
ring_dust_shader_viewpos : i32

material : rl.Material
default_material : rl.Material
ring_planet_material : rl.Material
water_planet_material : rl.Material
planet_clouds_material : rl.Material
booster_material : rl.Material
ring_dust_material : rl.Material

mesh_sphere : rl.Mesh
checkpoint_model : rl.Model
player_nomad_model : rl.Model
player_dart_model : rl.Model
player_vector_model : rl.Model

level : Level

sounds : struct {
  music : rl.Music,
  checkpoint : rl.Sound,
  explosion : rl.Sound,
  countdown : rl.Sound,
  countdown_go : rl.Sound,
  boost : rl.Sound,
  disconnect : rl.Sound,
  ui_change : rl.Sound,
  ui_error : rl.Sound,
  ui_select : rl.Sound,
  boost_charged : rl.Sound,
}

camera : rl.Camera

debug_keys : struct {
  hyper : []rl.KeyboardKey,
  slow : []rl.KeyboardKey,
  slower : []rl.KeyboardKey,
  export_ghosts : rl.KeyboardKey,
  win_race : rl.KeyboardKey,
} = {
  hyper = { .KP_3, .U },
  slow = { .KP_2, .O },
  slower = { .KP_1, .N },
  export_ghosts = .BACKSPACE,
  win_race = .KP_9,
}

persistent : struct {
  personal_bests : [LevelID][Difficulty]Recording,
  ship_select : ShipID,
  money : int,
  purchased_ships : bit_set[ShipID; u8],
  ship_colors : [ShipID]rl.Color,
  purchased_upgrades : PlayerUpgrades,
  enabled_upgrades : PlayerUpgrades,
  y_inversion : bool,
  keys : struct {
    thrust : rl.KeyboardKey,
    left : rl.KeyboardKey,
    up : rl.KeyboardKey,
    right : rl.KeyboardKey,
    roll_left : rl.KeyboardKey,
    roll_right : rl.KeyboardKey,
    low_gear : rl.KeyboardKey,
    mid_gear : rl.KeyboardKey,
    high_gear : rl.KeyboardKey,
    down : rl.KeyboardKey,
    halt : rl.KeyboardKey,
    boost : rl.KeyboardKey,
    look_back : rl.KeyboardKey,
    view_gimbal : rl.KeyboardKey,
    menu : rl.KeyboardKey,
  },
  play_count : [LevelID][Difficulty]int,
  // finished_tutorial : bool,
}

load_default_keybindings :: proc() {
  persistent.keys = {
    thrust = .SPACE,
    left = .A,
    up = .W,
    right = .D,
    down = .S,
    roll_left = .Q,
    roll_right = .E,
    low_gear = .LEFT,
    mid_gear = .RIGHT,
    high_gear = .UP,
    halt = .LEFT_SHIFT,
    boost = .RIGHT_SHIFT,
    look_back = .DOWN,
    view_gimbal = .RIGHT_CONTROL,
    menu = .P,
  }
}

update_save :: proc() {
  storage_save("game", &persistent, size_of(persistent))
}

init :: proc() {
  run = true
  mode = .Level_Select
  rl.SetConfigFlags({ .WINDOW_RESIZABLE })
  rl.SetTargetFPS(60)
  rl.InitWindow(1200, 900, "GGO2026")
  rl.InitAudioDevice()
  rl.SetExitKey(.KEY_NULL)
  rlgl.SetClipPlanes(0.1, 7_500)

  init_rivals()

  load_default_keybindings()
  persistent.ship_colors[.Nomad_MkI] = { 255, 128, 0, 255 }  // Hue: 30
  persistent.ship_colors[.Dart_8] = { 128, 0, 255, 255 }     // Hue: 90
  persistent.ship_colors[.NullVector] = { 0, 255, 128, 255 } // Hue: 150
  storage_load("game", &persistent, size_of(persistent))
  update_player_upgrades()

  sounds.music = rl.LoadMusicStream("assets/music/KMC Galactic Rap.mp3")
  rl.PlayMusicStream(sounds.music)

  sounds.checkpoint = rl.LoadSound("assets/sfx/checkpoint.wav")
  sounds.explosion = rl.LoadSound("assets/sfx/explosion.wav")
  sounds.countdown = rl.LoadSound("assets/sfx/countdown.wav")
  sounds.countdown_go = rl.LoadSound("assets/sfx/countdown_go.wav")
  sounds.boost = rl.LoadSound("assets/sfx/boost.wav")
  sounds.disconnect = rl.LoadSound("assets/sfx/disconnect.wav")
  sounds.ui_change = rl.LoadSound("assets/sfx/ui_change.wav")
  sounds.ui_error = rl.LoadSound("assets/sfx/ui_error.wav")
  sounds.ui_select = rl.LoadSound("assets/sfx/ui_select.wav")
  sounds.boost_charged = rl.LoadSound("assets/sfx/boost_charged.wav")

  static_shader = rl.LoadShader(nil, "assets/shaders/static.fs")
  static_shader_intensity = rl.GetShaderLocation(static_shader, "intensity")
  static_shader_time = rl.GetShaderLocation(static_shader, "time")

  default_material = rl.LoadMaterialDefault()

  particle_shader = rl.LoadShader("assets/shaders/particles.vs", "assets/shaders/particles.fs")

  player_ship_shader = rl.LoadShader("assets/shaders/player_ship.vs", "assets/shaders/dir_light.fs")
  player_ship_shader_color = rl.GetShaderLocation(player_ship_shader, "shipColor")

  checkpoint_shader = rl.LoadShader("assets/shaders/checkpoint.vs", "assets/shaders/checkpoint.fs")
  checkpoint_shader_viewpos = rl.GetShaderLocation(checkpoint_shader, "viewPos")
  checkpoint_shader_time = rl.GetShaderLocation(checkpoint_shader, "time")
  mesh_sphere = rl.GenMeshSphere(1, 32, 32)
  checkpoint_model = rl.LoadModelFromMesh(mesh_sphere)
  checkpoint_model.materials[0].shader = checkpoint_shader

  ring_planet_shader = rl.LoadShader("assets/shaders/ring_planet.vs", "assets/shaders/ring_planet.fs")
  ring_planet_shader_time = rl.GetShaderLocation(ring_planet_shader, "time")
  ring_planet_material = default_material
  ring_planet_material.shader = ring_planet_shader

  water_planet_shader = rl.LoadShader("assets/shaders/ring_planet.vs", "assets/shaders/water_planet.fs")
  water_planet_shader_time = rl.GetShaderLocation(water_planet_shader, "time")
  water_planet_material = default_material
  water_planet_material.shader = water_planet_shader

  planet_clouds_shader = rl.LoadShader("assets/shaders/ring_planet.vs", "assets/shaders/planet_clouds.fs")
  planet_clouds_shader_time = rl.GetShaderLocation(planet_clouds_shader, "time")
  planet_clouds_material = default_material
  planet_clouds_material.shader = planet_clouds_shader

  booster_shader = rl.LoadShader("assets/shaders/checkpoint.vs", "assets/shaders/booster.fs")
  booster_shader_time = rl.GetShaderLocation(booster_shader, "time")
  booster_shader_viewpos = rl.GetShaderLocation(booster_shader, "viewPos")
  booster_material = default_material
  booster_material.shader = booster_shader

  ring_dust_shader = rl.LoadShader("assets/shaders/ring_planet.vs", "assets/shaders/ringdust.fs")
  ring_dust_shader_time = rl.GetShaderLocation(ring_dust_shader, "time")
  ring_dust_shader_viewpos = rl.GetShaderLocation(ring_dust_shader, "viewPos")
  ring_dust_material = default_material
  ring_dust_material.shader = ring_dust_shader

  shader = rl.LoadShader("assets/shaders/dir_light.vs", "assets/shaders/dir_light.fs")
  material = default_material
  material.shader = shader

  player_nomad_model = rl.LoadModel("assets/models/PlayerNomadMkI.glb")
  for i in 0..<player_nomad_model.materialCount {
    player_nomad_model.materials[i].shader = player_ship_shader
  }
  player_dart_model = rl.LoadModel("assets/models/PlayerDart.8.glb")
  for i in 0..<player_dart_model.materialCount {
    player_dart_model.materials[i].shader = player_ship_shader
  }
  player_vector_model = rl.LoadModel("assets/models/PlayerNullVector.glb")
  for i in 0..<player_vector_model.materialCount {
    player_vector_model.materials[i].shader = player_ship_shader
  }

  player.tail = new(PlayerTail)
  ghost.tail = new(PlayerTail)
  update_selected_level()
}

any_key :: proc($STATE : enum { Pressed, Held, Released }, keys : []rl.KeyboardKey, override_key := rl.KeyboardKey.KEY_NULL, ignore_keys := []rl.KeyboardKey{}) -> bool {
  when STATE == .Pressed {
    KEY_TEST :: rl.IsKeyPressed
  } else when STATE == .Held {
    KEY_TEST :: rl.IsKeyDown
  } else when STATE == .Released {
    KEY_TEST :: rl.IsKeyReleased
  } else {
    #panic("Bad STATE")
  }
  if KEY_TEST(override_key) {
    return true
  }
  check_key:
  for key in keys {
    if key != .KEY_NULL && KEY_TEST(key) {
      for ignore in ignore_keys {
        if key == ignore {
          continue check_key
        }
      }
      return true
    }
  }
  return false
}

is_key :: proc($STATE : enum { Pressed, Held, Released }, key : rl.KeyboardKey, override_key := rl.KeyboardKey.KEY_NULL, ignore_keys := []rl.KeyboardKey{}) -> bool {
  when STATE == .Pressed {
    KEY_TEST :: rl.IsKeyPressed
  } else when STATE == .Held {
    KEY_TEST :: rl.IsKeyDown
  } else when STATE == .Released {
    KEY_TEST :: rl.IsKeyReleased
  } else {
    #panic("Bad STATE")
  }
  if KEY_TEST(override_key) {
    return true
  }
  for ignore in ignore_keys {
    if key == ignore {
      return false
    }
  }
  return KEY_TEST(key)
}

ramped_input :: proc(key : rl.KeyboardKey, storage : ^f32) -> f32 {
  if is_key(.Held, key) {
    storage^ += 5 * delta_time
  } else {
    storage^ = 0
  }
  storage^ = clamp(storage^, 0, 1)
  return storage^
}

update :: proc() {
  // Update:
    FRAME_TIME_60FPS :: 0.016666666666666666
    delta_time = FRAME_TIME_60FPS
    animation_time += FRAME_TIME_60FPS
    when RECORDING_HELPERS {
      if any_key(.Held, debug_keys.hyper) {
        rl.SetTargetFPS(120)
        // delta_time *= 2
      } else if any_key(.Held, debug_keys.slow) {
        rl.SetTargetFPS(30)
        // delta_time *= 0.5
      } else if any_key(.Held, debug_keys.slower) {
        rl.SetTargetFPS(15)
        // delta_time *= 0.25
      } else {
        rl.SetTargetFPS(60)
      }
      if is_key(.Pressed, debug_keys.win_race) {
        player.checkpoints_left = 1
      }
      if is_key(.Pressed, debug_keys.export_ghosts) {
        trimmed_size :: proc(ptr : rawptr, size : i32) -> i32 {
          bytes := ([^]byte)(ptr)[:size]
          n := size
          for n > 0 && bytes[n-1] == 0 {
            n -= 1
          }
          return n
        }
        rec := &persistent.personal_bests[level_select.level_id][level_select.difficulty]
        storage_save("best", rec, trimmed_size(rec, size_of(Recording)))
        rec = &last_recordings[level_select.level_id][level_select.difficulty]
        storage_save("last", rec, trimmed_size(rec, size_of(Recording)))
      }
    }
    rl.UpdateMusicStream(sounds.music)

    switch mode {
      case .Level_Select:
        update_level_select(&level_select)

      case .Ship_Configure, .Keymap_Configure:

      case .Flight:
        if player.checkpoints_left > 0 {
          if !rl.IsWindowFocused() {
            player.input.paused = true
          }
          old_player_pos := player.pos
          ramped_input(persistent.keys.halt, &player.input.halt)
          ramped_input(persistent.keys.left, &player.input.turn_l)
          ramped_input(persistent.keys.right, &player.input.turn_r)
          ramped_input(persistent.keys.up, &player.input.turn_u)
          ramped_input(persistent.keys.down, &player.input.turn_d)
          ramped_input(persistent.keys.roll_left, &player.input.roll_ccw)
          ramped_input(persistent.keys.roll_right, &player.input.roll_cw)
          ramped_input(persistent.keys.thrust, &player.input.thrust)
          player.input.boost = is_key(.Pressed, persistent.keys.boost)
          if !player.input.paused {
            if is_key(.Released, persistent.keys.view_gimbal) {
              if player.input.view_gimbal_latched {
                player.input.view_gimbal_latched = false
              } else if player.input.view_gimbal < 0.95 {
                player.input.view_gimbal_latched = true
              }
            } else if is_key(.Held, persistent.keys.view_gimbal) || player.input.view_gimbal_latched {
              player.input.view_gimbal = min(1, player.input.view_gimbal + (10 * delta_time))
            } else {
              player.input.view_gimbal = max(0, player.input.view_gimbal - (30 * delta_time))
            }
            if is_key(.Pressed, persistent.keys.low_gear) {
              player.gear = .Low
            }
            if is_key(.Pressed, persistent.keys.mid_gear) {
              player.gear = .Mid
            }
            if is_key(.Pressed, persistent.keys.high_gear) {
              player.gear = .High
            }
          }
          if player.input.paused {
            if any_key(.Pressed, { .ESCAPE, persistent.keys.menu }) {
              rl.ResumeMusicStream(sounds.music)
              rl.PlaySound(sounds.ui_select)
              player.input.paused = false
            }
          } else {
            if any_key(.Pressed, { .ESCAPE, persistent.keys.menu }) {
              rl.PauseMusicStream(sounds.music)
              rl.PlaySound(sounds.ui_error)
              pause_menu_selection = 0
              player.input.paused = true
            }
            update_player(&player, delta_time)
            if player.ship_clock > 0 {
              delta_time := delta_time
              ghost.ship_clock = player.ship_clock - delta_time
              update_ghost(&ghost, &ghost_playback, delta_time)
            }

            if (!player.first_launch || player.launch_timer <= 0) && player.checkpoints_left > 0 && !player.input.paused {
              player.ship_clock += delta_time
            }

            {
              move_vec := player.pos - old_player_pos
              tests : [6]struct {
                dist : f32,
                ray : rl.Ray,
              }
              test_count := 1
              move_dist := linalg.length(move_vec)
              if move_dist > 0.05 {
                tests[0] = { move_dist, rl.Ray{ old_player_pos, move_vec / move_dist } }
              } else  {
                test_count = 6
                tests[0] = { 0.05, { old_player_pos, {  1,  0,  0 } } }
                tests[1] = { 0.05, { old_player_pos, { -1,  0,  0 } } }
                tests[2] = { 0.05, { old_player_pos, {  0,  1,  0 } } }
                tests[3] = { 0.05, { old_player_pos, {  0, -1,  0 } } }
                tests[4] = { 0.05, { old_player_pos, {  0,  0,  1 } } }
                tests[5] = { 0.05, { old_player_pos, {  0,  0, -1 } } }
              }

              for &cp in level.checkpoints {
                cp.highlight = false
              }
              for test in tests[:test_count] {
                if player.launch_timer <= 0 {
                  for part in level.parts {
                    if !ScriptGroup_no_collision[part.script_group] {
                      if hit := rl.GetRayCollisionMesh(test.ray, part.mesh, part.transform); hit.hit {
                        if hit.distance < test.dist {
                          player_collision(hit, part)
                        }
                      }
                    }
                  }
                }
                for &cp, cp_idx in level.checkpoints {
                  if cp.difficulty > level_select.difficulty || cp.collected {
                    continue
                  }
                  if hit := rl.GetRayCollisionSphere(test.ray, cp.pos, cp.size); hit.hit {
                    cp.highlight = true
                    if hit.distance < test.dist {
                      play_recording.cp_any_collect_times[player.checkpoints_count-player.checkpoints_left] = player.ship_clock
                      play_recording.cp_id_collect_times[cp_idx] = player.ship_clock
                      player.last_checkpoint_time = player.ship_clock
                      cp.collected = true
                      player.checkpoints_left -= 1
                      player.checkpoints_left_diff[cp.difficulty] -= 1
                      if player.checkpoints_left <= 0 {
                        start_victory()
                      }
                      rl.PlaySound(sounds.checkpoint)
                      player.checkpoint_animation = 5
                      player.checkpoint_ani_difficulty = cp.difficulty
                    }
                  }
                }
              }
            }
            if player.checkpoints_left > 0 {
              update_level(&level, delta_time)
            }
          }
        }
    }

  // Draw:
    rl.BeginDrawing()
    rl.ClearBackground({10, 5, 15, 0})
    set_ship_shader_color(persistent.ship_colors[persistent.ship_select])

    switch mode {
      case .Level_Select: //////////////////////////////////////////////////////////////////////////
        draw_level_select(&level_select)
      case .Ship_Configure: ////////////////////////////////////////////////////////////////////////
        update_and_draw_ship_configure()
      case .Keymap_Configure: //////////////////////////////////////////////////////////////////////
        update_and_draw_key_configure()
      case .Flight: ////////////////////////////////////////////////////////////////////////////////
        camera = rl.Camera3D {
          position = player.pos,
          target =   player.pos + player.dir_forward,
          up =       player.dir_up,
          fovy =     80,
          projection = .PERSPECTIVE,
        }
        no_dust := false
        if player.checkpoints_left <= 0 || player.input.paused {
          camera.position = player.pos + f32(2*math.sin(0.14*animation_time))*player.dir_right + f32(0.25 + 0.75*math.cos(0.09*animation_time))*player.dir_up + 4*player.dir_forward
          camera.target = player.pos
          camera.up = player.dir_up
        } else if is_key(.Held, persistent.keys.look_back) {
          camera.target = player.pos - player.dir_forward
          camera.fovy = 80
        }
        rl.BeginMode3D(camera)
          draw_world(no_dust)
        rl.EndMode3D()

        // HUD:
          if player.checkpoints_left <= 0 {
            update_and_draw_victory()
          } else {
            hud_scale := min(f32(rl.GetScreenWidth())/4, f32(rl.GetScreenHeight())/3)

            // Autopilot Overlay:
            if player.launch_timer > 0 {
              width := i32(min(10*player.launch_timer, 1) * 0.333 * hud_scale)
              rl.DrawRectangle(0, 0, rl.GetScreenWidth(), width, rl.RED)
              rl.DrawRectangle(0, rl.GetScreenHeight()-width, rl.GetScreenWidth(), width, rl.RED)
              rl.DrawRectangle(0, 0, width, rl.GetScreenHeight(), rl.RED)
              rl.DrawRectangle(rl.GetScreenWidth()-width, 0, width, rl.GetScreenHeight(), rl.RED)
              draw_text("AUTOPILOT ENGAGED", { f32(rl.GetScreenWidth())/2, f32(width)/2 }, 0.6*f32(width), rl.BLACK)
              draw_text("PLEASE STAND BY", { f32(rl.GetScreenWidth())/2, f32(rl.GetScreenHeight()) - f32(width)/2 }, 0.4*f32(width), rl.BLACK)
            }

            // Crash / Signal Lost:
            no_hud := false
            if player.launch_timer > 1.5 && !player.first_launch {
              no_hud = true
              rl.DrawRectangle(0, 0, rl.GetScreenWidth(), rl.GetScreenHeight(), rl.BLACK)
              rl.DrawText("-SIGNAL LOST-", (rl.GetScreenWidth()-rl.MeasureText("-SIGNAL LOST-", 80))/2, (rl.GetScreenHeight()-80)/2, 80, rl.WHITE)
            }
            if player.launch_timer > 1.9 && !player.first_launch {
              no_hud = true
              intensity := 10*(player.launch_timer-1.9)
              rl.SetShaderValue(static_shader, static_shader_intensity, &intensity, .FLOAT)
              time := f32(animation_time)
              rl.SetShaderValue(static_shader, static_shader_time, &time, .FLOAT)

              rl.BeginShaderMode(static_shader)
                rl.DrawRectangleRec(rect_screen(), rl.WHITE)
              rl.EndShaderMode()
            }

            // Checkpoint Flash:
            if player.checkpoint_animation > 0 {
              player.checkpoint_animation -= 10 * delta_time
              if int(player.checkpoint_animation) % 2 == 0 {
                color : rl.Color
                switch player.checkpoint_ani_difficulty {
                  case .Normal:
                    color = rl.GREEN
                  case .Advanced:
                    color = rl.YELLOW
                  case .Expert:
                    color = rl.RED
                }
                color.a = 150
                rl.DrawRectangle(0, 0, i32(1.2 * hud_scale), rl.GetScreenHeight(), color)
                rl.DrawRectangle(rl.GetScreenWidth()-i32(1.2 * hud_scale), 0, i32(1.2 * hud_scale), rl.GetScreenHeight(), color)
              }
            }

            if !no_hud {
              // Screen Center (Reticle)
                screen_center := V2{ f32(rl.GetScreenWidth()), f32(rl.GetScreenHeight()) } / 2
                rl.DrawCircleV(screen_center, 20, { 0, 0, 0, 25 })
                rl.DrawCircleV(screen_center, 2, rl.GRAY)
                rl.DrawLineEx(screen_center + {   0, -15 }, screen_center + {  0,      -15 - 10 }, 2, rl.GRAY)
                rl.DrawLineEx(screen_center + {   0,  15 }, screen_center + {  0,       15 + 10 }, 2, rl.GRAY)
                rl.DrawLineEx(screen_center + { -15,  -2 }, screen_center + { -15 - 10, -2      }, 1, rl.GRAY)
                rl.DrawLineEx(screen_center + { -15,   2 }, screen_center + { -15 - 10,  2      }, 1, rl.GRAY)
                rl.DrawLineEx(screen_center + {  15,  -2 }, screen_center + {  15 + 10, -2      }, 1, rl.GRAY)
                rl.DrawLineEx(screen_center + {  15,   2 }, screen_center + {  15 + 10,  2      }, 1, rl.GRAY)

              // Out of Bounds Static
                if radio_static > 0 {
                  intensity := f32(radio_static * radio_static)
                  rl.SetShaderValue(static_shader, static_shader_intensity, &intensity, .FLOAT)
                  time := f32(animation_time)
                  rl.SetShaderValue(static_shader, static_shader_time, &time, .FLOAT)

                  rl.BeginShaderMode(static_shader)
                    rl.DrawRectangleRec(rect_screen(), rl.WHITE)
                  rl.EndShaderMode()
                }

              // Minimap / Gimbal / Velocity Dir:
                // if persistent.finished_tutorial {
                  if !player.input.paused {
                    gimbal_corner_pos := V2{ 0.1*hud_scale, f32(rl.GetScreenHeight())-(0.1*hud_scale) }
                    gimbal_center_pos := V2{ f32(rl.GetScreenWidth()), f32(rl.GetScreenHeight()) }/2
                    t := player.input.view_gimbal * player.input.view_gimbal
                    draw_hud_gimbal(math.lerp(gimbal_corner_pos, gimbal_center_pos, t), math.lerp(0.8*hud_scale, 2.0*hud_scale, t), math.lerp(V2{ 0, 1 }, V2{ 0.5, 0.5 }, t), u8(math.lerp(f32(50), f32(150), t)))
                  }
                  draw_hud_gimbal :: proc(pos : V2, size : f32, pivot : V2, bg_alpha : u8) {
                    radius := size/2
                    center := pos - size*(pivot-0.5)

                    rl.DrawCircleV(center, 1.05*radius, { 0, 0, 0, bg_alpha })
                    rl.DrawCircleLinesV(center, radius, { 255, 255, 255, bg_alpha})

                    // Gimbal Axis Rings:
                      SEGMENTS :: 48
                      for axis in 0..<3 {
                        a : V3
                        for idx in 0..=SEGMENTS {
                          angle := f32(idx) * TAU/SEGMENTS 
                          b : V3
                          switch axis {
                            case 0:
                              b = { 0, math.cos(angle), math.sin(angle) }
                            case 1:
                              b = { math.cos(angle), 0, math.sin(angle) }
                            case 2:
                              b = { math.cos(angle), math.sin(angle), 0 }
                          }
                          b = world_dir_to_gimbal(player.rot, b)
                          if idx > 0 {
                            alpha := u8(math.remap_clamped((b.z+a.z)/2, 0.75, -0.75, 25, 255))
                            rl.DrawLineEx(gimbal_to_screen(a, center, radius), gimbal_to_screen(b, center, radius), 2, { 255, 255, 255, alpha })
                          }
                          a = b
                        }
                      }

                    // Gimbal Checkpoints:
                      for pass in 0..<2 {
                        draw_checkpoints:
                        for cp in level.checkpoints {
                          if cp.difficulty <= level_select.difficulty {
                            g := world_pos_to_gimbal(player.pos, player.rot, cp.pos)
                            if (g.z >= 0) != (pass == 1) {
                              continue draw_checkpoints
                            }

                            screen_pos := gimbal_to_screen(g, center, radius)
                            cp_size := size * math.remap_clamped(g.z, 0.75, -0.75, 0.04, 0.06)
                            fill_color : rl.Color
                            switch cp.difficulty {
                              case .Normal:
                                fill_color = rl.GREEN
                              case .Advanced:
                                fill_color = rl.YELLOW
                              case .Expert:
                                fill_color = rl.RED
                            }

                            // Distance Fade:
                            fill_color.a = u8(math.remap_clamped(linalg.length2(player.pos - cp.pos), 100*100, 3, 100, 255))
                            border_color := fill_color

                            // Near Side Fade:
                            fill_color.a = u8(math.remap_clamped(g.z, -0.1, 0.1, 0, f32(fill_color.a)))

                            // Collected:
                            if cp.collected {
                              fill_color /= 2
                              fill_color.a /= 4
                              border_color.a /= 4
                            }
                            if cp.ghost_collected {
                              border_color.rgb /= 8
                            }

                            rl.DrawCircleV(screen_pos, cp_size, fill_color)
                            rl.DrawCircleLinesEx(screen_pos, cp_size, size*0.005, border_color)
                          }
                        }
                        if ghost.visible {
                          g := world_pos_to_gimbal(player.pos, player.rot, ghost.pos)
                          if (g.z >= 0) != (pass == 1) {
                            screen_pos := gimbal_to_screen(g, center, radius)
                            ghost_size := size * math.remap_clamped(g.z, 0.75, -0.75, 0.01, 0.0175)
                            ghost_color := rl.ORANGE
                            ghost_color.a = u8(math.remap_clamped(linalg.length2(player.pos - ghost.pos), 100*100, 3, 100, 255))
                            rl.DrawCircleV(screen_pos, ghost_size, ghost_color)
                          }
                        }
                      }

                    // Velocity Arrow:
                    {
                      speed := linalg.length(player.vel)
                      forward := player.dir_forward
                      if speed > 0.1 {
                        forward = player.vel / speed
                      }
                      a_dir := linalg.normalize(-forward + 0.5*linalg.normalize(linalg.cross(forward, -player.dir_right)))
                      rot := linalg.quaternion_angle_axis(TAU / 3, forward)
                      b_dir := linalg.mul(rot, a_dir)
                      c_dir := linalg.mul(rot, b_dir)

                      tip := world_dir_to_gimbal(player.rot, forward)
                      back := -tip
                      a := world_dir_to_gimbal(player.rot, a_dir)
                      b := world_dir_to_gimbal(player.rot, b_dir)
                      c := world_dir_to_gimbal(player.rot, c_dir)

                      tip_screen := gimbal_to_screen(tip, center, 0.2*radius)
                      back_screen := gimbal_to_screen(back, center, 0.075*radius)
                      a_screen := gimbal_to_screen(a, center, 0.2*radius)
                      b_screen := gimbal_to_screen(b, center, 0.2*radius)
                      c_screen := gimbal_to_screen(c, center, 0.2*radius)

                      thickness := 0.01 * size
                      alpha := min(1, speed/50)
                      draw_line(tip_screen, a_screen, thickness, rl.YELLOW, rl.BLUE, tip.z, a.z, 7, alpha)
                      draw_line(tip_screen, b_screen, thickness, rl.YELLOW, rl.BLUE, tip.z, b.z, 7, alpha)
                      draw_line(tip_screen, c_screen, thickness, rl.YELLOW, rl.BLUE, tip.z, c.z, 7, alpha)
                      draw_line(back_screen, a_screen, thickness, rl.BLACK, rl.BLUE, back.z, a.z, 4, alpha)
                      draw_line(back_screen, b_screen, thickness, rl.BLACK, rl.BLUE, back.z, b.z, 4, alpha)
                      draw_line(back_screen, c_screen, thickness, rl.BLACK, rl.BLUE, back.z, c.z, 4, alpha)
                      draw_line :: proc(a, b : V2, thickness : f32, a_color, b_color : rl.Color, a_z, b_z : f32, segments : int, alpha : f32) {
                        for i in 0..<segments {
                          t0 := f32(i)     / f32(segments)
                          t1 := f32(i + 1) / f32(segments)
                          tm := (t0 + t1) * 0.5

                          a_t := linalg.lerp(a, b, t0)
                          b_t := linalg.lerp(a, b, t1)
                          color := rl.ColorLerp(
                            rl.ColorLerp(a_color, rl.BLACK, 0.5*a_z + 0.5),
                            rl.ColorLerp(b_color, rl.BLACK, 0.5*a_z + 0.5), tm)
                          color.a = u8(alpha * 255)
                          rl.DrawLineEx(a_t, b_t, thickness, color)
                        }
                      }
                    }

                    // Utils:
                      world_dir_to_gimbal :: proc(player_rot : Quat, dir : V3) -> V3 {
                        gimbal_dir := linalg.quaternion_mul_vector3(linalg.quaternion_inverse(player_rot), dir)
                        return { gimbal_dir.x, gimbal_dir.y, -gimbal_dir.z }
                      }

                      world_pos_to_gimbal :: proc(player_pos : V3, player_rot : Quat, world_pos : V3) -> V3 {
                        offset := world_pos - player_pos
                        dist := linalg.length(offset)
                        if dist < 0.001 {
                          return { 0, 0, -1 }
                        }
                        return world_dir_to_gimbal(player_rot, offset / dist)
                      }

                      gimbal_to_screen :: proc(gimbal_dir : V3, center : V2, radius : f32) -> V2 {
                        return center + radius*V2{ gimbal_dir.x, -gimbal_dir.y }
                      }
                  }
                // }

              top_left_hud_pos := V2{ 0.1*hud_scale, 0.1*hud_scale }

                // Checkpoints:
                  // if persistent.finished_tutorial || tutorial_step >= 1 {
                    top_left_hud_pos.y += draw_hud_checkpoints(top_left_hud_pos, hud_scale, { 0, 0 }).h + 0.025*hud_scale
                    draw_hud_checkpoints :: proc(pos : V2, scale : f32, pivot : V2) -> Rect {
                      size := V2{ scale, 0.333*scale }
                      box_rect := Rect{
                        pos = pos - pivot*size,
                        size = size,
                      }
                      rl.DrawRectangleRec(box_rect, { 0, 0, 0, 50 })
                      draw_text("CP.", box_rect.pos + 0.05*scale, 0.15*scale, rl.LIGHTGRAY, rl.BLACK, { 0, 0 })
                      slash_pos := rect_center(box_rect, { 0.95, 0.5 })
                      slash_pos.x -= draw_text(fmt.ctprint(player.checkpoints_count), slash_pos, 0.2198*scale, rl.GRAY, rl.BLACK, { 1, 0.5 }).w+0.02*scale
                      slash_pos.x -= draw_text("/", slash_pos, 0.2198*scale, rl.GRAY, rl.BLACK, { 1, 0.5 }).w+0.02*scale
                      draw_text(fmt.ctprint(player.checkpoints_count-player.checkpoints_left), slash_pos, 0.2198*scale, rl.WHITE, rl.BLACK, { 1, 0.5 })
                      diff_pos := box_rect.pos + { 0.1*scale, box_rect.h-0.06*scale }
                      for difficulty in Difficulty {
                        if difficulty <= level_select.difficulty {
                          draw_text(fmt.ctprint(player.checkpoints_left_diff[difficulty]), diff_pos, 0.085*scale, Difficulty_color[difficulty], rl.BLACK)
                          diff_pos.x += 0.1*scale
                        }
                      }
                      return box_rect
                    }
                  // }
                // Pace:
                  // if persistent.finished_tutorial {
                    draw_hud_pacing(top_left_hud_pos, hud_scale, { 0, 0 })
                    draw_hud_pacing :: proc(pos : V2, scale : f32, pivot : V2) -> Rect {
                      size := V2{ scale, 0.615*scale }
                      if level_select.rival == .Personal_Best {
                        size.y -= 0.115*scale
                      }
                      box_rect := Rect{
                        pos = pos - pivot*size,
                        size = size,
                      }
                      rl.DrawRectangleRec(box_rect, { 0, 0, 0, 50 })
                      draw_text("PACE", box_rect.pos + 0.05*scale, 0.15*scale, rl.LIGHTGRAY, rl.BLACK, { 0, 0 })
                      layout := rect_inset(box_rect, 0.05*scale)

                      rect_cut_top(&layout, 0.15*scale)

                      draw_timer(rect_center(rect_cut_top(&layout, 0.15*scale)), player.last_checkpoint_time, .Full, 0.15*scale, rl.WHITE, rl.BLACK, { 0.5, 0.5 })

                      line_rect : Rect
                      split_color : rl.Color
                      if level_select.rival != .Personal_Best {
                        rect_cut_top(&layout, 0.025*scale)
                        line_rect = rect_cut_top(&layout, 0.09*scale)
                        draw_text("RIVAL", rect_center(line_rect, { 0, 0.5 }), 0.09*scale, rl.GRAY, rl.BLACK, { 0, 0.5 })
                        draw_rival_pace: {
                          if player.checkpoints_left < player.checkpoints_count {
                            ghost_time := ghost_playback.cp_any_collect_times[player.checkpoints_count-player.checkpoints_left-1]
                            if ghost_time > 0 {
                              offset := player.last_checkpoint_time - ghost_time
                              if offset > 0 {
                                split_color = rl.Color{ 200, 100, 100, 255 }
                                draw_text("+", rect_center(line_rect, { 0.6, 0.5 }), 0.09*scale, split_color, rl.BLACK)
                              } else {
                                offset = -offset
                                split_color = rl.Color{ 100, 200, 100, 255 }
                                draw_text("-", rect_center(line_rect, { 0.6, 0.5 }), 0.09*scale, split_color, rl.BLACK)
                              }
                              draw_timer(rect_center(line_rect, { 1, 0.5 }), offset, .Minimal, 0.09*scale, split_color, rl.BLACK, { 1, 0.5 })
                              break draw_rival_pace
                            }
                          }
                          // No Time:
                          draw_text("---", rect_center(line_rect, { 0.6, 0.5 }), 0.09*scale, rl.DARKGRAY, rl.BLACK)
                        }
                      }

                      { // Personal Best
                        rect_cut_top(&layout, 0.025*scale)
                        line_rect = rect_cut_top(&layout, 0.09*scale)
                        draw_text("PB", rect_center(line_rect, { 0, 0.5 }), 0.09*scale, rl.GRAY, rl.BLACK, { 0, 0.5 })
                        draw_pb_pace: {
                          if player.checkpoints_left < player.checkpoints_count {
                            pb_time := persistent.personal_bests[level_select.level_id][level_select.difficulty].cp_any_collect_times[player.checkpoints_count-player.checkpoints_left-1]
                            if pb_time > 0 {
                              offset := player.last_checkpoint_time - pb_time
                              if offset > 0 {
                                split_color = rl.Color{ 200, 100, 100, 255 }
                                draw_text("+", rect_center(line_rect, { 0.6, 0.5 }), 0.09*scale, split_color, rl.BLACK)
                              } else {
                                offset = -offset
                                split_color = rl.Color{ 100, 200, 100, 255 }
                                draw_text("-", rect_center(line_rect, { 0.6, 0.5 }), 0.09*scale, split_color, rl.BLACK)
                              }
                              draw_timer(rect_center(line_rect, { 1, 0.5 }), offset, .Minimal, 0.09*scale, split_color, rl.BLACK, { 1, 0.5 })
                              break draw_pb_pace
                            }
                          }
                          // No Time:
                          draw_text("---", rect_center(line_rect, { 0.6, 0.5 }), 0.09*scale, rl.DARKGRAY, rl.BLACK)
                        }
                      }

                      return box_rect
                    }
                  // }

              top_right_hud_pos := V2{ f32(rl.GetScreenWidth()) - 0.1*hud_scale, 0.1*hud_scale }

                // Speed:
                  // if persistent.finished_tutorial || tutorial_step >= 3 {
                    top_right_hud_pos.y += draw_hud_speed(top_right_hud_pos, hud_scale, { 1, 0 }).h + 0.025*hud_scale
                    draw_hud_speed :: proc(pos : V2, scale : f32, pivot : V2) -> Rect {
                      size := V2{ scale, 0.333*scale }
                      box_rect := Rect{
                        pos = pos - pivot*size,
                        size = size,
                      }

                      bg_rect := box_rect
                      charge_rect := rect_cut_bottom(&bg_rect, 0.075*scale)
                      if player.boost_charge >= 1 && int(animation_time * 3) % 2 == 0 {
                        rl.DrawRectangleRec(bg_rect, { 30, 150, 255, 100 })
                      } else {
                        rl.DrawRectangleRec(bg_rect, { 0, 0, 0, 50 })
                      }
                      draw_text("KM/H", box_rect.pos + 0.05*scale, 0.125*scale, rl.LIGHTGRAY, rl.BLACK, { 0, 0 })

                      switch player.gear {
                        case .Low:
                          draw_text("[Alpha Drive]", box_rect.pos + { 0.05*scale, 0.175*scale } , 0.05*scale, rl.BEIGE, rl.BLACK, { 0, 0 })
                        case .Mid:
                          draw_text("[Beta Drive]", box_rect.pos + { 0.05*scale, 0.175*scale } , 0.05*scale, rl.GOLD, rl.BLACK, { 0, 0 })
                        case .High:
                          draw_text("[Gamma Drive]", box_rect.pos + { 0.05*scale, 0.175*scale } , 0.05*scale, rl.YELLOW, rl.BLACK, { 0, 0 })
                      }

                      player_speed := linalg.length(player.vel) + player.boost
                      draw_text(fmt.ctprint(min(9999, int(3.6 * player_speed))), rect_center(box_rect, { 1, 0.5 }) + { -0.05*scale, 0 }, 0.2*scale, rl.WHITE, rl.BLACK, { 1, 0.5 }, monospace = 0.65)

                      FULL_WIDTH :: 0.1
                      PAD_WIDTH :: 0.01
                      partial_cell_width := charge_rect.w - (FULL_WIDTH+PAD_WIDTH)*f32(player_ship.max_boosts-1)*scale
                      for idx in 0..<player_ship.max_boosts {
                        t := player.boost_charge-f32(idx)
                        cell_rect : Rect
                        if t >= 0 && (t < 1 || idx == player_ship.max_boosts-1) {
                          cell_rect = rect_cut_left(&charge_rect, partial_cell_width)
                        } else {
                          cell_rect = rect_cut_left(&charge_rect, FULL_WIDTH*scale)
                        }
                        t = clamp(t, 0, 1)
                        rect_cut_left(&charge_rect, PAD_WIDTH*scale)
                        rl.DrawRectangleRec(rect_cut_left(&cell_rect, t*cell_rect.w), { 30, 150, 255, 100 })
                        rl.DrawRectangleRec(cell_rect, { 0, 0, 0, 50 })
                      }

                      return box_rect
                    }
                  // }
                // Time:
                  // if persistent.finished_tutorial || tutorial_step >= 2 {
                    draw_hud_time(top_right_hud_pos, hud_scale, { 1, 0 })
                    draw_hud_time :: proc(pos : V2, scale : f32, pivot : V2) -> Rect {
                      size := V2{ scale, 0.665*scale }
                      if level_select.rival == .Personal_Best {
                        size.y -= 0.115*scale
                      }
                      box_rect := Rect{
                        pos = pos - pivot*size,
                        size = size,
                      }
                      rl.DrawRectangleRec(box_rect, { 0, 0, 0, 50 })
                      draw_text("TIME", box_rect.pos + 0.05*scale, 0.15*scale, rl.LIGHTGRAY, rl.BLACK, { 0, 0 })
                      layout := rect_inset(box_rect, 0.05*scale)

                      rect_cut_top(&layout, 0.15*scale)

                      draw_timer(rect_center(rect_cut_top(&layout, 0.2*scale)), player.ship_clock, .Full, 0.2*scale, rl.WHITE, rl.BLACK, { 0.5, 0.5 })

                      line_rect : Rect
                      if level_select.rival != .Personal_Best {
                        rect_cut_top(&layout, 0.025*scale)
                        line_rect = rect_cut_top(&layout, 0.09*scale)
                        draw_text("RIVAL", rect_center(line_rect, { 0, 0.5 }), 0.09*scale, rl.GRAY, rl.BLACK, { 0, 0.5 })
                        draw_timer(rect_center(line_rect, { 1, 0.5 }), ghost_playback.total_time, .Full, 0.09*scale, rl.DARKGRAY, rl.BLACK, { 1, 0.5 })
                      }

                      rect_cut_top(&layout, 0.025*scale)
                      line_rect = rect_cut_top(&layout, 0.09*scale)
                      draw_text("PB", rect_center(line_rect, { 0, 0.5 }), 0.09*scale, rl.GRAY, rl.BLACK, { 0, 0.5 })
                      if persistent.personal_bests[level_select.level_id][level_select.difficulty].total_time > 0 {
                        draw_timer(rect_center(line_rect, { 1, 0.5 }), persistent.personal_bests[level_select.level_id][level_select.difficulty].total_time, .Full, 0.09*scale, rl.DARKGRAY, rl.BLACK, { 1, 0.5 })
                      } else {
                        draw_text("---", rect_center(line_rect, { 0.6, 0.5 }), 0.09*scale, rl.DARKGRAY, rl.BLACK)
                      }

                      return box_rect
                    }
                  // }
            }

            // First Launch Countdown
              if player.first_launch && player.launch_timer > -2 {
                SIZE :: 300
                str : cstring
                color := rl.RED
                @(static)
                last_time : f32
                defer last_time = player.launch_timer
                switch {
                  case player.launch_timer > 3:
                    // nop
                  case player.launch_timer > 2:
                    if last_time > 3 {
                      rl.PlaySound(sounds.countdown)
                    }
                    str = "3"
                  case player.launch_timer > 1:
                    if last_time > 2 {
                      rl.PlaySound(sounds.countdown)
                    }
                    str = "2"
                  case player.launch_timer > 0:
                    if last_time > 1 {
                      rl.PlaySound(sounds.countdown)
                    }
                    str = "1"
                  case:
                    if last_time > 0 {
                      rl.PlaySound(sounds.countdown_go)
                    }
                    str = "GO!"
                    color = rl.GREEN
                }
                width := rl.MeasureText(str, SIZE)
                rl.DrawText(str, (rl.GetScreenWidth()-width)/2, (rl.GetScreenHeight()-SIZE)/2, SIZE, color)
              }

            // Pause:
              if player.input.paused {
                rect := rect_screen()
                option_height := f32(rect.h*0.075)
                rl.DrawRectangleRec(rect, { 0, 0, 0, 200 })
                draw_text("PAUSED", rect_center(rect, { 0.5, 0.2 }), 1.2*option_height)
                rect = rect_anchored(rect_center(rect, { 0.5, 0.667 }), { 700, rect.h*0.667 })

                if button("Continue", rect_cut_top(&rect, option_height), rl.WHITE, rl.YELLOW, menu_current = &pause_menu_selection, menu_index = 0) {
                  rl.ResumeMusicStream(sounds.music)
                  rl.PlaySound(sounds.ui_select)
                  player.input.paused = false
                }
                if button("Restart Level", rect_cut_top(&rect, option_height), rl.WHITE, rl.YELLOW, menu_current = &pause_menu_selection, menu_index = 1) {
                  rl.PlaySound(sounds.ui_select)
                  end_level(.Restart)
                  start_level()
                }
                if button("Exit Level", rect_cut_top(&rect, option_height), rl.WHITE, rl.YELLOW, menu_current = &pause_menu_selection, menu_index = 2) {
                  rl.PlaySound(sounds.ui_select)
                  end_level(.Exit)
                }
              }
          }
    }
    rl.DrawFPS(10, rl.GetScreenHeight()-30)
  rl.EndDrawing()

  free_all(context.temp_allocator)
}

parent_window_size_changed :: proc(w, h: int) {
  rl.SetWindowSize(c.int(w), c.int(h))
}

shutdown :: proc() {
  rl.CloseWindow()
}

should_run :: proc() -> bool {
  when ODIN_OS != .JS {
    if rl.WindowShouldClose() {
      run = false
    }
  }

  return run
}

draw_text :: proc(str : cstring, origin : V2, font_size : f32, color := rl.WHITE, shadow_color := rl.BLANK, pivot := V2{ 0.5, 0.5 }, shadow_offset := f32(-0.0667), monospace := f32(0)) -> (draw_rect : Rect) {
  good_size := f32(int(font_size))
  spacing := f32(0.075)*good_size
  shadow_offset := shadow_offset
  if shadow_offset < 0 {
    shadow_offset = f32(max(2, int(-shadow_offset * good_size)))
    spacing += shadow_offset
  }
  if monospace == 0 {
    size := rl.MeasureTextEx(rl.GetFontDefault(), str, good_size, spacing)
    pos := origin - size * pivot
    if shadow_color != rl.BLANK {
      rl.DrawTextEx(rl.GetFontDefault(), str, pos + shadow_offset, good_size, spacing, shadow_color)
    }
    rl.DrawTextEx(rl.GetFontDefault(), str, pos, good_size, spacing, color)
    return { pos = pos, size = size }
  } else {
    size := V2{ monospace*f32(good_size)*f32(len(str)), f32(good_size) }
    pos := origin - size * pivot
    for c in string(str) {
      draw_pos := pos
      draw_pos.x += ((monospace*f32(good_size)) - good_size*f32(rl.GetGlyphInfo(rl.GetFontDefault(), c).image.width)/10) / 2
      if shadow_color != rl.BLANK {
        rl.DrawTextCodepoint(rl.GetFontDefault(), c, draw_pos + shadow_offset, good_size, shadow_color)
      }
      rl.DrawTextCodepoint(rl.GetFontDefault(), c, draw_pos, good_size, color)
      pos.x += monospace * good_size
    }
    return { pos = pos, size = size }
  }
}

ray_rect :: proc(rect : Rect) -> rl.Rectangle {
  return transmute(rl.Rectangle)(rect)
}

draw_timer :: proc(origin : V2, timer : f32, display : enum { Full, Minimal }, font_size : f32, color : rl.Color, shadow_color : rl.Color, pivot : V2) {
  min_sec_str : cstring
  fract_str : cstring
  char_width := 0.6*font_size
  fract_scale := f32(0.667)
  size := V2{ 0, font_size }
  if timer >= 60 || display == .Full {
    min_sec_str = fmt.ctprintf("%02d:%02d", int(timer / 60), int(timer)%60)
    if display == .Full {
      size.x = 5*char_width + 3*char_width*fract_scale
    } else {
      size.x = 5*char_width
    }
  } else {
    min_sec_str = fmt.ctprintf("%02d", int(timer)%60)
    size.x = 2*char_width + 3*char_width*fract_scale
  }
  fract_str = fmt.ctprintf("%03d", (int(timer*1000)%1000))
  shadow_offset := f32(int(0.0667*font_size))
  char_pos := origin - size*pivot
  char_pos.x += draw_text(min_sec_str, char_pos, font_size, color, shadow_color, { 0, 0 }, shadow_offset, monospace = 0.6).w
  if timer < 60 || display == .Full {
    char_pos.x += 0.05*font_size
    char_pos.y += (1-fract_scale) * 0.8 * font_size
    char_pos.x += draw_text(fract_str, char_pos, fract_scale*font_size, color, shadow_color, { 0, 0 }, shadow_offset, monospace = 0.6).w
  }
}

set_ship_shader_color :: proc(color : rl.Color) {
  ship_color : [4]f32
  ship_color.r = f32(color.r) / 255
  ship_color.g = f32(color.g) / 255
  ship_color.b = f32(color.b) / 255
  ship_color.a = f32(color.a) / 255
  rl.SetShaderValue(player_ship_shader, player_ship_shader_color, &ship_color[0], .VEC4)
}
