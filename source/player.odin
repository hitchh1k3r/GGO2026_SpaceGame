package game

import "core:math"
import "core:math/linalg"
import "core:math/rand"

import rl "vendor:raylib"
import "vendor:raylib/rlgl"

player_ship : SpaceShip
SpaceShip :: struct {
  max_boosts : int,
  boost_start_charge : f32,
  boost_charge_speed : f32,
  boost_impulse : f32,
  boost_half_life : f32,
  turn_speed : f32,
  turn_half_life : f32,
  ship_speed : f32,
  display_speed : f32,
  display_handling : f32,
}

player : Player
Player :: struct {
  using volitile : struct {
    pos : V3,
    vel : V3,
    boost : f32,
    rot : Quat,
    rot_vel : V3,
    launch_timer : f32,
    first_launch : bool,
    boost_charge : f32,
    gear : ShipGear,
    input : struct {
      thrust : f32,
      boost : bool,
      halt : f32,
      turn_l : f32,
      turn_r : f32,
      turn_u : f32,
      turn_d : f32,
      roll_cw : f32,
      roll_ccw : f32,
      view_gimbal : f32,
      view_gimbal_latched : bool,
      paused : bool,
    }
  },
  tail : ^PlayerTail,
  particle_emit_count : [TailParticleType]u16,
  ship_clock : f32,
  checkpoints_count : int,
  checkpoints_left : int,
  checkpoints_left_diff : [Difficulty]int,
  last_checkpoint_time : f32,
  dir_forward : V3,
  dir_up : V3,
  dir_right : V3,
  checkpoint_ani_difficulty : Difficulty,
  checkpoint_animation : f32,
  visible : bool,
}
ShipGear :: enum {
  Low,
  Mid,
  High,
}
PlayerTail :: struct {
  buffer : DynRingBuffer(TailSample, 8192),
  dist : struct {
    thrust : f32,
    boost : f32,
    rot : V3,
  },
}
TailParticleType :: enum { Thrust, Boost, Turn_Left, Turn_Right, Turn_Up, Turn_Down, Turn_CCW, Turn_CW }

ghost_playback : Recording
play_recording : Recording
last_recordings : [LevelID][Difficulty]Recording
// NOTE this is so we can fit 3 variants of 5 levels in 5MB of PB save space:
#assert(size_of(Recording) < 300_000)
Recording :: struct #packed {
  ship_id : ShipID,
  ship_color : rl.Color,
  index : int,

  total_time : f32,
  cp_id_collect_times : [MAX_CHECKPOINTS]f32,
  cp_any_collect_times : [MAX_CHECKPOINTS]f32,

  _reserved : [512]u8,

  // TODO once we know how many levels there are, we can increase the sample count:
  // NOTE samples has to be the last thing in here so we can truncate rival recordings
  samples : [4500]PlayerRecord,
}
#assert(size_of(PlayerRecord) == 64)
PlayerRecord :: struct #packed {
  ship_clock : f32,                            //  4
  pos : V3,                                    // 12
  rot : Quat,                                  // 16
  flags : PlayerRecordFlags,                   //  1
  boost_speed : f16,                           //  2
  particle_emit_count : [TailParticleType]u16, // 16
  _reserved : [13]u8,                          // 13
}
PlayerRecordFlags :: bit_set[PlayerRecordFlag; u8]
PlayerRecordFlag :: enum {
  Thrusting,
  Boosting,
}

add_sample :: proc(player : Player, recording : ^Recording) {
  MIN_FRAME_TIME :: 0.05 // 20 fps
  MAX_FRAME_TIME :: 1.00 //  1 fps

  recording.total_time = player.ship_clock

  if recording.index > 0 &&
     player.ship_clock - recording.samples[recording.index-1].ship_clock < MIN_FRAME_TIME
  {
    return
  }

  if recording.index >= len(recording.samples) {
    recording.index = len(recording.samples)-1
  }

  flags : PlayerRecordFlags
  if player.input.thrust > 0.1 {
    flags += { .Thrusting }
  }
  if player.boost > 5 {
    flags += { .Boosting }
  }
  recording.samples[recording.index] = {
    ship_clock = player.ship_clock,
    pos = player.pos,
    rot = linalg.quaternion_normalize(player.rot),
    flags = flags,
    boost_speed = f16(player.boost),
    particle_emit_count = player.particle_emit_count,
  }
  recording.index += 1

  if recording.index >= 3 {
    a := recording.samples[recording.index-3]
    b := recording.samples[recording.index-2]
    c := recording.samples[recording.index-1]
    if c.ship_clock - a.ship_clock < MAX_FRAME_TIME {
      b_t := math.remap(b.ship_clock, a.ship_clock, c.ship_clock, 0, 1)
      b_target := PlayerRecord{
        ship_clock = b.ship_clock,
        pos = math.lerp(a.pos, c.pos, b_t),
        rot = linalg.quaternion_slerp(a.rot, c.rot, b_t),
        flags = b_t < 0.5 ? a.flags : c.flags,
        boost_speed = math.lerp(a.boost_speed, c.boost_speed, f16(b_t)),
        particle_emit_count = {},
      }
      decimate := false
      if recording.index > (len(recording.samples)*4/5) { // 80%
        decimate = true
      } else if recording.index > (len(recording.samples)*2/3) { // 66%
        decimate = should_decimate(b, b_target, .Low_Space)
      } else if recording.index > (len(recording.samples)*1/2) { // 50%
        decimate = should_decimate(b, b_target, .Not_Picky)
      } else {
        decimate = should_decimate(b, b_target, .Picky)
      }
      if decimate {
        recording.samples[recording.index-2] = c
        recording.index -= 1
      }
      should_decimate :: proc(real : PlayerRecord, target : PlayerRecord, level : enum { Picky, Not_Picky, Low_Space }) -> bool {
        if (level == .Picky || level == .Not_Picky) && real.flags != target.flags {
          return false
        }

        MAX_PICKY_DIST :: 0.1
        if level == .Picky && linalg.length2(real.pos-target.pos) > MAX_PICKY_DIST*MAX_PICKY_DIST {
          return false
        }
        MAX_NOT_PICKY_DIST :: 0.33
        if level == .Not_Picky && linalg.length2(real.pos-target.pos) > MAX_NOT_PICKY_DIST*MAX_NOT_PICKY_DIST {
          return false
        }
        MAX_LOW_SPACE_DIST :: 0.75
        if level == .Low_Space && linalg.length2(real.pos-target.pos) > MAX_LOW_SPACE_DIST*MAX_LOW_SPACE_DIST {
          return false
        }

        // NOTE This tests if the quaternion separation angle is LARGER than 5 degrees
        COS_HALF_THRESHOLD :: 0.99904822158 // cos(5deg / 2)
        if level == .Picky && abs(linalg.quaternion128_dot(real.rot, target.rot)) < COS_HALF_THRESHOLD {
          return false
        }

        return true
      }
    }
  }
}

DynRingBuffer :: struct($TYPE : typeid, $SIZE : int) {
  els : [SIZE]TYPE,
  idx : int,
  len : int,
}
TailSample :: struct {
  type : TrailType,
  pos : V3,
  vel : V3,
  ttl : f32,
  vary1 : f32,
  vary2 : f32,
}
TrailType :: enum {
  Thrust,
  Boost,
  Turn,
  Roll,
}

add :: proc(arr : ^$ARR/DynRingBuffer($TYPE, $SIZE), el : TYPE) {
  if arr.len < SIZE {
    arr.len += 1
  }
  arr.els[arr.idx] = el
  arr.idx = (arr.idx + 1) % SIZE
}

launch_player :: proc(first_launch := false) {
  old_pos := player.pos
  player.volitile = {}
  player.boost_charge = player_ship.boost_start_charge
  if first_launch {
    player.pos = level.spawns[level_select.difficulty][0].pos
    player.rot = level.spawns[level_select.difficulty][0].rot
  } else {
    closest_idx := -1
    closest_dist := max(f32)
    for idx in 0..<len(level.spawns[level_select.difficulty]) {
      dist2 := linalg.length2(level.spawns[level_select.difficulty][idx].pos - old_pos)
      if dist2 < closest_dist {
        closest_dist = dist2
        closest_idx = idx
      }
    }
    player.pos = level.spawns[level_select.difficulty][closest_idx].pos
    player.rot = level.spawns[level_select.difficulty][closest_idx].rot
  }
  if player.rot == {} {
    player.rot = 1
  }
  if first_launch {
    player.first_launch = true
    player.launch_timer = 5
  } else {
    player.launch_timer = 2
    update_and_draw_tail(&player, 0.5)
    update_and_draw_tail(&player, 0.5)
  }
  // if level_select.level_id == .Tutorial {
    // player.launch_timer = -10
  // }
  player.checkpoints_count = 0
  player.checkpoints_left = 0
  player.checkpoints_left_diff = {}
  for &cp in level.checkpoints {
    if cp.difficulty <= level_select.difficulty {
      player.checkpoints_count += 1
      if !cp.collected {
        player.checkpoints_left += 1
        player.checkpoints_left_diff[cp.difficulty] += 1
      }
    }
  }
}

update_ghost :: proc(ghost : ^Player, record : ^Recording, delta_time : f32) {
  ghost.visible = false
  if record.index + 1 < len(record.samples) {
    a := record.samples[record.index]
    b := record.samples[record.index + 1]
    if b.ship_clock > 0 {
      ghost.visible = true
      ghost.ship_clock += delta_time
      for ghost.ship_clock > b.ship_clock {
        record.index += 1
        if record.index + 1 >= len(record.samples) {
          return
        }
        a = b
        b = record.samples[record.index + 1]
        if b.ship_clock <= 0 {
          b = a
          break
        }
      }
      t := math.remap_clamped(ghost.ship_clock, a.ship_clock, b.ship_clock, 0, 1)
      ghost.pos = math.lerp(a.pos, b.pos, t)
      ghost.rot = linalg.quaternion_slerp(a.rot, b.rot, t)
      ghost.dir_forward = linalg.mul(ghost.rot, V3{ 0, 0, -1 })
      ghost.dir_right = linalg.mul(ghost.rot, V3{ 1, 0, 0 })
      ghost.dir_up = linalg.mul(ghost.rot, V3{ 0, 1, 0 })
      if ghost.tail != nil {
        boost_speed := math.lerp(f32(a.boost_speed), f32(b.boost_speed), t)
        last_emit_count := ghost.particle_emit_count
        for type in TailParticleType {
          if a.particle_emit_count[type] < b.particle_emit_count[type] {
            ghost.particle_emit_count[type] = u16(math.lerp(f32(a.particle_emit_count[type]), f32(b.particle_emit_count[type]), t))
            for _ in 0..<min(8, ghost.particle_emit_count[type]-last_emit_count[type]) {
              add_tail_particle(ghost, type, boost_speed, no_increment = true)
            }
          }
        }
      }
    }
    for &cp, cp_idx in level.checkpoints {
      if record.cp_id_collect_times[cp_idx] > 0 {
        if ghost.ship_clock >= record.cp_id_collect_times[cp_idx] {
          cp.ghost_collected = true
        }
      }
    }
  }
}

update_player :: proc(player : ^Player, delta_time : f32) {
  // Input:
  input_turn : V2
  input_roll : f32
  input_turn.x += player.input.turn_l
  input_turn.x -= player.input.turn_r
  if persistent.y_inversion {
    input_turn.y -= player.input.turn_u
    input_turn.y += player.input.turn_d
  } else {
    input_turn.y += player.input.turn_u
    input_turn.y -= player.input.turn_d
  }
  input_roll += player.input.roll_ccw
  input_roll -= player.input.roll_cw

  speed_scale := f32(1)
  turn_scale := f32(1)
  speed_half_life := f32(1)
  turn_half_life := f32(1)
  boost_half_life := f32(1)
  switch player.gear {
    case .Low: // 77
      speed_scale *=     1.00
      turn_scale *=      3.00
      speed_half_life *= 0.50
      turn_half_life *=  0.33
      boost_half_life *= 1.00
    case .Mid: // 152
      speed_scale *=     0.50
      turn_scale *=      0.80
      speed_half_life *= 2.00
      turn_half_life *=  1.50
      boost_half_life *= 1.00
    case .High: // 135
      speed_scale *=      0.25
      turn_scale *=       0.05
      speed_half_life *=  8.00
      turn_half_life *=  16.00
      boost_half_life *=  2.00
  }

  // Launching:
  if player.launch_timer > -2 {
    player.launch_timer -= delta_time
  }
  if player.launch_timer > 0 {
    player.input.thrust = 1
  }

  // Boost Charging:
  if player.boost_charge < f32(player_ship.max_boosts) {
    last_charge := player.boost_charge
    player.boost_charge += player_ship.boost_charge_speed * delta_time
    player.boost_charge = min(f32(player_ship.max_boosts), player.boost_charge)
    if int(player.boost_charge) > int(last_charge) {
      rl.PlaySound(sounds.boost_charged)
    }
  }

  rot_dist : V3
  if player.launch_timer <= 0 {
    // Do Breaking:
    if player.input.halt > 0 {
      player.rot_vel.xy *= 1 - (player.input.halt * half_life_interp(0.1, delta_time))
      player.rot_vel.z *= 1 - (player.input.halt * half_life_interp(0.05, delta_time))
      player.vel *= 1 - (player.input.halt * half_life_interp(0.5, delta_time))
      player.boost *= 1 - (player.input.halt * half_life_interp(0.5, delta_time))
    }

    // Boost Trigger:
    if player.input.boost && player.boost_charge >= 1 {
      rl.PlaySound(sounds.boost)
      player.boost += player_ship.boost_impulse
      player.boost_charge -= 1
    }

    // Update Rotation:
    rot_dist = delta_time * turn_scale * v3(player_ship.turn_speed * input_turn, 2*player_ship.turn_speed * input_roll)
    player.rot_vel += rot_dist
    player.rot = linalg.mul(player.rot, linalg.quaternion_from_pitch_yaw_roll(delta_time * player.rot_vel.y, delta_time * player.rot_vel.x, delta_time * player.rot_vel.z))
  }
  player.dir_forward = linalg.mul(player.rot, V3{ 0, 0, -1 })
  player.dir_right = linalg.mul(player.rot, V3{ 1, 0, 0 })
  player.dir_up = linalg.mul(player.rot, V3{ 0, 1, 0 })

  // Move:
  thrust_dist := f32(0)
  if player.input.thrust > 0 || player.boost > 5 {
    thrust_dist = player.input.thrust * speed_scale * player_ship.ship_speed * delta_time
    if player.launch_timer > 0 && player.first_launch {
      player.gear = .Low
      thrust_dist = player.input.thrust * speed_scale * 15 * delta_time
    }
    player.vel += thrust_dist * player.dir_forward
  }
  player.pos += delta_time * (player.vel + player.boost * player.dir_forward)

  // Drag:
  player.boost *= 1 - half_life_interp(boost_half_life * player_ship.boost_half_life, delta_time)
  player.vel *= 1 - half_life_interp(speed_half_life * 2, delta_time)
  player.rot_vel.xy *= 1 - half_life_interp(turn_half_life * player_ship.turn_half_life, delta_time)
  player.rot_vel.z *= 1 - half_life_interp(turn_half_life * 0.5 * player_ship.turn_half_life, delta_time)

  // Add To Tail
  update_player_tail(player, thrust_dist, player.boost, rot_dist)

  // Record Playback Buffer:
  if player.ship_clock > 0 {
    add_sample(player^, &play_recording)
  }
}

add_tail_particle :: proc(player : ^Player, type : TailParticleType, boost_speed : f32, no_increment := false) {
  if !no_increment && player.ship_clock > 0 {
    player.particle_emit_count[type] += 1
  }
  if player.tail != nil {
    switch type {
      case .Thrust:
        thrust_scale := f32(1)
        if boost_speed > 5 {
          size := (boost_speed-5)/(boost_speed+200)
          thrust_scale = (1 - size) * (1 - size) * (1 - size)
        }
        add(&player.tail.buffer, TailSample{ .Thrust, player.pos - 0.5*player.dir_forward - 0.15*player.dir_right, -2*player.dir_forward - 0.6*player.dir_right + 0.025*rand_unit_sphere(), 1, rand.float32(), thrust_scale })
        add(&player.tail.buffer, TailSample{ .Thrust, player.pos - 0.5*player.dir_forward + 0.15*player.dir_right, -2*player.dir_forward + 0.6*player.dir_right + 0.025*rand_unit_sphere(), 1, rand.float32(), thrust_scale })

      case .Boost:
        size := (boost_speed-5)/(boost_speed+200)
        add(&player.tail.buffer, TailSample{ .Boost, player.pos - 0.5*player.dir_forward, -2*player.dir_forward + size*rand_unit_sphere(), 1, rand.float32(), size })

      case .Turn_Left:
        add(&player.tail.buffer, TailSample{ .Turn, player.pos + 0.5*player.dir_forward - 0.4*player.dir_right + 0.025*rand_unit_sphere(), 0.5*player.vel - 2*player.dir_right + 0.15*rand_unit_sphere(), 1, rand.float32(), 0 })

      case .Turn_Right:
        add(&player.tail.buffer, TailSample{ .Turn, player.pos + 0.5*player.dir_forward + 0.4*player.dir_right + 0.025*rand_unit_sphere(), 0.5*player.vel + 2*player.dir_right + 0.15*rand_unit_sphere(), 1, rand.float32(), 0 })

      case .Turn_Up:
        add(&player.tail.buffer, TailSample{ .Turn, player.pos + 0.5*player.dir_forward - 0.15*player.dir_up + 0.025*rand_unit_sphere(), 0.5*player.vel - 2*player.dir_up + 0.15*rand_unit_sphere(), 1, rand.float32(), 0 })

      case .Turn_Down:
        add(&player.tail.buffer, TailSample{ .Turn, player.pos + 0.5*player.dir_forward + 0.15*player.dir_up + 0.025*rand_unit_sphere(), 0.5*player.vel + 2*player.dir_up + 0.15*rand_unit_sphere(), 1, rand.float32(), 0 })

      case .Turn_CCW:
        add(&player.tail.buffer, TailSample{ .Roll, player.pos - 0.5*player.dir_right - 0.075*player.dir_up + 0.5*player.dir_forward + 0.025*rand_unit_sphere(), 0.5*player.vel + 2*player.dir_up + 0.15*rand_unit_sphere(), 1, rand.float32(), 0 })
        add(&player.tail.buffer, TailSample{ .Roll, player.pos + 0.5*player.dir_right + 0.075*player.dir_up + 0.5*player.dir_forward + 0.025*rand_unit_sphere(), 0.5*player.vel - 2*player.dir_up + 0.15*rand_unit_sphere(), 1, rand.float32(), 0 })

      case .Turn_CW:
        add(&player.tail.buffer, TailSample{ .Roll, player.pos - 0.5*player.dir_right + 0.075*player.dir_up + 0.5*player.dir_forward + 0.025*rand_unit_sphere(), 0.5*player.vel - 2*player.dir_up + 0.15*rand_unit_sphere(), 1, rand.float32(), 0 })
        add(&player.tail.buffer, TailSample{ .Roll, player.pos + 0.5*player.dir_right - 0.075*player.dir_up + 0.5*player.dir_forward + 0.025*rand_unit_sphere(), 0.5*player.vel + 2*player.dir_up + 0.15*rand_unit_sphere(), 1, rand.float32(), 0 })
    }
  }
}

update_player_tail :: proc(player : ^Player, thrust_dist : f32, boost_speed : f32, rot_dist : V3) {
  if player.tail != nil {
    last_tail_dist := player.tail.dist
    if thrust_dist > 0 || boost_speed > 5 {
      player.tail.dist.thrust += thrust_dist + 0.05*boost_speed
      INTERVAL :: 0.75
      if math.floor(player.tail.dist.thrust / INTERVAL) > math.floor(last_tail_dist.thrust / INTERVAL) {
        if boost_speed > 5 {
          add_tail_particle(player, .Boost, boost_speed)
        }
        if thrust_dist > 0 {
          add_tail_particle(player, .Thrust, boost_speed)
        }
      }
    } else {
      player.tail.dist.thrust = -0.0001
    }
    if rot_dist.x < -0.01 || rot_dist.x > 0.01 {
      player.tail.dist.rot.x += abs(rot_dist.x)
      INTERVAL :: 0.01
      if math.floor(player.tail.dist.rot.x / INTERVAL) > math.floor(last_tail_dist.rot.x / INTERVAL) {
        if rot_dist.x < 0 {
          add_tail_particle(player, .Turn_Left, boost_speed)
        } else {
          add_tail_particle(player, .Turn_Right, boost_speed)
        }
      }
    } else {
      player.tail.dist.rot.x = -0.0001
    }
    if rot_dist.y < -0.01 || rot_dist.y > 0.01 {
      player.tail.dist.rot.y += abs(rot_dist.y)
      INTERVAL :: 0.01
      if math.floor(player.tail.dist.rot.y / INTERVAL) > math.floor(last_tail_dist.rot.y / INTERVAL) {
        if rot_dist.y < 0 {
          add_tail_particle(player, .Turn_Down, boost_speed)
        } else {
          add_tail_particle(player, .Turn_Up, boost_speed)
        }
      }
    } else {
      player.tail.dist.rot.y = -0.0001
    }
    if rot_dist.z < -0.01 || rot_dist.z > 0.01 {
      player.tail.dist.rot.z += abs(rot_dist.z)
      INTERVAL :: 0.01
      if math.floor(player.tail.dist.rot.z / INTERVAL) > math.floor(last_tail_dist.rot.z / INTERVAL) {
        if rot_dist.z < 0 {
          add_tail_particle(player, .Turn_CW, boost_speed)
        } else {
          add_tail_particle(player, .Turn_CCW, boost_speed)
        }
      }
    } else {
      player.tail.dist.rot.z = -0.0001
    }
  }
}

update_and_draw_tail :: proc(player : ^Player, delta_time : f32, ghost_tail := false) {
  if player.tail != nil {
    right, up := camera_basis(camera)
    thrust_decay := half_life_interp(2, delta_time)
    boost_decay := half_life_interp(2, delta_time)
    turn_roll_decay := half_life_interp(5, delta_time)
    decay_time_scale := f32(1)
    ghost_opacity := f32(1)
    if ghost_tail {
      decay_time_scale = 2
      ghost_opacity = 0.5
    }
    rlgl.DisableDepthMask()
    rl.BeginShaderMode(particle_shader)
    rlgl.SetTexture(0)
    rlgl.Begin(rlgl.QUADS)
    thrust_color := persistent.ship_colors[persistent.ship_select]
    if ghost_tail {
      thrust_color = ghost_playback.ship_color
    }
    boost_color := 255 - thrust_color
    boost_color.a = thrust_color.a
    for i in 0..<player.tail.buffer.len {
      particle := &player.tail.buffer.els[i]
      if particle.ttl > 0 {
        particle.pos += delta_time * particle.vel
        switch particle.type {
          case .Thrust:
            // vary1 = randomness
            // vary2 = speed
            particle.vel *= 1 - thrust_decay
            vary := [3]int{ int(200*particle.vary2)-100 + int(150*particle.vary1)-75,
                            int(200*particle.vary2)-100 + int(150*particle.vary1)-75,
                            int(200*particle.vary2)-100 + int(150*particle.vary1)-75 }
            quad(particle.pos, 0.05 + particle.vary2*2*(1 - particle.ttl), { u8(clamp(int(thrust_color.r)+vary.r, 0, 255)), u8(clamp(int(thrust_color.g)+vary.g, 0, 255)), u8(clamp(int(thrust_color.b)+vary.b, 0, 255)), u8(255*particle.vary2*particle.ttl*particle.ttl*ghost_opacity) }, right, up, .Circle)
            particle.ttl -= 0.05 * decay_time_scale * delta_time

          case .Boost:
            particle.vel *= 1 - boost_decay
            // vary1 = randomness
            // vary2 = speed
            particle.vel *= 1 - thrust_decay
            vary := [3]int{ int(200*particle.vary2)-100 + int(150*particle.vary1)-75,
                            int(200*particle.vary2)-100 + int(150*particle.vary1)-75,
                            int(200*particle.vary2)-100 + int(150*particle.vary1)-75 }
            quad(particle.pos, 0.1 + (3*particle.vary2)*(min(1, 50*(1 - particle.ttl))) + (10*particle.vary2)*(1 - particle.ttl)*(1 - particle.ttl), { u8(clamp(int(boost_color.r)+vary.r, 0, 255)), u8(clamp(int(boost_color.g)+vary.g, 0, 255)), u8(clamp(int(boost_color.b)+vary.b, 0, 255)), u8(255*particle.ttl*ghost_opacity) }, right, up, .Ring)
            particle.ttl -= 0.05 * decay_time_scale * delta_time

          case .Turn, .Roll:
            particle.vel *= 1 - turn_roll_decay
            quad(particle.pos, 0.1*(min(1, 10*(1 - particle.ttl))) + 3*(1 - particle.ttl)*(1 - particle.ttl), { 200, 200, 200, u8(255*particle.ttl*particle.ttl*ghost_opacity) }, right, up, .Soft)
            particle.ttl -= (0.05 + 0.1*particle.vary1) * decay_time_scale * delta_time
        }
      }
    }
    rlgl.DrawRenderBatchActive()
    rlgl.End()
    rlgl.EnableDepthMask()
    rl.EndShaderMode()
  }
}

// call once per frame, after BeginMode3D
camera_basis :: proc(cam: rl.Camera3D) -> (right, up: rl.Vector3) {
  fwd := linalg.normalize(cam.target - cam.position)
  right = linalg.normalize(linalg.cross(fwd, cam.up))
  up    = linalg.cross(right, fwd)
  return
}

Shape :: enum {
  Circle = 0,
  Ring = 1,
  Soft = 2,
}

quad :: #force_inline proc(p: rl.Vector3, r: f32, c: rl.Color, right, up: rl.Vector3, shape := Shape.Circle) {
  rr := right * r
  uu := up * r
  u0 := f32(shape) * 2
  v0 := p - rr - uu
  v1 := p + rr - uu
  v2 := p + rr + uu
  v3 := p - rr + uu

  rlgl.Color4ub(c.r, c.g, c.b, c.a)
  rlgl.TexCoord2f(u0,     0); rlgl.Vertex3f(v0.x, v0.y, v0.z)
  rlgl.TexCoord2f(u0 + 1, 0); rlgl.Vertex3f(v1.x, v1.y, v1.z)
  rlgl.TexCoord2f(u0 + 1, 1); rlgl.Vertex3f(v2.x, v2.y, v2.z)
  rlgl.TexCoord2f(u0,     1); rlgl.Vertex3f(v3.x, v3.y, v3.z)
}