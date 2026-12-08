#[repr(C)]
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Rect {
    x: f64,
    y: f64,
    width: f64,
    height: f64,
}

impl Rect {
    fn center(self) -> (f64, f64) {
        (self.x + self.width / 2.0, self.y + self.height / 2.0)
    }
}

#[repr(C)]
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Direction {
    None = -1,
    Up,
    UpRight,
    Right,
    DownRight,
    Down,
    DownLeft,
    Left,
    UpLeft,
}

impl Direction {
    fn from_motion(x: f64, y: f64) -> Self {
        let abs_x = x.abs();
        let abs_y = y.abs();
        if abs_x.max(abs_y) < 20.0 {
            return Self::None;
        }
        if abs_x < abs_y * 0.53 {
            return if y > 0.0 { Self::Up } else { Self::Down };
        }
        if abs_y < abs_x * 0.53 {
            return if x > 0.0 { Self::Right } else { Self::Left };
        }
        Self::diagonal(x > 0.0, y > 0.0)
    }

    fn diagonal(right: bool, up: bool) -> Self {
        match (right, up) {
            (true, true) => Self::UpRight,
            (true, false) => Self::DownRight,
            (false, true) => Self::UpLeft,
            (false, false) => Self::DownLeft,
        }
    }

    fn from_index(index: i32) -> Self {
        match index {
            0 => Self::Up,
            1 => Self::UpRight,
            2 => Self::Right,
            3 => Self::DownRight,
            4 => Self::Down,
            5 => Self::DownLeft,
            6 => Self::Left,
            7 => Self::UpLeft,
            _ => Self::None,
        }
    }

    fn horizontal(self) -> i32 {
        match self {
            Self::Left | Self::UpLeft | Self::DownLeft => -1,
            Self::Right | Self::UpRight | Self::DownRight => 1,
            _ => 0,
        }
    }
}

const FILL: i32 = 1;
const LEFT: i32 = 2;
const RIGHT: i32 = 3;
const TOP_LEFT: i32 = 4;
const TOP_RIGHT: i32 = 5;
const BOTTOM_LEFT: i32 = 6;
const BOTTOM_RIGHT: i32 = 7;
const MINIMIZE: i32 = 8;
const TOP: i32 = 9;
const BOTTOM: i32 = 10;
const SCREEN_UP: i32 = 20;
const SPACE_LEFT: i32 = 24;
const SPACE_RIGHT: i32 = 25;
const SPACE_MOVE_LEFT: i32 = 26;
const SPACE_MOVE_RIGHT: i32 = 27;
const MISSION_CONTROL: i32 = 28;
const DOCK_SHOW: i32 = 30;
const DOCK_HIDE: i32 = 31;
const DOCK_PREVIOUS: i32 = 32;
const DOCK_NEXT: i32 = 33;
const GRID_BASE: i32 = 100;

#[derive(Default)]
pub struct Motion {
    x: f64,
    y: f64,
    first_leg: Option<(Direction, f64)>,
}

#[unsafe(no_mangle)]
pub extern "C" fn tr_motion_new() -> Box<Motion> {
    Box::default()
}

#[unsafe(no_mangle)]
pub extern "C" fn tr_motion_free(_motion: Option<Box<Motion>>) {}

#[unsafe(no_mangle)]
pub extern "C" fn tr_motion_reset(motion: &mut Motion) {
    *motion = Motion::default();
}

#[unsafe(no_mangle)]
pub extern "C" fn tr_motion_add(motion: &mut Motion, x: f64, y: f64) -> i32 {
    motion.x += x;
    motion.y += y;
    let direction = Direction::from_motion(motion.x, motion.y);

    if let Some((first, perpendicular_start)) = motion.first_leg {
        let horizontal_first = matches!(first, Direction::Left | Direction::Right);
        let (along, across) = if horizontal_first {
            (motion.x, motion.y - perpendicular_start)
        } else {
            (motion.y, motion.x - perpendicular_start)
        };
        let positive = matches!(first, Direction::Right | Direction::Up);
        let kept_first_direction = if positive {
            along >= 12.0
        } else {
            along <= -12.0
        };
        if !kept_first_direction {
            motion.first_leg = None;
        } else if across.abs() >= 20.0 {
            let (right, up) = if horizontal_first {
                (positive, across > 0.0)
            } else {
                (across > 0.0, positive)
            };
            return Direction::diagonal(right, up) as i32;
        }
    }

    if motion.first_leg.is_none() {
        motion.first_leg = match direction {
            Direction::Left | Direction::Right => Some((direction, motion.y)),
            Direction::Up | Direction::Down => Some((direction, motion.x)),
            _ => None,
        };
    }
    direction as i32
}

#[unsafe(no_mangle)]
pub extern "C" fn tr_action(direction: i32, context: i32, mode: i32, grid: i32) -> i32 {
    let direction = Direction::from_index(direction);
    if direction == Direction::None {
        return 0;
    }
    let horizontal = direction.horizontal();
    match context {
        2 => {
            return match direction {
                Direction::Up => DOCK_SHOW,
                Direction::Down => DOCK_HIDE,
                _ if horizontal < 0 => DOCK_PREVIOUS,
                _ => DOCK_NEXT,
            };
        }
        3 => {
            return match direction {
                Direction::Up => MISSION_CONTROL,
                _ if horizontal < 0 => SPACE_LEFT,
                _ if horizontal > 0 => SPACE_RIGHT,
                _ => 0,
            };
        }
        _ => {}
    }
    match mode {
        2 => {
            return SCREEN_UP
                + match direction {
                    Direction::Up => 0,
                    Direction::Down => 2,
                    _ if horizontal > 0 => 1,
                    _ => 3,
                };
        }
        3 | 4 => {
            return match (horizontal, mode) {
                (-1, 3) => SPACE_LEFT,
                (1, 3) => SPACE_RIGHT,
                (-1, 4) => SPACE_MOVE_LEFT,
                (1, 4) => SPACE_MOVE_RIGHT,
                _ => 0,
            };
        }
        1 if grid == 2 => {
            return match direction {
                Direction::Up => TOP,
                Direction::Down => BOTTOM,
                _ => tr_action(direction as i32, context, 0, grid),
            };
        }
        1 => {
            return if grid == 3 {
                match direction {
                    Direction::Up => GRID_BASE + 1,
                    Direction::Down => GRID_BASE + 4,
                    Direction::Left => GRID_BASE + 9,
                    Direction::Right => GRID_BASE + 11,
                    Direction::UpLeft => GRID_BASE,
                    Direction::UpRight => GRID_BASE + 2,
                    Direction::DownLeft => GRID_BASE + 3,
                    _ => GRID_BASE + 5,
                }
            } else {
                GRID_BASE
                    + match direction {
                        Direction::UpLeft => 0,
                        Direction::Up => 1,
                        Direction::UpRight => 2,
                        Direction::Left => 3,
                        Direction::Right => 5,
                        Direction::DownLeft => 6,
                        Direction::Down => 7,
                        _ => 8,
                    }
            };
        }
        _ => {}
    }
    match direction {
        Direction::Up => FILL,
        Direction::UpRight => TOP_RIGHT,
        Direction::Right => RIGHT,
        Direction::DownRight => BOTTOM_RIGHT,
        Direction::Down => MINIMIZE,
        Direction::DownLeft => BOTTOM_LEFT,
        Direction::Left => LEFT,
        Direction::UpLeft => TOP_LEFT,
        Direction::None => 0,
    }
}

type Cell = (usize, usize, usize, usize, usize, usize);

fn placement(action: i32, grid: i32) -> Option<Cell> {
    let cell = match action {
        FILL => (0, 0, 1, 1, 1, 1),
        LEFT => (0, 0, 1, 1, 2, 1),
        RIGHT => (1, 0, 1, 1, 2, 1),
        TOP_LEFT => (0, 0, 1, 1, 2, 2),
        TOP_RIGHT => (1, 0, 1, 1, 2, 2),
        BOTTOM_LEFT => (0, 1, 1, 1, 2, 2),
        BOTTOM_RIGHT => (1, 1, 1, 1, 2, 2),
        TOP => (0, 0, 1, 1, 1, 2),
        BOTTOM => (0, 1, 1, 1, 1, 2),
        GRID_BASE..=111 if grid == 3 || grid == 4 => {
            let index = (action - GRID_BASE) as usize;
            let rows = if grid == 3 { 2 } else { 3 };
            if (9..12).contains(&index) && grid == 3 {
                (index - 9, 0, 1, 1, 3, 1)
            } else if index < 3 * rows {
                (index % 3, index / 3, 1, 1, 3, rows)
            } else {
                return None;
            }
        }
        _ => return None,
    };
    Some(cell)
}

fn edge(index: usize, total: usize, single: f64, first: f64, second: f64) -> f64 {
    match (index, total) {
        (0, _) => 0.0,
        (_, _) if index == total => 1.0,
        (1, 2) => single,
        (1, 3) => first,
        _ => second,
    }
}

#[repr(C)]
#[derive(Clone, Copy)]
pub struct Cuts {
    middle_x: f64,
    middle_y: f64,
    first_x: f64,
    second_x: f64,
    first_y: f64,
    second_y: f64,
}

#[unsafe(no_mangle)]
pub extern "C" fn tr_default_cuts() -> Cuts {
    Cuts {
        middle_x: 0.5,
        middle_y: 0.5,
        first_x: 1.0 / 3.0,
        second_x: 2.0 / 3.0,
        first_y: 1.0 / 3.0,
        second_y: 2.0 / 3.0,
    }
}

#[unsafe(no_mangle)]
pub extern "C" fn tr_grid_frame(area: Rect, action: i32, grid: i32, gap: f64, cuts: Cuts) -> Rect {
    let Some((col, row, cols, rows, col_count, row_count)) = placement(action, grid) else {
        return Rect::default();
    };
    let gap = gap.clamp(0.0, 36.0);
    let x_edge = |index| edge(index, col_count, cuts.middle_x, cuts.first_x, cuts.second_x);
    let y_edge = |index| edge(index, row_count, cuts.middle_y, cuts.first_y, cuts.second_y);
    let left = (area.x + area.width * x_edge(col) + if col == 0 { 0.0 } else { gap / 2.0 }).round();
    let right = (area.x + area.width * x_edge(col + cols)
        - if col + cols == col_count {
            0.0
        } else {
            gap / 2.0
        })
    .round();
    let top = (area.y + area.height * y_edge(row) + if row == 0 { 0.0 } else { gap / 2.0 }).round();
    let bottom = (area.y + area.height * y_edge(row + rows)
        - if row + rows == row_count {
            0.0
        } else {
            gap / 2.0
        })
    .round();
    Rect {
        x: left,
        y: top,
        width: right - left,
        height: bottom - top,
    }
}

#[unsafe(no_mangle)]
pub extern "C" fn tr_project_frame(window: Rect, source: Rect, destination: Rect) -> Rect {
    let width = (window.width / source.width * destination.width)
        .round()
        .clamp(1.0, destination.width);
    let height = (window.height / source.height * destination.height)
        .round()
        .clamp(1.0, destination.height);
    let x = (destination.x + (window.x - source.x) / source.width * destination.width)
        .round()
        .clamp(destination.x, destination.x + destination.width - width);
    let y = (destination.y + (window.y - source.y) / source.height * destination.height)
        .round()
        .clamp(destination.y, destination.y + destination.height - height);
    Rect {
        x,
        y,
        width,
        height,
    }
}

fn interval_gap(a: f64, size_a: f64, b: f64, size_b: f64) -> f64 {
    (b - a - size_a).max(a - b - size_b).max(0.0)
}

#[unsafe(no_mangle)]
/// # Safety
/// `destinations` must reference `count` initialized rectangles.
pub unsafe extern "C" fn tr_neighbor(
    source: Rect,
    destinations: *const Rect,
    count: usize,
    action: i32,
) -> i32 {
    if count == 0 || !(20..=23).contains(&action) {
        return -1;
    }
    let destinations = unsafe { std::slice::from_raw_parts(destinations, count) };
    let (x, y) = source.center();
    let mut best = (f64::INFINITY, -1);
    for (index, candidate) in destinations.iter().copied().enumerate() {
        let (cx, cy) = candidate.center();
        let (eligible, forward, perpendicular, gap) = match action {
            20 => (
                candidate.y + candidate.height <= source.y + 1.0,
                y - cy,
                x - cx,
                interval_gap(source.x, source.width, candidate.x, candidate.width),
            ),
            21 => (
                candidate.x >= source.x + source.width - 1.0,
                cx - x,
                y - cy,
                interval_gap(source.y, source.height, candidate.y, candidate.height),
            ),
            22 => (
                candidate.y >= source.y + source.height - 1.0,
                cy - y,
                x - cx,
                interval_gap(source.x, source.width, candidate.x, candidate.width),
            ),
            _ => (
                candidate.x + candidate.width <= source.x + 1.0,
                x - cx,
                y - cy,
                interval_gap(source.y, source.height, candidate.y, candidate.height),
            ),
        };
        if eligible && forward > 1.0 {
            let score = forward + perpendicular.abs() * 0.35 + gap * 1.5;
            if score < best.0 {
                best = (score, index as i32);
            }
        }
    }
    best.1
}

#[cfg(test)]
mod tests {
    use super::*;

    fn rect(x: f64, y: f64, width: f64, height: f64) -> Rect {
        Rect {
            x,
            y,
            width,
            height,
        }
    }

    #[test]
    fn swipes_need_distance_and_keep_signed_diagonals() {
        let mut motion = Motion::default();
        assert_eq!(tr_motion_add(&mut motion, -9.0, 6.0), -1);
        assert_eq!(tr_motion_add(&mut motion, -19.0, 1.0), 6);
        assert_eq!(tr_motion_add(&mut motion, 0.0, 16.0), 7);
        tr_motion_reset(&mut motion);
        assert_eq!(tr_motion_add(&mut motion, 2.0, -25.0), 4);
    }

    #[test]
    fn turning_up_keeps_the_side_until_the_gesture_ends() {
        let mut motion = Motion::default();
        assert_eq!(
            tr_motion_add(&mut motion, -26.0, 0.0),
            Direction::Left as i32
        );
        assert_eq!(
            tr_motion_add(&mut motion, 0.0, 77.0),
            Direction::UpLeft as i32
        );
        tr_motion_reset(&mut motion);
        assert_eq!(tr_motion_add(&mut motion, 0.0, 77.0), Direction::Up as i32);
        tr_motion_reset(&mut motion);
        assert_eq!(
            tr_motion_add(&mut motion, 26.0, 0.0),
            Direction::Right as i32
        );
        assert_eq!(
            tr_motion_add(&mut motion, 0.0, 77.0),
            Direction::UpRight as i32
        );
        assert_eq!(tr_motion_add(&mut motion, -24.0, 0.0), Direction::Up as i32);
    }

    #[test]
    fn turning_left_after_moving_up_keeps_the_upper_corner() {
        let mut motion = Motion::default();
        assert_eq!(tr_motion_add(&mut motion, 0.0, 26.0), Direction::Up as i32);
        assert_eq!(
            tr_motion_add(&mut motion, -77.0, 0.0),
            Direction::UpLeft as i32
        );
        tr_motion_reset(&mut motion);
        assert_eq!(
            tr_motion_add(&mut motion, -77.0, 0.0),
            Direction::Left as i32
        );
    }

    #[test]
    fn actions_follow_surface_and_modifiers() {
        assert_eq!(tr_action(4, 1, 0, 4), MINIMIZE);
        assert_eq!(tr_action(4, 1, 1, 2), BOTTOM);
        assert_eq!(tr_action(6, 1, 1, 3), 109);
        assert_eq!(tr_action(2, 1, 1, 4), 105);
        assert_eq!(tr_action(6, 1, 4, 4), SPACE_MOVE_LEFT);
        assert_eq!(tr_action(6, 2, 0, 4), DOCK_PREVIOUS);
        assert_eq!(tr_action(0, 3, 0, 4), MISSION_CONTROL);
    }

    #[test]
    fn grid_aligns_on_odd_sized_and_offset_screens() {
        let area = rect(-1513.0, -81.0, 1513.0, 831.0);
        let cuts = tr_default_cuts();
        let left = tr_grid_frame(area, TOP_LEFT, 2, 8.0, cuts);
        let right = tr_grid_frame(area, TOP_RIGHT, 2, 8.0, cuts);
        let bottom = tr_grid_frame(area, BOTTOM_RIGHT, 2, 8.0, cuts);
        assert_eq!(right.x - left.x - left.width, 8.0);
        assert_eq!(right.x + right.width, 0.0);
        assert_eq!(bottom.y - right.y - right.height, 8.0);
        assert_eq!(bottom.y + bottom.height, 750.0);
        assert_eq!(
            tr_grid_frame(area, 104, 4, 0.0, cuts),
            rect(-1009.0, 196.0, 505.0, 277.0)
        );
    }

    #[test]
    fn divider_resizes_shared_edges() {
        let area = rect(0.0, 0.0, 900.0, 600.0);
        let cuts = Cuts {
            middle_x: 0.62,
            ..tr_default_cuts()
        };
        let left = tr_grid_frame(area, TOP_LEFT, 2, 0.0, cuts);
        let right = tr_grid_frame(area, RIGHT, 2, 0.0, cuts);
        assert_eq!(left.width, 558.0);
        assert_eq!(right.x, 558.0);
    }

    #[test]
    fn display_selection_uses_relative_geometry() {
        let primary = rect(0.0, 0.0, 1000.0, 800.0);
        let others = [
            primary,
            rect(-500.0, -700.0, 800.0, 700.0),
            rect(1000.0, 50.0, 1200.0, 900.0),
        ];
        let neighbor =
            |action| unsafe { tr_neighbor(primary, others.as_ptr(), others.len(), action) };
        assert_eq!(neighbor(20), 1);
        assert_eq!(neighbor(21), 2);
        assert_eq!(neighbor(22), -1);
        assert_eq!(
            tr_project_frame(rect(0.0, 0.0, 500.0, 800.0), primary, others[2]),
            rect(1000.0, 50.0, 600.0, 900.0)
        );
    }
}
