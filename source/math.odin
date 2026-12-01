package game

import "base:intrinsics"

import "core:math"
import "core:math/linalg"
import "core:math/rand"
import "core:mem"

import rl "vendor:raylib"

// Math Constants //////////////////////////////////////////////////////////////////////////////////

  PI :: math.PI
  TAU :: math.TAU

  RAD_PER_DEG :: linalg.RAD_PER_DEG
  DEG_PER_RAD :: linalg.DEG_PER_RAD

// Math ////////////////////////////////////////////////////////////////////////////////////////////

  // TODO I think `intrinsics.type_is_ordered(EL_TYPE)` evaling false is a compiler bug...
  max_idx :: proc(arr : $ARRAY/[$ENUM]$EL_TYPE) -> ENUM where intrinsics.type_is_enumerated_array(ARRAY) /* && intrinsics.type_is_ordered(EL_TYPE) */ {
    best : ENUM
    for key in ENUM {
      if arr[key] > arr[best] {
        best = key
      }
    }
    return best
  }

// Interpolation ///////////////////////////////////////////////////////////////////////////////////

  half_life_interp :: proc(half_life : f32, delta_time : f32) -> f32 {
    return 1 - math.pow(0.5, f32(delta_time) / half_life)
  }

  ease :: proc(t : f32, ease_in := true, ease_out := true) -> f32 {
    t := t
    if ease_in && !ease_out {
      return t * t
    } else if ease_out && !ease_in {
      return 1 - ((1-t) * (1-t))
    } else if ease_in && ease_out {
      if t < 0.5 {
        return 2 * t * t
      } else {
        t = -2*t + 2
        return 1 - (t*t)/2
      }
    }
    return t
  }

  ease_out_in :: proc(t : f32) -> f32 {
    t := t
    if t < 0.5 {
      t = 2 * t
      return 0.5 * (2*t - t*t)
    } else {
      t = 2 * t - 1
      return 0.5 + 0.5 * (t*t)
    }
    return t
  }

  ease_ballistic :: proc(t : f32) -> f32 {
    result := (2 * (t-0.5))
    result *= result
    return 1 - result
  }

  ease_flight :: proc(t : f32, peak := f32(0.25)) -> f32 {
    if t < peak {
      return math.sin((TAU * t) / (4*peak))
    } else {
      return math.sin((TAU * (t - 2*(peak - 0.5))) / (4*(1-peak)))
    }
  }

  move_towards :: proc(src : $ARRAY/[$LEN]$EL_TYPE, dst : ARRAY, dist : f32) -> ARRAY where intrinsics.type_is_float(EL_TYPE) {
    dir := (dst-src)
    max_dist := linalg.length(dir)
    if max_dist < 0.0001 {
      return dst
    }
    dir /= max_dist
    return src + min(dist, max_dist)*dir
  }

  soft_round :: proc(x : f32, power := f32(1)) -> f32 {
    i, f := math.modf(x + 0.5)
    f -= 0.5
    offset := math.pow(2, power) * math.pow(abs(f), power+1)
    if f < 0 {
      offset = -offset
    }
    return i + offset
  }

// Random //////////////////////////////////////////////////////////////////////////////////////////

  @(require_results)
  rand_unit_circle :: proc(gen := context.random_generator) -> V2 {
    angle := rand.float32_range(0, math.TAU, gen)
    return { math.cos(angle), math.sin(angle) }
  }

  @(require_results)
  rand_unit_sphere :: proc(gen := context.random_generator) -> V3 {
    angle := rand.float32_range(0, math.TAU, gen)
    z     := rand.float32_range(-1, 1, gen)
    r     := math.sqrt(1 - z*z)
    return { r * math.cos(angle), r * math.sin(angle), z }
  }

// Vectors /////////////////////////////////////////////////////////////////////////////////////////

  V2 :: [2]f32
  V3 :: [3]f32
  V4 :: [4]f32

  V2_ZERO  :: V2{  0,  0 }
  V2_LEFT  :: V2{ -1,  0 }
  V2_RIGHT :: V2{  1,  0 }
  V2_DOWN  :: V2{  0, -1 }
  V2_UP    :: V2{  0,  1 }

  V3_ZERO     :: V3{  0,  0,  0 }
  V3_LEFT     :: V3{ -1,  0,  0 }
  V3_RIGHT    :: V3{  1,  0,  0 }
  V3_DOWN     :: V3{  0, -1,  0 }
  V3_UP       :: V3{  0,  1,  0 }
  V3_FORWARD  :: V3{  0,  0, -1 }
  V3_BACKWARD :: V3{  0,  0,  1 }

  v3 :: proc{ v3__x_yz, v3__xy_z }

    v3__x_yz :: proc(x : f32, yz : V2) -> V3 {
      return V3{ x, yz[0], yz[1] }
    }

    v3__xy_z :: proc(xy : V2, z : f32) -> V3 {
      return V3{ xy[0], xy[1], z }
    }

  v4 :: proc{ v4__xyz_w, v4__x_yzw, v4__xy_z_w, v4__x_yz_w, v4__x_y_zw, v4__xy_zw }

    v4__xyz_w :: proc(xyz : V3, w : f32) -> V4 {
      return V4{ xyz[0], xyz[1], xyz[2], w }
    }

    v4__x_yzw :: proc(x : f32, yzw : V3) -> V4 {
      return V4{ x, yzw[0], yzw[1], yzw[2] }
    }

    v4__xy_z_w :: proc(xy : V2, z : f32, w : f32) -> V4 {
      return V4{ xy[0], xy[1], z, w }
    }

    v4__x_yz_w :: proc(x : f32, yz : V2, w : f32) -> V4 {
      return V4{ x, yz[0], yz[1], w }
    }

    v4__x_y_zw :: proc(x : f32, y : f32, zw : V2) -> V4 {
      return V4{ x, y, zw[0], zw[1] }
    }

    v4__xy_zw :: proc(xy : V2, zw : V2) -> V4 {
      return V4{ xy[0], xy[1], zw[0], zw[1] }
    }

  v2_angle :: proc(angle : f32) -> V2 {
    return { math.cos(angle), math.sin(angle) }
  }

// Quaternions / Matricies /////////////////////////////////////////////////////////////////////////

  Quat :: quaternion128
  Mat4 :: matrix[4,4]f32

  quat_aa :: linalg.quaternion_angle_axis_f32
  quat_x :: linalg.quaternion_from_euler_angle_x_f32
  quat_y :: linalg.quaternion_from_euler_angle_y_f32
  quat_z :: linalg.quaternion_from_euler_angle_z_f32
  quat_mat4 :: linalg.quaternion_from_matrix4_f32

  mat4_trs :: linalg.matrix4_from_trs_f32
  mat4_translate :: linalg.matrix4_translate_f32
  mat4_quat :: linalg.matrix4_from_quaternion_f32
  mat4_scale :: linalg.matrix4_scale_f32

  mat4_euler_x :: proc "contextless" (angle_x : f32, handedness : enum{ Left, Right } = .Right) -> (m : Mat4) {
    cos_x, sin_x := math.cos(angle_x), math.sin(angle_x)
    if handedness == .Left {
      sin_x = -sin_x
    }
    m[0, 0] = 1
    m[1, 1] = +cos_x
    m[1, 2] = -sin_x
    m[2, 1] = +sin_x
    m[2, 2] = +cos_x
    m[3, 3] = 1
    return
  }

  mat4_euler_y :: proc "contextless" (angle_y : f32, handedness : enum{ Left, Right } = .Right) -> (m : Mat4) {
    cos_y, sin_y := math.cos(angle_y), math.sin(angle_y)
    if handedness == .Left {
      sin_y = -sin_y
    }
    m[0, 0] = +cos_y
    m[0, 2] = +sin_y
    m[1, 1] = 1
    m[2, 0] = -sin_y
    m[2, 2] = +cos_y
    m[3, 3] = 1
    return
  }

  mat4_euler_z :: proc "contextless" (angle_z : f32, handedness : enum{ Left, Right } = .Right) -> (m : Mat4) {
    cos_z, sin_z := math.cos(angle_z), math.sin(angle_z)
    if handedness == .Left {
      sin_z = -sin_z
    }
    m[0, 0] = +cos_z
    m[0, 1] = -sin_z
    m[1, 1] = +cos_z
    m[1, 0] = +sin_z
    m[2, 2] = 1
    m[3, 3] = 1
    return
  }

  mat4_perspective :: proc "contextless" (fovy, aspect, near, far : f32, homogeneous_z : bool, handedness : enum{ Left, Right } = .Right) -> (m : Mat4) #no_bounds_check {
    tan_half_fovy := math.tan(0.5 * fovy)
    m[0, 0] = 1 / (aspect*tan_half_fovy)
    m[1, 1] = 1 / (tan_half_fovy)
    if homogeneous_z {
      // [near, far] is z [-1, 1]
      m[2, 2] = -(far + near) / (far - near)
      m[2, 3] = -2*far*near / (far - near)
    } else {
      // [near, far] is z [0, 1]
      m[2, 2] = -far / (far - near)
      m[2, 3] = -far*near / (far - near)
    }
    m[3, 2] = -1

    if handedness == .Left {
      m[2] = -m[2]
    }

    return
  }

  mat4_ortho :: proc "contextless" (left, right, bottom, top, near, far : f32, homogeneous_z : bool, handedness : enum{ Left, Right } = .Right) -> (m : Mat4) #no_bounds_check {
    m[0, 0] = +2 / (right - left)
    m[1, 1] = +2 / (top - bottom)
    if homogeneous_z {
      // [near, far] is z [-1, 1]
      m[2, 2] = +2 / (far - near)
      m[2, 3] = -(far + near) / (far- near)
    } else {
      // [near, far] is z [0, 1]
      m[2, 2] = +1 / (far - near)
      m[2, 3] = -near / (far - near)
    }
    m[0, 3] = -(right + left)   / (right - left)
    m[1, 3] = -(top   + bottom) / (top - bottom)
    m[3, 3] = 1

    if handedness == .Right {
      m[2] = -m[2]
    }

    return
  }

  mat4_rect_center :: proc(rect : Rect, interp := [2]f32{ 0.5, 0.5 }) -> Mat4 {
    return mat4_translate(v3(rect_center(rect, interp), 0))
  }

// Collisions //////////////////////////////////////////////////////////////////////////////////////

  collision2d_pt_vs_tri :: proc(pt : V2, a, b, c : V2) -> bool {
    // https://github.com/SebLague/Gamedev-Maths/blob/master/PointInTriangle.cs
    ab := c - b
    ac := c - a
    ap_y := pt.y - a.y

    ab_dist := (a.x * ac.y + ap_y * ac.x - pt.x * ac.y) / (ab.y * ac.x - ab.x * ac.y)
    ac_dist := (ap_y - ab_dist * ab.y) / ac.y
    return ab_dist >= 0 && ac_dist >= 0 && (ab_dist + ac_dist) <= 1
  }

// Hexagons ////////////////////////////////////////////////////////////////////////////////////////

  // Position:

  HexCell :: struct { q, r : int }
  HexPos :: struct { q, r : f32 }
  TriCell :: struct { using cell : HexCell, s : HexDirection }

  hex_add :: proc(a, b : HexPos) -> HexPos {
    return transmute(HexPos)(transmute([2]f32)(a) + transmute([2]f32)(b))
  }

  cell_add :: proc(a, b : HexCell) -> HexCell {
    return transmute(HexCell)(transmute([2]int)(a) + transmute([2]int)(b))
  }

  hex_neg :: proc(a : HexPos) -> HexPos {
    return { -a.q, -a.r }
  }

  cell_neg :: proc(a : HexCell) -> HexCell {
    return { -a.q, -a.r }
  }

  hex_sub :: proc(a, b : HexPos) -> HexPos {
    return transmute(HexPos)(transmute([2]f32)(a) - transmute([2]f32)(b))
  }

  cell_sub :: proc(a, b : HexCell) -> HexCell {
    return transmute(HexCell)(transmute([2]int)(a) - transmute([2]int)(b))
  }

  hex_mul :: proc(scalar : f32, hex : HexPos) -> HexPos {
    return transmute(HexPos)(scalar * transmute([2]f32)(hex))
  }

  hex_mag :: proc(offset : HexPos) -> f32 {
    s := -offset.q + -offset.r
    q_mag := abs(offset.q)
    r_mag := abs(offset.r)
    s_mag := abs(s)

    two_largest := f32(0)
    if q_mag < r_mag && q_mag < s_mag {
      two_largest = r_mag + s_mag
    } else if r_mag < s_mag {
      two_largest = q_mag + s_mag
    } else {
      two_largest = q_mag + r_mag
    }
    return two_largest/2
  }

  cell_mag :: proc(offset : HexCell) -> f32 {
    return hex_mag(cell_to_hex(offset))
  }

  // NOTE (hitch) 2025-10-02 `hex_taxi_mag` is trivial to implement, but I cannot imagine a world
  //       where I would ever need it.

  cell_taxi_mag :: proc(offset : HexCell) -> int {
    return max(abs(offset.q), abs(offset.r), abs(offset.q+offset.r))
  }

  hex_dist :: proc(a, b : HexPos) -> f32 {
    return hex_mag(hex_sub(a, b))
  }

  cell_taxi_dist :: proc(a, b : HexCell) -> int {
    return cell_taxi_mag(cell_sub(a, b))
  }

  // Hexagon <-> Euler Constants
    /*                  W i d t h                *
     *         0     ½     1     1½    2     2½  *
     *      0        .           .               *
     *             / h \       /   \             *
     *           /   s   \   /       \           *
     *      ¼  .     i     .           .         *
     *         |     z     |           |         *
     *  H      |     e     |           |         *
     *      ½  |     .     |     .     |         *
     *  e      |           |           |         *
     *         |   0   0   |   1   0   |         *
     *  i   ¾  .   q   r   .   q   r   .         *
     *           \       /   \       /   \       *
     *  g          \   /       \   /       \     *
     *      1        .           .           .   *
     *  h            |           |           |   *
     *               |           |           |   *
     *  t  1¼        |     .     |     .     |   *
     *               |           |           |   *
     *               |   0   1   |   1   1   |   *
     *     1½        .   q   r   .   q   r   .   *
     *                 \       /   \       /     *
     *                   \   /       \   /       *
     *     1¾              .           .         */
    @(private="file")
    _SQRT_3 :: 1.73205080757
    HEX_SIZE :: 1.0 / _SQRT_3 // (we want a width of 1)
    HEX_WIDTH :: _SQRT_3 * HEX_SIZE
    HEX_HEIGHT :: 2.0 * HEX_SIZE
    TRIANGLE_CENTROID_RADIUS :: HEX_SIZE * 0.539715

  euler_to_hex :: proc(euler : V2) -> (hex_pos : HexPos) {
    hex_pos.q = (math.sqrt_f32(3)/3 * euler.x - 1./3 * euler.y) / HEX_SIZE
    hex_pos.r = (                     2./3 * euler.y) / HEX_SIZE
    return
  }

  hex_to_euler :: proc(hex_pos : HexPos) -> (euler_pos : V2) {
    euler_pos.x = HEX_SIZE * (math.sqrt_f32(3) * hex_pos.q + math.sqrt_f32(3)/2 * hex_pos.r)
    euler_pos.y = HEX_SIZE * (3./2 * hex_pos.r)
    return
  }

  hex_to_tri :: proc(hex : HexPos) -> (tri : TriCell) {
    tri.cell = hex_to_cell(hex)
    q := hex.q - f32(tri.q)
    r := hex.r - f32(tri.r)
    s := -q + -r
    if q < r {
      if q < s {
        if r < s {
          tri.s = DIR_LEFT
        } else {
          tri.s = DIR_DOWN_LEFT
        }
      } else {
          tri.s = DIR_DOWN_RIGHT
      }
    } else {
      if r < s {
        if q < s {
          tri.s = DIR_UP_LEFT
        } else {
          tri.s = DIR_UP_RIGHT
        }
      } else {
        tri.s = DIR_RIGHT
      }
    }
    return
  }

  // NOTE (hitch) 20260314 This was written by Claude (AI)...
  euler_to_bary :: proc(euler : V2, tri : TriCell) -> (a, b, c : f32) {
    // a cener of the hexagon
    // b positive axis corner
    // c negative axis corner

    // Get world positions of the 3 triangle vertices
    hex_center := hex_to_euler(cell_to_hex(tri.cell))  // hex center
    axes := HexDirection_axes[tri.s]
    axes_slice := [2]HexAxis{} 
    i := 0
    for axis in axes {
        axes_slice[i] = axis
        i += 1
    }
    v0 := hex_center                                     // hex center
    v1 := hex_center + HexAxis_forward_v2[axes_slice[0]] // first vertex
    v2 := hex_center + HexAxis_forward_v2[axes_slice[1]] // second vertex

    // Standard 2D barycentric via triangle areas
    denom := (v1.y - v2.y)*(v0.x - v2.x) + (v2.x - v1.x)*(v0.y - v2.y)
    a = ((v1.y - v2.y)*(euler.x  - v2.x) + (v2.x - v1.x)*(euler.y  - v2.y)) / denom
    b = ((v2.y - v0.y)*(euler.x  - v2.x) + (v0.x - v2.x)*(euler.y  - v2.y)) / denom
    c = 1 - a - b
    return
  }

  tri_soft_round :: proc(hex_pos : HexPos, power := f32(1)) -> HexPos {
    tri := hex_to_tri(hex_pos)
    tri_center := tri_to_hex(tri)
    a, b, c := euler_to_bary(hex_to_euler(hex_pos), tri)
    tri_dist := 0.5 - 1.5*min(abs(a), abs(b), abs(c))
    t := 2 * soft_round(tri_dist, power)
    return { (1-t)*tri_center.q + (t)*hex_pos.q, (1-t)*tri_center.r + (t)*hex_pos.r }
  }

  tri_to_hex :: proc(tri : TriCell) -> (hex : HexPos) {
    hex = cell_to_hex(tri.cell)
    offset := HexDirection_forward[tri.s]
    hex.q += TRIANGLE_CENTROID_RADIUS * f32(offset.q)
    hex.r += TRIANGLE_CENTROID_RADIUS * f32(offset.r)
    return
  }

  tri_rand_seed :: proc(tri : TriCell) -> rand.Default_Random_State {
    bytes : [size_of(TriCell)]u8
    tri := tri
    mem.copy(&bytes, &tri, len(bytes))
    return rand.create_bytes(bytes[:])
  }

  hex_to_cell :: proc(hex_pos : HexPos) -> HexCell {
    q := math.round(hex_pos.q)
    r := math.round(hex_pos.r)
    s := math.round(-(hex_pos.q+hex_pos.r))
    q_diff := abs(q - hex_pos.q)
    r_diff := abs(r - hex_pos.r)
    s_diff := abs(s + (hex_pos.q+hex_pos.r))
    if q_diff > r_diff && q_diff > s_diff {
      q = -r-s
    } else if r_diff > s_diff {
      r = -q-s
    }
    return HexCell{ int(q), int(r) }
  }

  hex_soft_round :: proc(hex_pos : HexPos, power := f32(1)) -> HexPos {
    hex_center := cell_to_hex(hex_to_cell(hex_pos))
    t := 2 * soft_round(hex_dist(hex_center, hex_pos), power)
    return { (1-t)*hex_center.q + (t)*hex_pos.q, (1-t)*hex_center.r + (t)*hex_pos.r }
  }

  cell_to_hex :: proc(hex_cell : HexCell) -> (hex_pos : HexPos) {
    hex_pos.q = f32(hex_cell.q)
    hex_pos.r = f32(hex_cell.r)
    return
  }

  hex_rotate :: proc(dir : HexPos, cw_rads : f32) -> HexPos {
    cw_int, cw_fract := math.modf((cw_rads * 6 / TAU))
    result := dir
    s := -(result.q+result.r)
    cw_60s := int(cw_int) %% 6
    if cw_fract < 0 {
      cw_60s -= 1
      cw_fract += 1
    }
    for _ in 0..<cw_60s {
      result.q, result.r, s = -result.r, -s, -result.q
    }
    result.q = math.lerp(result.q, -result.r, cw_fract)
    result.r = math.lerp(result.r, -s, cw_fract)
    return result
  }

  hex_rotate_face :: proc(dir : HexPos, cw_60s : int) -> HexPos {
    cw_60s := cw_60s
    cw_60s %%= 6
    result := dir
    s := -(result.q+result.r)
    for _ in 0..<cw_60s {
      result.q, result.r, s = -result.r, -s, -result.q
    }
    return result
  }

  cell_rotate_face :: proc(dir : HexCell, cw_60s : int) -> HexCell {
    cw_60s := cw_60s
    cw_60s %%= 6
    result := dir
    s := -(result.q+result.r)
    for _ in 0..<cw_60s {
      result.q, result.r, s = -result.r, -s, -result.q
    }
    return result
  }

  cell_to_dir :: proc(offset : HexCell) -> (main_dir : HexDirection, optional_second_dir : HexDirection) {
    s := -(offset.q+offset.r)
    if offset.q > offset.r {
      if offset.r > s {
        // QRS
        main_dir = .Qs
        optional_second_dir = main_dir
        sum := offset.q + s
        if sum < 0 {
          optional_second_dir = .Rs
        } else if sum > 0 {
          optional_second_dir = .Qr
        }
      } else if s > offset.q {
        // SQR
        main_dir = .Sr
        optional_second_dir = main_dir
        sum := offset.r + s
        if sum < 0 {
          optional_second_dir = .Qr
        } else if sum > 0 {
          optional_second_dir = .Sq
        }
      } else {
        // QSR
        main_dir = .Qr
        optional_second_dir = main_dir
        sum := offset.q + offset.r
        if sum < 0 {
          optional_second_dir = .Sr
        } else if sum > 0 {
          optional_second_dir = .Qs
        }
      }
    } else if offset.q > s {
      // RQS
      main_dir = .Rs
      optional_second_dir = main_dir
      sum := offset.r + s
      if sum < 0 {
        optional_second_dir = .Qs
      } else if sum > 0 {
        optional_second_dir = .Rq
      }
    } else if s > offset.r {
      // SRQ
      main_dir = .Sq
      optional_second_dir = main_dir
      sum := offset.q + s
      if sum < 0 {
        optional_second_dir = .Rq
      } else if sum > 0 {
        optional_second_dir = .Sr
      }
    } else {
      // RSQ
      main_dir = .Rq
      optional_second_dir = main_dir
      sum := offset.q + offset.r
      if sum < 0 {
        optional_second_dir = .Sq
      } else if sum > 0 {
        optional_second_dir = .Rs
      }
    }
    return
  }

  cell_to_axes :: proc(offset : HexCell) -> (axes : HexAxes) {
    offset_s := -(offset.q + offset.r)
    if offset.q > 0 {
      axes += { .Pos_Q }
    } else if offset.q < 0 {
      axes += { .Neg_q }
    }
    if offset.r > 0 {
      axes += { .Pos_R }
    } else if offset.r < 0 {
      axes += { .Neg_r }
    }
    if offset_s > 0 {
      axes += { .Pos_S }
    } else if offset_s < 0 {
      axes += { .Neg_s }
    }
    return
  }

  // Axes:

  HexAxes :: bit_set[HexAxis; u8]

  HexAxis :: enum u8 {
    Pos_Q,
    Neg_r,
    Pos_S,
    Neg_q,
    Pos_R,
    Neg_s,
  }

  HexAxis_yaw := [HexAxis]f32 {
    .Pos_Q = RAD_PER_DEG *  30,
    .Neg_r = RAD_PER_DEG *  90,
    .Pos_S = RAD_PER_DEG * 150,
    .Neg_q = RAD_PER_DEG * 210,
    .Pos_R = RAD_PER_DEG * 270,
    .Neg_s = RAD_PER_DEG * 330,
  }

  HexAxis_forward_v2 := [HexAxis]V2 {
    .Pos_Q = HEX_SIZE * V2{ math.cos_f32(RAD_PER_DEG* 30), -math.sin_f32(RAD_PER_DEG* 30) },
    .Neg_r = HEX_SIZE * V2{ math.cos_f32(RAD_PER_DEG* 90), -math.sin_f32(RAD_PER_DEG* 90) },
    .Pos_S = HEX_SIZE * V2{ math.cos_f32(RAD_PER_DEG*150), -math.sin_f32(RAD_PER_DEG*150) },
    .Neg_q = HEX_SIZE * V2{ math.cos_f32(RAD_PER_DEG*210), -math.sin_f32(RAD_PER_DEG*210) },
    .Pos_R = HEX_SIZE * V2{ math.cos_f32(RAD_PER_DEG*270), -math.sin_f32(RAD_PER_DEG*270) },
    .Neg_s = HEX_SIZE * V2{ math.cos_f32(RAD_PER_DEG*330), -math.sin_f32(RAD_PER_DEG*330) },
  }

  HexAxis_rotate_cw := [HexAxis]HexAxis {
    .Pos_Q = .Neg_s,
    .Neg_r = .Pos_Q,
    .Pos_S = .Neg_r,
    .Neg_q = .Pos_S,
    .Pos_R = .Neg_q,
    .Neg_s = .Pos_R,
  }

  HexAxis_rotate_180 := [HexAxis]HexAxis {
    .Pos_Q = .Neg_q,
    .Neg_r = .Pos_R,
    .Pos_S = .Neg_s,
    .Neg_q = .Pos_Q,
    .Pos_R = .Neg_r,
    .Neg_s = .Pos_S,
  }

  HexAxis_rotate_ccw := [HexAxis]HexAxis {
    .Pos_Q = .Neg_r,
    .Neg_r = .Pos_S,
    .Pos_S = .Neg_q,
    .Neg_q = .Pos_R,
    .Pos_R = .Neg_s,
    .Neg_s = .Pos_Q,
  }

  hex_axes_rotate :: proc(axes : HexAxes, cw_60s : int) -> (result : HexAxes) {
    cw_60s := cw_60s
    cw_60s %%= 6
    for axis in axes {
      axis := axis
      for _ in 0..<cw_60s {
        axis = HexAxis_rotate_cw[axis]
      }
      result += { axis }
    }
    return
  }

  hex_axes_filp :: proc{ hex_axes_flip__axis, hex_axes_flip__direction }

    hex_axes_flip__axis :: proc(axes : HexAxes, flip_axis : HexAxis) -> (result : HexAxes) {
      switch flip_axis {
        case .Pos_Q, .Neg_q:
          result = axes & { .Pos_Q, .Neg_q }
          if .Pos_R in axes { result += { .Pos_S } }
          if .Pos_S in axes { result += { .Pos_R } }
          if .Neg_r in axes { result += { .Neg_s } }
          if .Neg_s in axes { result += { .Neg_r } }
        case .Pos_R, .Neg_r:
          result = axes & { .Pos_R, .Neg_r }
          if .Pos_Q in axes { result += { .Pos_S } }
          if .Pos_S in axes { result += { .Pos_Q } }
          if .Neg_q in axes { result += { .Neg_s } }
          if .Neg_s in axes { result += { .Neg_q } }
        case .Pos_S, .Neg_s:
          result = axes & { .Pos_S, .Neg_s }
          if .Pos_Q in axes { result += { .Pos_R } }
          if .Pos_R in axes { result += { .Pos_Q } }
          if .Neg_q in axes { result += { .Neg_r } }
          if .Neg_r in axes { result += { .Neg_q } }
      }
      return
    }

    hex_axes_flip__direction :: proc(axes : HexAxes, flip_direction : HexDirection) -> (result : HexAxes) {
      switch flip_direction {
        case .Qs, .Sq:
          if .Pos_Q in axes { result += { .Neg_s } }
          if .Pos_S in axes { result += { .Neg_q } }
          if .Neg_q in axes { result += { .Pos_S } }
          if .Neg_s in axes { result += { .Pos_Q } }
          if .Pos_R in axes { result += { .Neg_r } }
          if .Neg_r in axes { result += { .Pos_R } }
        case .Qr, .Rq:
          if .Pos_Q in axes { result += { .Neg_r } }
          if .Pos_R in axes { result += { .Neg_q } }
          if .Neg_q in axes { result += { .Pos_R } }
          if .Neg_r in axes { result += { .Pos_Q } }
          if .Pos_S in axes { result += { .Neg_s } }
          if .Neg_s in axes { result += { .Pos_S } }
        case .Rs, .Sr:
          if .Pos_R in axes { result += { .Neg_s } }
          if .Pos_S in axes { result += { .Neg_r } }
          if .Neg_s in axes { result += { .Pos_R } }
          if .Neg_r in axes { result += { .Pos_S } }
          if .Pos_Q in axes { result += { .Neg_q } }
          if .Neg_q in axes { result += { .Pos_Q } }
      }
      return
    }

  // Direction:

  HexDirection :: enum u8 {
    Qs,
    Rs,
    Rq,
    Sq,
    Sr,
    Qr,
  }

  HexDirection_round_robin_index := [HexDirection]int {
    .Qs = 0, //   Right
    .Sr = 1, // U Left
    .Rq = 2, // D Left
    .Qr = 3, // U Right
    .Rs = 4, // D Right
    .Sq = 5, //   Left
  }

  HexDirection_round_robin_order := [?]HexDirection {
    .Qs,
    .Sr,
    .Rq,
    .Qr,
    .Rs,
    .Sq,
  }

  DIR_RIGHT :: HexDirection.Qs
  DIR_DOWN_RIGHT  :: HexDirection.Rs
  DIR_DOWN_LEFT :: HexDirection.Rq
  DIR_LEFT :: HexDirection.Sq
  DIR_UP_LEFT :: HexDirection.Sr
  DIR_UP_RIGHT :: HexDirection.Qr

  DIR_0_DEG :: HexDirection.Qs
  DIR_60_DEG :: HexDirection.Qr
  DIR_120_DEG :: HexDirection.Sr
  DIR_180_DEG :: HexDirection.Sq
  DIR_240_DEG :: HexDirection.Rq
  DIR_300_DEG :: HexDirection.Rs

  HexDirection_axes := [HexDirection]HexAxes {
    .Qs = { .Pos_Q, .Neg_s },
    .Rs = { .Pos_R, .Neg_s },
    .Rq = { .Pos_R, .Neg_q },
    .Sq = { .Pos_S, .Neg_q },
    .Sr = { .Pos_S, .Neg_r },
    .Qr = { .Pos_Q, .Neg_r },
  }

  HexDirection_yaw := [HexDirection]f32 {
    DIR_0_DEG =   RAD_PER_DEG *   0,
    DIR_60_DEG =  RAD_PER_DEG *  60,
    DIR_120_DEG = RAD_PER_DEG * 120,
    DIR_180_DEG = RAD_PER_DEG * 180,
    DIR_240_DEG = RAD_PER_DEG * 240,
    DIR_300_DEG = RAD_PER_DEG * 300,
  }

  HexDirection_quat := [HexDirection]Quat {
    DIR_0_DEG =   Quat(quat_y(HexDirection_yaw[DIR_0_DEG])),
    DIR_60_DEG =  Quat(quat_y(HexDirection_yaw[DIR_60_DEG])),
    DIR_120_DEG = Quat(quat_y(HexDirection_yaw[DIR_120_DEG])),
    DIR_180_DEG = Quat(quat_y(HexDirection_yaw[DIR_180_DEG])),
    DIR_240_DEG = Quat(quat_y(HexDirection_yaw[DIR_240_DEG])),
    DIR_300_DEG = Quat(quat_y(HexDirection_yaw[DIR_300_DEG])),
  }

  HexDirection_mat4 := [HexDirection]Mat4 {
    DIR_0_DEG =   Mat4(mat4_euler_y(HexDirection_yaw[DIR_0_DEG])),
    DIR_60_DEG =  Mat4(mat4_euler_y(HexDirection_yaw[DIR_60_DEG])),
    DIR_120_DEG = Mat4(mat4_euler_y(HexDirection_yaw[DIR_120_DEG])),
    DIR_180_DEG = Mat4(mat4_euler_y(HexDirection_yaw[DIR_180_DEG])),
    DIR_240_DEG = Mat4(mat4_euler_y(HexDirection_yaw[DIR_240_DEG])),
    DIR_300_DEG = Mat4(mat4_euler_y(HexDirection_yaw[DIR_300_DEG])),
  }

  HexDirection_forward := [HexDirection]HexCell {
    .Qs = { +1,  0 },
    .Qr = { +1, -1 },
    .Sr = {  0, -1 },
    .Sq = { -1,  0 },
    .Rq = { -1, +1 },
    .Rs = {  0, +1 },
  }

  HexDirection_forward_v2 := [HexDirection]V2 {
    .Qs = { HEX_SIZE * (math.sqrt_f32(3) * +1 + math.sqrt_f32(3)/2 *  0), HEX_SIZE * (3./2 *  0) },
    .Qr = { HEX_SIZE * (math.sqrt_f32(3) * +1 + math.sqrt_f32(3)/2 * -1), HEX_SIZE * (3./2 * -1) },
    .Sr = { HEX_SIZE * (math.sqrt_f32(3) *  0 + math.sqrt_f32(3)/2 * -1), HEX_SIZE * (3./2 * -1) },
    .Sq = { HEX_SIZE * (math.sqrt_f32(3) * -1 + math.sqrt_f32(3)/2 *  0), HEX_SIZE * (3./2 *  0) },
    .Rq = { HEX_SIZE * (math.sqrt_f32(3) * -1 + math.sqrt_f32(3)/2 * +1), HEX_SIZE * (3./2 * +1) },
    .Rs = { HEX_SIZE * (math.sqrt_f32(3) *  0 + math.sqrt_f32(3)/2 * +1), HEX_SIZE * (3./2 * +1) },
  }

  HexDirection_rotate_cw := [HexDirection]HexDirection {
    DIR_0_DEG =   DIR_300_DEG,
    DIR_60_DEG =  DIR_0_DEG,
    DIR_120_DEG = DIR_60_DEG,
    DIR_180_DEG = DIR_120_DEG,
    DIR_240_DEG = DIR_180_DEG,
    DIR_300_DEG = DIR_240_DEG,
  }

  HexDirection_rotate_180 := [HexDirection]HexDirection {
    DIR_0_DEG =   DIR_180_DEG,
    DIR_60_DEG =  DIR_240_DEG,
    DIR_120_DEG = DIR_300_DEG,
    DIR_180_DEG = DIR_0_DEG,
    DIR_240_DEG = DIR_60_DEG,
    DIR_300_DEG = DIR_120_DEG,
  }

  HexDirection_rotate_ccw := [HexDirection]HexDirection {
    DIR_0_DEG =   DIR_60_DEG,
    DIR_60_DEG =  DIR_120_DEG,
    DIR_120_DEG = DIR_180_DEG,
    DIR_180_DEG = DIR_240_DEG,
    DIR_240_DEG = DIR_300_DEG,
    DIR_300_DEG = DIR_0_DEG,
  }

// Rectangle ///////////////////////////////////////////////////////////////////////////////////////

  Rect :: struct {
    using _ : struct #raw_union {
      #subtype rl : rl.Rectangle,
      arr : [4]f32,
      using _ : struct {
        using _ : struct #raw_union {
          using _ : struct {
            x, y : f32,
          },
          pos : [2]f32,
        },
        using _ : struct #raw_union {
          using _ : struct {
            w, h : f32,
          },
          size : [2]f32,
        },
      },
    },
  }

  RECT_UNORM := Rect{ pos = 0, size = 1 }

  rect_contains :: proc(rect : Rect, pos : [2]f32) -> bool {
    in_rect_pos := pos - rect.pos
    return in_rect_pos.x >= 0 &&
           in_rect_pos.y >= 0 &&
           in_rect_pos.x <= rect.w &&
           in_rect_pos.y <= rect.h
  }

  rect_center :: proc(rect : Rect, interp := [2]f32{ 0.5, 0.5 }) -> [2]f32 {
    return rect.pos + rect.size*interp
  }

  rect_aspect :: proc(rect : Rect) -> f32 {
    return rect.w / rect.h
  }

  rect_screen :: proc() -> Rect {
    return { pos = 0, size = { f32(rl.GetScreenWidth()), f32(rl.GetScreenHeight()) } }
  }

  rect_anchored :: proc(pos : [2]f32, size : [2]f32, pivot := [2]f32{ 0.5, 0.5 }) -> (rect : Rect) {
    rect.size = size
    rect.pos = pos - size*pivot
    return
  }

  rect_fit :: proc(container : Rect, aspect : f32, mode : enum{ Contain, Cover }, pivot := [2]f32{ 0.5, 0.5 }) -> (dst : Rect, src : Rect) {
    size := container.size
    switch mode {
      case .Contain:
        if rect_aspect(container) > aspect {
          size.x = size.y * aspect
        } else {
          size.y = size.x / aspect
        }
      case .Cover:
        if rect_aspect(container) > aspect {
          size.y = size.x / aspect
        } else {
          size.x = size.y * aspect
        }
    }

    origin := container.pos + container.size*pivot
    dst = rect_anchored(origin, size, pivot)

    container_max := container.pos + container.size
    src.pos = (container.pos-dst.pos) / dst.size
    src_max := (container_max-dst.pos) / dst.size
    src.size = src_max - src.pos
    return
  }

  rect_bounds :: proc(rect : Rect, other : Rect) -> (bounds : Rect) {
    min_bound := [2]f32{ min(rect.x,          other.x),           min(rect.y,          other.y) }
    max_bound := [2]f32{ max(rect.x + rect.w, other.x + other.w), max(rect.y + rect.h, other.y + other.h) }
    bounds = Rect{ pos = min_bound, size = max_bound-min_bound }
    return
  }

  rect_overlap :: proc(rect : Rect, other : Rect, clamp := true) -> (overlap : Rect) {
    min_pos := [2]f32{ max(rect.x,          other.x),           max(rect.y,          other.y) }
    max_pos := [2]f32{ min(rect.x + rect.w, other.x + other.w), min(rect.y + rect.h, other.y + other.h) }
    overlap = Rect{ pos = min_pos, size = max_pos-min_pos }
    if clamp {
      overlap.w = max(0, overlap.w)
      overlap.h = max(0, overlap.h)
    }
    return
  }

  rect_inset :: proc(rect : Rect, amount : f32) -> Rect {
    return Rect{ pos=(rect.pos+amount), size=(rect.size - 2*amount) }
  }

  rect_cut_left :: proc(parent : ^Rect, amount : f32) -> (child : Rect) {
    child = parent^
    child.w = amount
    parent.x += amount
    parent.w -= amount
    return
  }

  rect_cut_right :: proc(parent : ^Rect, amount : f32) -> (child : Rect) {
    child = parent^
    child.x += child.w-amount
    child.w = amount
    parent.w -= amount
    return
  }

  rect_cut_top :: proc(parent : ^Rect, amount : f32) -> (child : Rect) {
    child = parent^
    child.h = amount
    parent.y += amount
    parent.h -= amount
    return
  }

  rect_cut_bottom :: proc(parent : ^Rect, amount : f32) -> (child : Rect) {
    child = parent^
    child.y += child.h-amount
    child.h = amount
    parent.h -= amount
    return
  }
