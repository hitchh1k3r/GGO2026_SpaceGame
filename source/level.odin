package game

import "core:math"
import "core:math/linalg"
import "core:math/rand"
import "core:mem"
import "core:fmt"
import "core:encoding/json"
import "core:strings"

import rl "vendor:raylib"
import "vendor:raylib/rlgl"

MAX_LEVEL_MESHES :: 256

tutorial_step : int

// NOTE changing this will break all recordings:
MAX_CHECKPOINTS :: 48

LevelID :: enum {
  // Tutorial,
  Space_Station,
  Planetary_Ring,
}

rival_recordings : [LevelID][Difficulty][3]Recording
init_rivals :: proc() {
  load_rival :: proc(level : LevelID, difficulty : Difficulty, rival : RivalID, data : []u8) {
    mem.copy(&rival_recordings[level][difficulty][int(rival)], raw_data(data), len(data))
  }
  load_rival(.Space_Station, .Normal, .Basic, #load("../rivals/spacestation_normal_basic.sav"))
  load_rival(.Space_Station, .Normal, .Upgraded, #load("../rivals/spacestation_normal_upgraded.sav"))
  load_rival(.Space_Station, .Normal, .Challenge, #load("../rivals/spacestation_normal_challenge.sav"))
  load_rival(.Space_Station, .Advanced, .Basic, #load("../rivals/spacestation_advanced_basic.sav"))
  load_rival(.Space_Station, .Advanced, .Upgraded, #load("../rivals/spacestation_advanced_upgraded.sav"))
  load_rival(.Space_Station, .Advanced, .Challenge, #load("../rivals/spacestation_advanced_challenge.sav"))
  load_rival(.Space_Station, .Expert, .Basic, #load("../rivals/spacestation_expert_basic.sav"))
  load_rival(.Space_Station, .Expert, .Upgraded, #load("../rivals/spacestation_expert_upgraded.sav"))
  load_rival(.Space_Station, .Expert, .Challenge, #load("../rivals/spacestation_expert_challenge.sav"))
  load_rival(.Planetary_Ring, .Normal, .Basic, #load("../rivals/planetaryring_normal_basic.sav"))
  load_rival(.Planetary_Ring, .Normal, .Upgraded, #load("../rivals/planetaryring_normal_upgraded.sav"))
  load_rival(.Planetary_Ring, .Normal, .Challenge, #load("../rivals/planetaryring_normal_challenge.sav"))
  load_rival(.Planetary_Ring, .Advanced, .Basic, #load("../rivals/planetaryring_advanced_basic.sav"))
  load_rival(.Planetary_Ring, .Advanced, .Upgraded, #load("../rivals/planetaryring_advanced_upgraded.sav"))
  load_rival(.Planetary_Ring, .Advanced, .Challenge, #load("../rivals/planetaryring_advanced_challenge.sav"))
  load_rival(.Planetary_Ring, .Expert, .Basic, #load("../rivals/planetaryring_expert_basic.sav"))
  load_rival(.Planetary_Ring, .Expert, .Upgraded, #load("../rivals/planetaryring_expert_upgraded.sav"))
  load_rival(.Planetary_Ring, .Expert, .Challenge, #load("../rivals/planetaryring_expert_challenge.sav"))
}

Level :: struct {
  sim_time : f32,
  model : rl.Model,
  parts : [dynamic; MAX_LEVEL_MESHES]LevelPart,
  checkpoints : [dynamic; MAX_CHECKPOINTS]Checkpoint,
  camera : struct {
    pos : V3,
    forward : V3,
    up : V3,
  },
  spawns : [Difficulty][dynamic; 16]SpawnPoint,
}
ghost : Player

SpawnPoint :: struct {
  pos : V3,
  rot : Quat,
}

LevelPart :: struct {
  script_group : ScriptGroup,
  mesh : rl.Mesh,
  transform : rl.Matrix,
}

Checkpoint :: struct {
  collected : bool,
  ghost_collected : bool,
  highlight : bool,
  pos : V3,

  script_group : ScriptGroup,
  difficulty : Difficulty,
  base_pos : V3,
  size : f32,
}

Difficulty :: enum {
  Normal,
  Advanced,
  Expert,
}
@(rodata)
Difficulty_color := [Difficulty]rl.Color {
  .Normal = rl.GREEN,
  .Advanced = rl.YELLOW,
  .Expert = rl.RED,
}

load_level :: proc(level : ^Level, file_name : string) {
  level^ = {}
  if data, ok := read_entire_file(file_name, context.temp_allocator); ok {
    json_len := int(((^u32)(&data[12]))^)
    if 20 + json_len <= len(data) {
      if jobj, err := json.parse(data[20:20 + json_len]); err == nil {
        level.model = rl.LoadModel(strings.unsafe_string_to_cstring(file_name))
        for i in 0..<level.model.meshCount {
          append(&level.parts, LevelPart{
            script_group = .Default,
            mesh = level.model.meshes[i],
            transform = rl.Matrix(1),
          })
        }
        for jnode in jobj.(json.Object)["nodes"].(json.Array) {
          jname, jname_ok := jnode.(json.Object)["name"]
          jextras, jextras_ok := jnode.(json.Object)["extras"]
          jmesh, jmesh_ok := jnode.(json.Object)["mesh"]
          jtranslation, jtranslation_ok := jnode.(json.Object)["translation"]
          jrotation, jrotation_ok := jnode.(json.Object)["rotation"]
          jscale, jscale_ok := jnode.(json.Object)["scale"]
          _, jcamera_ok := jnode.(json.Object)["camera"]

          jscript_group    : json.Value
          jscript_group_ok : bool
          if jextras_ok {
            jscript_group, jscript_group_ok = jextras.(json.Object)["script_group"]
          }

          if jname_ok {
            if jcamera_ok {
              if jname.(json.String) == "Level Camera" {
                translate : V3
                if jtranslation_ok {
                  translate.x = f32(jtranslation.(json.Array)[0].(json.Float))
                  translate.y = f32(jtranslation.(json.Array)[1].(json.Float))
                  translate.z = f32(jtranslation.(json.Array)[2].(json.Float))
                }
                rotation : Quat
                if jrotation_ok {
                  rotation.x = f32(jrotation.(json.Array)[0].(json.Float))
                  rotation.y = f32(jrotation.(json.Array)[1].(json.Float))
                  rotation.z = f32(jrotation.(json.Array)[2].(json.Float))
                  rotation.w = f32(jrotation.(json.Array)[3].(json.Float))
                }
                level.camera = { translate, linalg.mul(rotation, V3{ 0, 0, -1 }), linalg.mul(rotation, V3{ 0, 1, 0 }) }
              }
            } else if jtranslation_ok && strings.starts_with(jname.(json.String), "CP.") {
              pos := V3{
                f32(jtranslation.(json.Array)[0].(json.Float)),
                f32(jtranslation.(json.Array)[1].(json.Float)),
                f32(jtranslation.(json.Array)[2].(json.Float)),
              }

              scale := f32(1)
              if jscale_ok {
                scale = f32(jscale.(json.Array)[0].(json.Float))
              }

              script_group := ScriptGroup.Default
              if jscript_group_ok {
                script_group = ScriptGroup(u8(jscript_group.(json.Float)))
              }

              difficulty : Difficulty
              if strings.starts_with(jname.(json.String), "CP.EASY") {
                  difficulty = .Normal
              } else if strings.starts_with(jname.(json.String), "CP.MED") {
                  difficulty = .Advanced
              } else if strings.starts_with(jname.(json.String), "CP.HARD") {
                  difficulty = .Expert
              } else {
                fmt.println("Bad CP difficulty:", jname.(json.String))
                panic("Bad CP difficulty")
              }

              append(&level.checkpoints, Checkpoint{
                collected = false,
                pos = pos,
                size = scale,

                base_pos = pos,
                difficulty = difficulty,
                script_group = script_group,
              })
            } else if jtranslation_ok && strings.starts_with(jname.(json.String), "S.") {
              pos := V3{
                f32(jtranslation.(json.Array)[0].(json.Float)),
                f32(jtranslation.(json.Array)[1].(json.Float)),
                f32(jtranslation.(json.Array)[2].(json.Float)),
              }

              rotation : Quat
              if jrotation_ok {
                rotation.x = f32(jrotation.(json.Array)[0].(json.Float))
                rotation.y = f32(jrotation.(json.Array)[1].(json.Float))
                rotation.z = f32(jrotation.(json.Array)[2].(json.Float))
                rotation.w = f32(jrotation.(json.Array)[3].(json.Float))
              }

              difficulty : Difficulty
              if strings.starts_with(jname.(json.String), "S.EASY") {
                  difficulty = .Normal
              } else if strings.starts_with(jname.(json.String), "S.MED") {
                  difficulty = .Advanced
              } else if strings.starts_with(jname.(json.String), "S.HARD") {
                  difficulty = .Expert
              } else {
                fmt.println("Bad CP difficulty:", jname.(json.String))
                panic("Bad CP difficulty")
              }

              append(&level.spawns[difficulty], SpawnPoint{ pos, rotation })
            }
          }
          if jmesh_ok {
            if jscript_group_ok {
              level.parts[int(jmesh.(json.Float))].script_group = ScriptGroup(u8(jscript_group.(json.Float)))
            }
          }

        }
      }
    }
  }
}

unload_level :: proc(level : ^Level) {
  rl.UnloadModel(level.model)
  level^ = {}
}

ScriptGroup :: enum {
  Default =            0,

  SS_Top_Magnets =    10,
  SS_Bottom_Magnets = 11,
  SS_Top_Ring =       12,
  SS_Bottom_Ring =    13,
  SS_Planet =         14,
  SS_Planet_Clouds =  15,
  SS_Planet_Outline = 16,

  PR_Planet =         30,
  PR_Rocks_A =        31,
  PR_Booster =        32,
  PR_Spin_0 =         33,
  PR_Spin_1 =         34,
  PR_Spin_2 =         35,
  PR_Spin_3 =         36,
  PR_Spin_4 =         37,
  PR_Spin_5 =         38,
  PR_Spin_6 =         39,
  PR_Spin_7 =         40,
  PR_Spin_8 =         41,
  PR_Spin_9 =         42,
  PR_Spin_10 =        43,
  PR_Spin_11 =        44,
  PR_Spin_12 =        45,
  PR_Spin_13 =        46,
  PR_Spin_14 =        47,
  PR_RingDust =       48,
}
@(rodata)
ScriptGroup_no_collision := #sparse [ScriptGroup]bool {
  .Default =           false,
  .SS_Top_Magnets =    false,
  .SS_Bottom_Magnets = false,
  .SS_Top_Ring =       false,
  .SS_Bottom_Ring =    false,
  .SS_Planet =         true,
  .SS_Planet_Clouds =  true,
  .SS_Planet_Outline = true,
  .PR_Planet =         false,
  .PR_Rocks_A =        false,
  .PR_Booster =        false,
  .PR_Spin_0 =         false,
  .PR_Spin_1 =         false,
  .PR_Spin_2 =         false,
  .PR_Spin_3 =         false,
  .PR_Spin_4 =         false,
  .PR_Spin_5 =         false,
  .PR_Spin_6 =         false,
  .PR_Spin_7 =         false,
  .PR_Spin_8 =         false,
  .PR_Spin_9 =         false,
  .PR_Spin_10 =        false,
  .PR_Spin_11 =        false,
  .PR_Spin_12 =        false,
  .PR_Spin_13 =        false,
  .PR_Spin_14 =        false,
  .PR_RingDust =       true,
}
MAX_SKYBOX_PASSES :: 3
@(rodata)
ScriptGroup_skybox := #sparse [ScriptGroup]int {
  .Default =           0,
  .SS_Top_Magnets =    0,
  .SS_Bottom_Magnets = 0,
  .SS_Top_Ring =       0,
  .SS_Bottom_Ring =    0,
  .SS_Planet =         2,
  .SS_Planet_Clouds =  3,
  .SS_Planet_Outline = 1,
  .PR_Planet =         0,
  .PR_Rocks_A =        0,
  .PR_Booster =        0,
  .PR_Spin_0 =         0,
  .PR_Spin_1 =         0,
  .PR_Spin_2 =         0,
  .PR_Spin_3 =         0,
  .PR_Spin_4 =         0,
  .PR_Spin_5 =         0,
  .PR_Spin_6 =         0,
  .PR_Spin_7 =         0,
  .PR_Spin_8 =         0,
  .PR_Spin_9 =         0,
  .PR_Spin_10 =        0,
  .PR_Spin_11 =        0,
  .PR_Spin_12 =        0,
  .PR_Spin_13 =        0,
  .PR_Spin_14 =        0,
  .PR_RingDust =       0,
}

player_collision :: proc(hit : rl.RayCollision, part : LevelPart) {
  #partial switch part.script_group {
    case:
      rl.PlaySound(sounds.explosion)
      launch_player()

    case .PR_Booster:
      if player.boost < 275 {
        rl.PlaySound(sounds.boost)
        player.boost = 300
      }
  }
}

update_level :: proc(level : ^Level, delta_time : f32) {
  level.sim_time += delta_time
  if level.sim_time > 100*360 {
    level.sim_time -= 100*360
  }

  quat_y_3deg_cw :=  linalg.quaternion_from_euler_angle_y_f32(RAD_PER_DEG *  3 * level.sim_time)
  quat_y_3deg_ccw := linalg.quaternion_from_euler_angle_y_f32(RAD_PER_DEG * -3 * level.sim_time)
  quat_y_9deg_cw :=  linalg.quaternion_from_euler_angle_y_f32(RAD_PER_DEG *  9 * level.sim_time)
  quat_y_9deg_ccw := linalg.quaternion_from_euler_angle_y_f32(RAD_PER_DEG * -9 * level.sim_time)
  offset_circle_1deg_cw := v2_angle(RAD_PER_DEG * level.sim_time)
  offset_circle_2deg_cw := v2_angle(RAD_PER_DEG * 2 * level.sim_time)
  rock_group_a_offset : V3 = 150*{ offset_circle_2deg_cw.x, 0, offset_circle_2deg_cw.y } + 50*{ 0, offset_circle_1deg_cw.y, 0 }

  // Checkpoints:
  for &cp in level.checkpoints {
    switch cp.script_group {

      case .Default: ///////////////////////////////////////////////////////////////////////////////
        cp.pos = cp.base_pos

      // Space Station /////////////////////////////////////////////////////////////////////////////

        case .SS_Planet, .SS_Planet_Clouds, .SS_Planet_Outline:
          cp.pos = cp.base_pos

        case .SS_Top_Magnets:
          cp.pos = linalg.mul(quat_y_3deg_cw, cp.base_pos)

        case .SS_Bottom_Magnets:
          cp.pos = linalg.mul(quat_y_3deg_ccw, cp.base_pos)

        case .SS_Top_Ring:
          cp.pos = linalg.mul(quat_y_9deg_cw, cp.base_pos)

        case .SS_Bottom_Ring:
          cp.pos = linalg.mul(quat_y_9deg_ccw, cp.base_pos)

      // Planetary Ring ////////////////////////////////////////////////////////////////////////////

        case .PR_Planet, .PR_Booster, .PR_RingDust:
          cp.pos = cp.base_pos

        case .PR_Rocks_A:
          cp.pos = cp.base_pos + rock_group_a_offset

        case .PR_Spin_0:
          cp.pos = linalg.mul(linalg.quaternion_from_euler_angle_y_f32(RAD_PER_DEG * 0.04 * level.sim_time), cp.base_pos)

        case .PR_Spin_1:
          cp.pos = linalg.mul(linalg.quaternion_from_euler_angle_y_f32(RAD_PER_DEG * 0.08 * level.sim_time), cp.base_pos)

        case .PR_Spin_2:
          cp.pos = linalg.mul(linalg.quaternion_from_euler_angle_y_f32(RAD_PER_DEG * 0.12 * level.sim_time), cp.base_pos)

        case .PR_Spin_3:
          cp.pos = linalg.mul(linalg.quaternion_from_euler_angle_y_f32(RAD_PER_DEG * 0.16 * level.sim_time), cp.base_pos)

        case .PR_Spin_4:
          cp.pos = linalg.mul(linalg.quaternion_from_euler_angle_y_f32(RAD_PER_DEG * 0.20 * level.sim_time), cp.base_pos)

        case .PR_Spin_5:
          cp.pos = linalg.mul(linalg.quaternion_from_euler_angle_y_f32(RAD_PER_DEG * 0.24 * level.sim_time), cp.base_pos)

        case .PR_Spin_6:
          cp.pos = linalg.mul(linalg.quaternion_from_euler_angle_y_f32(RAD_PER_DEG * 0.28 * level.sim_time), cp.base_pos)

        case .PR_Spin_7:
          cp.pos = linalg.mul(linalg.quaternion_from_euler_angle_y_f32(RAD_PER_DEG * 0.32 * level.sim_time), cp.base_pos)

        case .PR_Spin_8:
          cp.pos = linalg.mul(linalg.quaternion_from_euler_angle_y_f32(RAD_PER_DEG * 0.36 * level.sim_time), cp.base_pos)

        case .PR_Spin_9:
          cp.pos = linalg.mul(linalg.quaternion_from_euler_angle_y_f32(RAD_PER_DEG * 0.40 * level.sim_time), cp.base_pos)

        case .PR_Spin_10:
          cp.pos = linalg.mul(linalg.quaternion_from_euler_angle_y_f32(RAD_PER_DEG * 0.44 * level.sim_time), cp.base_pos)

        case .PR_Spin_11:
          cp.pos = linalg.mul(linalg.quaternion_from_euler_angle_y_f32(RAD_PER_DEG * 0.48 * level.sim_time), cp.base_pos)

        case .PR_Spin_12:
          cp.pos = linalg.mul(linalg.quaternion_from_euler_angle_y_f32(RAD_PER_DEG * 0.52 * level.sim_time), cp.base_pos)

        case .PR_Spin_13:
          cp.pos = linalg.mul(linalg.quaternion_from_euler_angle_y_f32(RAD_PER_DEG * 0.56 * level.sim_time), cp.base_pos)

        case .PR_Spin_14:
          cp.pos = linalg.mul(linalg.quaternion_from_euler_angle_y_f32(RAD_PER_DEG * 0.60 * level.sim_time), cp.base_pos)

    }
  }

  // Objects:
  for &part in level.parts {
    switch part.script_group {

      case .Default: ///////////////////////////////////////////////////////////////////////////////
        // nop

      // Space Station /////////////////////////////////////////////////////////////////////////////

        case .SS_Top_Magnets:
          part.transform = rl.Matrix(linalg.matrix4_from_quaternion(quat_y_3deg_cw))

        case .SS_Bottom_Magnets:
          part.transform = rl.Matrix(linalg.matrix4_from_quaternion(quat_y_3deg_ccw))

        case .SS_Top_Ring:
          part.transform = rl.Matrix(linalg.matrix4_from_quaternion(quat_y_9deg_cw))

        case .SS_Bottom_Ring:
          part.transform = rl.Matrix(linalg.matrix4_from_quaternion(quat_y_9deg_ccw))

        case .SS_Planet_Outline, .SS_Planet, .SS_Planet_Clouds:
          transform := linalg.matrix4_translate(camera.position + V3{ 0, -950, 300 })
          part.transform = rl.Matrix(transform)

      // Planetary Ring ////////////////////////////////////////////////////////////////////////////

        case .PR_Booster, .PR_RingDust:
          // nop

        case .PR_Planet:
          part.transform = rl.Matrix(linalg.matrix4_from_quaternion(quat_y_9deg_ccw))

        case .PR_Rocks_A:
          part.transform = rl.Matrix(linalg.matrix4_translate(rock_group_a_offset))

        case .PR_Spin_0:
          part.transform = rl.Matrix(linalg.matrix4_from_quaternion(linalg.quaternion_from_euler_angle_y_f32(RAD_PER_DEG * 0.04 * level.sim_time)))

        case .PR_Spin_1:
          part.transform = rl.Matrix(linalg.matrix4_from_quaternion(linalg.quaternion_from_euler_angle_y_f32(RAD_PER_DEG * 0.08 * level.sim_time)))

        case .PR_Spin_2:
          part.transform = rl.Matrix(linalg.matrix4_from_quaternion(linalg.quaternion_from_euler_angle_y_f32(RAD_PER_DEG * 0.12 * level.sim_time)))

        case .PR_Spin_3:
          part.transform = rl.Matrix(linalg.matrix4_from_quaternion(linalg.quaternion_from_euler_angle_y_f32(RAD_PER_DEG * 0.16 * level.sim_time)))

        case .PR_Spin_4:
          part.transform = rl.Matrix(linalg.matrix4_from_quaternion(linalg.quaternion_from_euler_angle_y_f32(RAD_PER_DEG * 0.20 * level.sim_time)))

        case .PR_Spin_5:
          part.transform = rl.Matrix(linalg.matrix4_from_quaternion(linalg.quaternion_from_euler_angle_y_f32(RAD_PER_DEG * 0.24 * level.sim_time)))

        case .PR_Spin_6:
          part.transform = rl.Matrix(linalg.matrix4_from_quaternion(linalg.quaternion_from_euler_angle_y_f32(RAD_PER_DEG * 0.28 * level.sim_time)))

        case .PR_Spin_7:
          part.transform = rl.Matrix(linalg.matrix4_from_quaternion(linalg.quaternion_from_euler_angle_y_f32(RAD_PER_DEG * 0.32 * level.sim_time)))

        case .PR_Spin_8:
          part.transform = rl.Matrix(linalg.matrix4_from_quaternion(linalg.quaternion_from_euler_angle_y_f32(RAD_PER_DEG * 0.36 * level.sim_time)))

        case .PR_Spin_9:
          part.transform = rl.Matrix(linalg.matrix4_from_quaternion(linalg.quaternion_from_euler_angle_y_f32(RAD_PER_DEG * 0.40 * level.sim_time)))

        case .PR_Spin_10:
          part.transform = rl.Matrix(linalg.matrix4_from_quaternion(linalg.quaternion_from_euler_angle_y_f32(RAD_PER_DEG * 0.44 * level.sim_time)))

        case .PR_Spin_11:
          part.transform = rl.Matrix(linalg.matrix4_from_quaternion(linalg.quaternion_from_euler_angle_y_f32(RAD_PER_DEG * 0.48 * level.sim_time)))

        case .PR_Spin_12:
          part.transform = rl.Matrix(linalg.matrix4_from_quaternion(linalg.quaternion_from_euler_angle_y_f32(RAD_PER_DEG * 0.52 * level.sim_time)))

        case .PR_Spin_13:
          part.transform = rl.Matrix(linalg.matrix4_from_quaternion(linalg.quaternion_from_euler_angle_y_f32(RAD_PER_DEG * 0.56 * level.sim_time)))

        case .PR_Spin_14:
          part.transform = rl.Matrix(linalg.matrix4_from_quaternion(linalg.quaternion_from_euler_angle_y_f32(RAD_PER_DEG * 0.60 * level.sim_time)))
    }
  }

  // Level Specific:
  player_out_of_bounds := f32(0)
  switch level_select.level_id {

    /*
    case .Tutorial: ///////////////////////////////////////////////////////////////////////////
      fmt.println(player.pos)
      if player.pos.x <=  61.0 && player.pos.x >=   34.0 &&
         player.pos.y >=  -15.0 && player.pos.y <=   2.0 &&
         player.pos.z >=   10.0 && player.pos.z <=   14.0
      {
        tutorial_step = 0
      }
      if player.pos.x <=   34.0 && player.pos.x >=  -34.0 &&
         player.pos.y >=  -30.0 && player.pos.y <=   57.0 &&
         player.pos.z >=   5.0 && player.pos.z <=   26.0
      {
        tutorial_step = 1
      }
      if player.pos.x <=   14.0 && player.pos.x >=  -11.5 &&
         player.pos.y >=  -26.0 && player.pos.y <=   29.0 &&
         player.pos.z >=   26.0 && player.pos.z <=   47.5
      {
        tutorial_step = 2
      }
      if player.pos.x <=   49.5 && player.pos.x >=  -49.5 &&
         player.pos.y >=   46.0 && player.pos.y <=  172.0 &&
         player.pos.z >=   29.5 && player.pos.z <=  82.5
      {
        tutorial_step = 3
      }
      player_out_of_bounds = 0
      radio_static = 0
      */

    case .Space_Station: ///////////////////////////////////////////////////////////////////////////
      MAX_PLAYER_DIST :: 500
      player_out_of_bounds = linalg.length2(player.pos) / (MAX_PLAYER_DIST*MAX_PLAYER_DIST)
      radio_static = clamp(2 * (player_out_of_bounds-0.5), 0, 1)

    case .Planetary_Ring: //////////////////////////////////////////////////////////////////////////
      INNER_RADIUS :: 2300
      OUTER_RADIUS :: 2900
      MAX_VERT :: 85

      radial_dist := linalg.length(player.pos.xz)

      player_out_of_bounds = max(abs(player.pos.y) / (MAX_VERT),
                                 abs((OUTER_RADIUS+INNER_RADIUS)/2 - radial_dist) / ((OUTER_RADIUS-INNER_RADIUS)/2))
      player_out_of_bounds *= player_out_of_bounds

      radio_static = clamp(1.333 * (player_out_of_bounds-0.25), 0, 1)
  }

  if player_out_of_bounds > 1 {
    rl.PlaySound(sounds.disconnect)
    launch_player()
  }
}

draw_world :: proc(no_dust := false) {
  right, up := camera_basis(camera)
  rl.SetShaderValue(checkpoint_shader, checkpoint_shader_viewpos, &camera.position, .VEC3)
  rl.SetShaderValue(booster_shader, booster_shader_viewpos, &camera.position, .VEC3)
  rl.SetShaderValue(ring_dust_shader, ring_dust_shader_viewpos, &camera.position, .VEC3)
  time := f32(animation_time)
  rl.SetShaderValue(checkpoint_shader, checkpoint_shader_time, &time, .FLOAT)
  rl.SetShaderValue(booster_shader, booster_shader_time, &time, .FLOAT)
  rl.SetShaderValue(ring_planet_shader, ring_planet_shader_time, &time, .FLOAT)
  rl.SetShaderValue(water_planet_shader, water_planet_shader_time, &time, .FLOAT)
  rl.SetShaderValue(planet_clouds_shader, planet_clouds_shader_time, &time, .FLOAT)
  rl.SetShaderValue(ring_dust_shader, ring_dust_shader_time, &time, .FLOAT)
  // Skybox:
    rlgl.DrawRenderBatchActive()
    rlgl.DisableDepthMask()
    rlgl.DisableDepthTest()
      // stars:
      rl.BeginShaderMode(particle_shader)
      rlgl.SetTexture(0)
      rlgl.Begin(rlgl.QUADS)
      gen := rand.pcg_random_generator()
      rand.reset_u64(42, gen)
      for _ in 0..<1000 {
        quad(camera.position + 750*rand_unit_sphere(gen), rand.float32_range(2, 3.5, gen), rl.WHITE, right, up, .Circle)
        // rl.DrawCubeV(camera.position + 750*rand_unit_sphere(gen), 4, rl.WHITE)
      }
      rlgl.End()
      rl.EndShaderMode()
      rlgl.DrawRenderBatchActive()

      // skybox:
      sky_passes : [MAX_LEVEL_MESHES][dynamic]int
      for idx in 0..<MAX_LEVEL_MESHES {
        sky_passes[idx] = make([dynamic]int, 0, MAX_LEVEL_MESHES, context.temp_allocator)
      }
      for part, part_idx in level.parts {
        if ScriptGroup_skybox[part.script_group] > 0 {
          append(&sky_passes[ScriptGroup_skybox[part.script_group]-1], part_idx)
        }
      }
      for pass in sky_passes {
        if len(pass) > 0 {
          for part_idx in pass {
            if level.parts[part_idx].script_group == .SS_Planet {
              rl.DrawMesh(level.parts[part_idx].mesh, water_planet_material, level.parts[part_idx].transform)
            } else if level.parts[part_idx].script_group == .SS_Planet_Clouds {
              rl.DrawMesh(level.parts[part_idx].mesh, planet_clouds_material, level.parts[part_idx].transform)
            } else {
              rl.DrawMesh(level.parts[part_idx].mesh, material, level.parts[part_idx].transform)
            }
          }
          rlgl.DrawRenderBatchActive()
        }
      }
    rlgl.DrawRenderBatchActive()
    rlgl.EnableDepthMask()
    rlgl.EnableDepthTest()

  // Opaque:
    when RECORDING_HELPERS {
      /*
      projected_player := new(Player, context.temp_allocator)
      projected_player^ = player
      projected_player.tail = nil
      projected_player.input.turn_u = 0
      projected_player.input.turn_d = 0
      projected_player.input.turn_l = 0
      projected_player.input.turn_r = 0
      projected_player.input.roll_ccw = 0
      projected_player.input.roll_cw = 0
      projected_player.input.halt = 0
      // a := projected_player.pos
      for _ in 0..<20 {
        update_player(projected_player, 0.05)
        // b := projected_player.pos
        // rl.DrawLine3D (a, b, rl.ORANGE)
        rl.DrawCubeV(projected_player.pos, 0.05, rl.ORANGE)
        // a = b
      }
      */
    }

    for part in level.parts {
      if ScriptGroup_skybox[part.script_group] <= 0 &&
         part.script_group != .PR_Booster &&
         part.script_group != .PR_RingDust
      {
        if part.script_group == .PR_Planet {
          rl.DrawMesh(part.mesh, ring_planet_material, part.transform)
        } else {
          rl.DrawMesh(part.mesh, material, part.transform)
        }
      }
    }
    // Player Ship:
    if player.checkpoints_left <= 0 || player.input.paused {
      rlgl.PushMatrix()
        player_trs := linalg.matrix4_from_trs_f32(player.pos, player.rot, 1)
        rlgl.MultMatrixf(&player_trs[0][0])
        rl.DrawModel(ShipID_model[persistent.ship_select]^, 0, 1, rl.WHITE)
      rlgl.PopMatrix()
    }
    if ghost.visible {
      set_ship_shader_color(ghost_playback.ship_color)
      rlgl.PushMatrix()
        ghost_trs := linalg.matrix4_from_trs_f32(ghost.pos, ghost.rot, 1)
        rlgl.MultMatrixf(&ghost_trs[0][0])
        rlgl.DisableDepthMask()
          rl.DrawModel(ShipID_model[ghost_playback.ship_id]^, 0, 1, { 255, 255, 255, u8(math.remap_clamped(linalg.length2(player.pos-ghost.pos), 0, 10*10, 0, 200)) })
          rlgl.DrawRenderBatchActive()
          rlgl.DisableDepthTest()
            rl.DrawModel(ShipID_model[ghost_playback.ship_id]^, 0, 1, { 255, 255, 255, u8(math.remap_clamped(linalg.length2(player.pos-ghost.pos), 0, 3*3, 0, 150)) })
            rlgl.DrawRenderBatchActive()
          rlgl.EnableDepthTest()
        rlgl.EnableDepthMask()
      rlgl.PopMatrix()
      set_ship_shader_color(persistent.ship_colors[persistent.ship_select])
    }

  // Transparent:
      // Checkpoints:
      rlgl.DisableDepthMask()

      rlgl.SetCullFace(.FRONT)
      for cp in level.checkpoints {
        if cp.difficulty > level_select.difficulty {
          continue
        }
        color : rl.Color
        switch cp.difficulty {
          case .Normal:
            color = rl.GREEN
          case .Advanced:
            color = rl.YELLOW
          case .Expert:
            color = rl.RED
        }
        color.a = 255
        if cp.collected {
          color.a = 20
        }
        rl.DrawModel(checkpoint_model, cp.pos, cp.size, color)
      }
      rlgl.DrawRenderBatchActive()

      rlgl.SetCullFace(.BACK)
      for cp in level.checkpoints {
        if cp.difficulty > level_select.difficulty {
          continue
        }
        color : rl.Color
        switch cp.difficulty {
          case .Normal:
            color = rl.GREEN
          case .Advanced:
            color = rl.YELLOW
          case .Expert:
            color = rl.RED
        }
        color.a = 255
        if cp.collected {
          color.a = 20
        }
        rl.DrawModel(checkpoint_model, cp.pos, cp.size, color)
      }
      rlgl.DrawRenderBatchActive()

      // Boosters:
      for part in level.parts {
        if part.script_group == .PR_Booster {
          rl.DrawMesh(part.mesh, booster_material, part.transform)
        }
      }

      // Ring:
      rlgl.DisableBackfaceCulling()
      for part in level.parts {
        if part.script_group == .PR_RingDust {
          rl.DrawMesh(part.mesh, ring_dust_material, part.transform)
        }
      }
      rlgl.DrawRenderBatchActive()
      rlgl.EnableBackfaceCulling()

      if mode == .Level_Select {
        rlgl.DisableDepthTest()
          rlgl.SetCullFace(.FRONT)
          for cp in level.checkpoints {
            if cp.difficulty > level_select.difficulty {
              continue
            }
            color : rl.Color
            switch cp.difficulty {
              case .Normal:
                color = rl.GREEN
              case .Advanced:
                color = rl.YELLOW
              case .Expert:
                color = rl.RED
            }
            if cp.difficulty == level_select.difficulty {
              if level_select.animation < 1 {
                color = rl.ColorLerp(color, rl.WHITE, 0.0 + 1.0 * (level_select.animation - 0))
              } else if level_select.animation < 2 {
                color = rl.ColorLerp(rl.WHITE, color, 0.0 + 1.0 * (level_select.animation - 1))
              } else if level_select.animation < 3 {
                color = rl.ColorLerp(color, rl.BLACK, 0.0 + 1.0 * (level_select.animation - 2))
              } else if level_select.animation < 4 {
                color = rl.ColorLerp(rl.BLACK, color, 0.0 + 1.0 * (level_select.animation - 3))
              }
            }
            color.a = 150
            rl.DrawModel(checkpoint_model, cp.pos, cp.size, color)
          }

        rlgl.DrawRenderBatchActive()
        rlgl.SetCullFace(.BACK)
        rlgl.EnableDepthTest()

        preview_scale := f32(1)
        switch level_select.level_id {
          // case .Tutorial:
            // preview_scale = 1
          case .Space_Station:
            preview_scale = 1
          case .Planetary_Ring:
            preview_scale = 6
        }

        TAIL_LR_GAP :: 1
        TAIL_SEGMENTS :: 100
        TAIL_LENGTH :: 10
        PLAYBACK_SPEED :: 10
        PLAY_GAP :: TAIL_LENGTH // *PLAYBACK_SPEED
        if ghost_playback.total_time > 0 && level_select.ghost_playback_timer > ghost_playback.total_time + PLAY_GAP {
          level_select.ghost_playback_timer = 0
        }
        level_select.ghost_playback_timer += PLAYBACK_SPEED*delta_time
        player_timer := level_select.ghost_playback_timer
        if player_timer > ghost_playback.total_time {
          player_timer = 0.01
        }

        last_time := f32(0)
        a_pos := level.spawns[level_select.difficulty][0].pos
        a_rot := level.spawns[level_select.difficulty][0].rot
        for sample in ghost_playback.samples {
          if sample.ship_clock <= 0 {
            break
          }
          b_pos := sample.pos
          b_rot := sample.rot
          // Player
          {
            t := math.unlerp(last_time, sample.ship_clock, player_timer)
            if t >= 0 && t < 1 {
              rl.DrawSphere(math.lerp(a_pos, b_pos, t), 4*preview_scale, { 255, 255, 255, 255 })
            }
          }
          // Player Tail
          ghost_color := ghost_playback.ship_color
          ghost_color.a = 100
          for idx in 0..<TAIL_SEGMENTS {
            tail_t := f32(idx)/TAIL_SEGMENTS
            tail_t *= tail_t
            time_offset := tail_t * TAIL_LENGTH
            t := math.unlerp(last_time, sample.ship_clock, level_select.ghost_playback_timer - time_offset)
            if t >= 0 && t < 1 {
              rl.DrawSphere(math.lerp(a_pos, b_pos, t), math.lerp(f32(5), f32(0.5), tail_t)*preview_scale, ghost_color)
            }
          }
          // Path
          vel := linalg.length(b_pos - a_pos) / max(0.001, sample.ship_clock-last_time)
          last_time = sample.ship_clock
          a_right := linalg.mul(a_rot, V3{ 1, 0, 0 })
          b_right := linalg.mul(b_rot, V3{ 1, 0, 0 })
          if vel < 1500 {
            rl.DrawLine3D(a_pos + TAIL_LR_GAP*a_right*preview_scale, b_pos + TAIL_LR_GAP*b_right*preview_scale, rl.WHITE)
            rl.DrawLine3D(a_pos - TAIL_LR_GAP*a_right*preview_scale, b_pos - TAIL_LR_GAP*b_right*preview_scale, rl.WHITE)
          }
          a_pos = b_pos
          a_rot = b_rot
        }

        last_time = 0
        a_pos = level.spawns[level_select.difficulty][0].pos
        a_rot = level.spawns[level_select.difficulty][0].rot
        rlgl.DrawRenderBatchActive()
        rlgl.DisableDepthTest()
        for sample in ghost_playback.samples {
          if sample.ship_clock <= 0 {
            break
          }
          b_pos := sample.pos
          b_rot := sample.rot
          // Player (X-Ray)
          {
            t := math.unlerp(last_time, sample.ship_clock, player_timer)
            if t >= 0 && t < 1 {
              rl.DrawSphere(math.lerp(a_pos, b_pos, t), 4*preview_scale, { 0, 0, 0, 50 })
            }
          }
          // Directional Dots
          for idx in 0..<10 {
            t := math.unlerp(last_time, sample.ship_clock, math.mod_f32(level_select.ghost_playback_timer + f32(idx)/10*ghost_playback.total_time, ghost_playback.total_time))
            if t >= 0 && t < 1 {
              rl.DrawSphere(math.lerp(a_pos, b_pos, t), preview_scale, { 255, 255, 255, 150 })
            }
          }
          // Path (X-Ray)
          vel := linalg.length(b_pos - a_pos) / max(0.001, sample.ship_clock-last_time)
          last_time = sample.ship_clock
          a_right := linalg.mul(a_rot, V3{ 1, 0, 0 })
          b_right := linalg.mul(b_rot, V3{ 1, 0, 0 })
          if vel < 1500 {
            rl.DrawLine3D(a_pos + TAIL_LR_GAP*a_right*preview_scale, b_pos + TAIL_LR_GAP*b_right*preview_scale, { 255, 255, 255, 150 })
            rl.DrawLine3D(a_pos - TAIL_LR_GAP*a_right*preview_scale, b_pos - TAIL_LR_GAP*b_right*preview_scale, { 255, 255, 255, 150 })
          }
          a_pos = b_pos
          a_rot = b_rot
        }
        rlgl.DrawRenderBatchActive()
        rlgl.EnableDepthTest()

      }
      rlgl.EnableDepthMask()

      update_and_draw_tail(&player, (player.checkpoints_left > 0 && !player.input.paused) ? delta_time : 0)
      update_and_draw_tail(&ghost, (player.checkpoints_left > 0 && !player.input.paused) ? delta_time : 0, true)

      // Dust:
        if !no_dust {
          SECTOR_SIZE :: 60
          DUST_COUNT :: 500
          sector_pos := camera.position / SECTOR_SIZE
          sector_frac : V3
          _, sector_frac.x = math.modf(sector_pos.x)
          _, sector_frac.y = math.modf(sector_pos.y)
          _, sector_frac.z = math.modf(sector_pos.z)
          if sector_frac.x < 0 {
            sector_frac.x += 1
          }
          if sector_frac.y < 0 {
            sector_frac.y += 1
          }
          if sector_frac.z < 0 {
            sector_frac.z += 1
          }
          min_sector := [3]i32{ i32(math.floor(sector_pos.x)), i32(math.floor(sector_pos.y)), i32(math.floor(sector_pos.z)) }
          if sector_frac.x < 0.5 {
            min_sector.x -= 1
          }
          if sector_frac.y < 0.5 {
            min_sector.y -= 1
          }
          if sector_frac.z < 0.5 {
            min_sector.z -= 1
          }
          rl.BeginShaderMode(particle_shader)
          rlgl.SetTexture(0)
          rlgl.Begin(rlgl.QUADS)
          draw_dust(min_sector + { 0, 0, 0 }, right, up)
          draw_dust(min_sector + { 1, 0, 0 }, right, up)
          draw_dust(min_sector + { 1, 1, 0 }, right, up)
          draw_dust(min_sector + { 0, 1, 0 }, right, up)
          draw_dust(min_sector + { 0, 0, 1 }, right, up)
          draw_dust(min_sector + { 1, 0, 1 }, right, up)
          draw_dust(min_sector + { 1, 1, 1 }, right, up)
          draw_dust(min_sector + { 0, 1, 1 }, right, up)
          rlgl.End()
          rl.EndShaderMode()
          draw_dust :: proc(coords : [3]i32, right, up : V3) {
            hash_coords :: proc(coords: [3]i32) -> u64 {
              // Pack into well-separated bits, then avalanche
              h: u64 = 0x9E3779B97F4A7C15 // non-zero start
              for c in coords {
                h ~= u64(u32(c))          // u32 cast avoids sign-extension
                h *= 0xBF58476D1CE4E5B9
                h ~= h >> 31
              }
              // Final splitmix64 avalanche
              h ~= h >> 30
              h *= 0xBF58476D1CE4E5B9
              h ~= h >> 27
              h *= 0x94D049BB133111EB
              h ~= h >> 31
              return h | 1 // guarantee non-zero (see note below)
            }
            gen := rand.pcg_random_generator()
            rand.reset_u64(hash_coords(coords), gen)
            sector_start := SECTOR_SIZE * V3{ f32(coords.x), f32(coords.y), f32(coords.z) }
            for _ in 0..<DUST_COUNT {
              dust_pos := sector_start + SECTOR_SIZE * V3{ rand.float32(gen), rand.float32(gen), rand.float32(gen) }
              dust_color := rand.float32(gen)
              dust_size := rand.float32(gen)
              dust_dist2 := linalg.length2(dust_pos - camera.position)
              quad(dust_pos, 0.05 + 0.1*dust_size, { 100+u8(155*dust_color), 100+u8(155*dust_color), 100+u8(155*dust_color), u8(175*clamp(1 - (dust_dist2 / ((SECTOR_SIZE/2) * (SECTOR_SIZE/2))), 0, 1)) }, right, up, .Soft)
              // rl.DrawCubeV(dust_pos, 0.05 + 0.1*dust_size, { 100+u8(155*dust_color), 100+u8(155*dust_color), 100+u8(155*dust_color), u8(175*clamp(1 - (dust_dist2 / ((SECTOR_SIZE/2) * (SECTOR_SIZE/2))), 0, 1)) })
            }
            // rl.DrawCubeWiresV(SECTOR_SIZE*{ f32(coords.x)+0.5, f32(coords.y)+0.5, f32(coords.z)+0.5 }, SECTOR_SIZE, rl.PURPLE)
          }
        }
    rlgl.DrawRenderBatchActive()
    rlgl.EnableDepthMask()
}
