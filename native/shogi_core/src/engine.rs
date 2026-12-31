//! The AI: ShogiDojo's alpha-beta engine (`native/dojo_engine`) with its
//! YaneuraOu-like search and K-P NNUE network, fitted to this game.
//!
//! The engine only answers "what is the best move?". A character that plays
//! below full strength, 加藤先生's hints and the game analysis also need to
//! know how good the *other* moves are, so `rate` asks about those one by one.

use std::sync::atomic::{AtomicBool, Ordering};
use std::time::{Duration, Instant};

use dojo_engine::nnue::Network;
use dojo_engine::rules::{Outcome, outcome};
use dojo_engine::search::table::Table;
use dojo_engine::search::time::Budget;
use dojo_engine::search::{Decision, Limits, MATE, MATE_LIMIT, Profile, search};
use dojo_engine::{Position, legal_moves};
use rand::RngExt;

use crate::board::{Board, LogEntry};
use crate::cores::OnFastCores;
use crate::opening_book::{format_usi, parse_usi};
use crate::rules::all_legal_moves;
use crate::sfen::position_key;
use crate::types::Move;

/// Size of the table of known positions.
const TABLE_MB: usize = 64;
/// The network was trained so that this score means a win rate of 73 %.
const SCORE_SCALE: f32 = 600.0;
/// Score of one unit of temperature: a pawn.
const PAWN: f32 = 100.0;
/// A character that plays loosely chooses among this many of the best moves.
/// Without a limit, dozens of pointless moves would add up to a likely choice.
const CANDIDATES: usize = 8;
/// Differences between scores beyond this don't matter for that choice.
const DECIDED: i32 = 3000;
/// ...except for a mate: that is worth this much more, less per move it takes.
/// A strong character then finishes the game, a beginner may still miss it.
const MATE_BONUS: i32 = 300;
const MATE_BONUS_PER_MOVE: i32 = 40;
/// Below this many positions a second thread costs more than it brings.
const WORTH_THREADS: u64 = 200_000;
/// The search is recursive, and Android gives a thread only 1 MB.
const STACK: usize = 4 << 20;

/// How much to search. Whichever limit is reached first ends it.
#[derive(Clone, Copy, Debug)]
pub struct Effort {
    /// Positions to search.
    pub nodes: u64,
    pub time: Option<Duration>,
    pub threads: usize,
}

impl Effort {
    /// The `n`-th part of it, on one thread: for one of many small searches.
    fn split(self, n: usize) -> Self {
        let n = n.max(1);
        Self { nodes: (self.nodes / n as u64).max(1), time: self.time.map(|t| t / n as u32), threads: 1 }
    }
}

/// A move and its score for the side that plays it; 100 is about a pawn.
#[derive(Clone, Copy, Debug)]
pub struct Rated {
    pub mv: Move,
    pub score: i32,
}

impl Rated {
    /// 0..1, for the side that plays the move.
    pub fn win_rate(&self) -> f32 {
        1.0 / (1.0 + (-self.score as f32 / SCORE_SCALE).exp())
    }
}

pub struct Engine {
    network: Network,
    /// What was learned in this game: known positions, and which moves were
    /// good. About 250 MB with two threads, so it only exists once needed.
    table: Option<Table>,
    nodes: u64,
}

impl Engine {
    /// `data` is the content of a network file.
    pub fn new(data: &[u8]) -> Result<Self, String> {
        let network = Network::from_bytes(data).map_err(|e| e.to_string())?;
        Ok(Self { network, table: None, nodes: 0 })
    }

    /// Forget the game so far, and give its memory back. For a new game, or
    /// when no search is expected soon; the next one just starts afresh.
    pub fn forget(&mut self) {
        self.table = None;
    }

    /// Positions the last `rate` or `think` searched.
    pub fn nodes(&self) -> u64 {
        self.nodes
    }

    /// Choose a move. Temperature 0 plays the best one. A higher one also
    /// plays worse moves: at temperature T, a move that is T pawns worse is
    /// chosen about a third as often. `None` when the game is over.
    pub fn think(&mut self, board: &Board, effort: Effort, temperature: f32, stop: &AtomicBool) -> Option<Rated> {
        let loose = temperature > 1e-6;
        let rated = self.rate(board, effort, if loose { CANDIDATES } else { 1 }, stop);
        if !loose {
            return rated.first().copied();
        }
        let weights = weights(&rated, temperature);
        let mut left = rand::rng().random::<f32>() * weights.iter().sum::<f32>();
        for (choice, weight) in rated.iter().zip(&weights) {
            left -= weight;
            if left <= 0.0 {
                return Some(*choice);
            }
        }
        rated.first().copied()
    }

    /// The `keep` best moves with their scores, the best first. Empty when
    /// the game is over (no legal move, or a fourth repetition).
    ///
    /// Half of the effort finds the best move. The rest rates the others: all
    /// of them briefly, then those that remain once more.
    pub fn rate(&mut self, board: &Board, effort: Effort, keep: usize, stop: &AtomicBool) -> Vec<Rated> {
        self.nodes = 0;
        let Some(mut position) = to_position(board).filter(|p| outcome(p).is_none()) else {
            return Vec::new();
        };
        let mut run = Run {
            network: &self.network,
            table: self.table.get_or_insert_with(|| Table::new(TABLE_MB)),
            stop,
            nodes: 0,
        };
        let rated = on_search_thread(|| run.rate(&mut position, effort, keep.max(1)));
        self.nodes = run.nodes;
        // The engine has rules of its own; ours decide what goes on the board.
        let legal = all_legal_moves(&mut board.clone());
        rated
            .into_iter()
            .filter_map(|(mv, score)| Some(Rated { mv: parse_usi(&mv.to_string())?, score }))
            .filter(|r| legal.contains(&r.mv))
            .collect()
    }

    /// Positions searched per second with `threads` threads, for a benchmark.
    pub fn speed(&mut self, board: &Board, time: Duration, threads: usize, stop: &AtomicBool) -> f64 {
        let started = Instant::now();
        self.rate(board, Effort { nodes: u64::MAX, time: Some(time), threads }, 1, stop);
        self.nodes as f64 / started.elapsed().as_secs_f64()
    }
}

/// The searches for one question.
struct Run<'a> {
    network: &'a Network,
    table: &'a Table,
    stop: &'a AtomicBool,
    nodes: u64,
}

type Scored = (dojo_engine::Move, i32);

impl Run<'_> {
    fn rate(&mut self, position: &mut Position, effort: Effort, keep: usize) -> Vec<Scored> {
        let best = self.best(position, if keep == 1 { effort } else { half(effort) });
        if keep == 1 && best.is_some() {
            return best.into_iter().collect();
        }
        // No best move although the game goes on: the engine would declare a
        // win (入玉宣言). Whether to do that is up to the game, not to us.
        let mut others: Vec<Scored> = legal_moves(position)
            .iter()
            .filter(|&&mv| best.is_none_or(|b| b.0 != mv))
            .map(|&mv| (mv, -MATE))
            .collect();
        for round in 0..2 {
            let share = half(half(effort)).split(others.len());
            for (mv, score) in &mut others {
                // Stopped: what is left unrated in the first round is dropped.
                if self.stop.load(Ordering::Relaxed) {
                    break;
                }
                *score = self.after(position, *mv, share);
            }
            others.sort_by_key(|&(_, score)| -score);
            if round == 0 {
                others.truncate(keep - usize::from(best.is_some()));
            }
        }
        // The longer search has the last word on which move is best.
        if let Some(best) = best {
            for other in &mut others {
                other.1 = other.1.min(best.1);
            }
            others.insert(0, best);
        }
        others
    }

    fn best(&mut self, position: &Position, effort: Effort) -> Option<Scored> {
        let (decision, score) = self.search(position, effort);
        match decision {
            Decision::Play(mv) => Some((mv, score)),
            Decision::Resign | Decision::DeclareWin => None,
        }
    }

    /// The score of a move for the side that plays it.
    fn after(&mut self, position: &mut Position, mv: dojo_engine::Move, effort: Effort) -> i32 {
        let us = position.side_to_move();
        position.play(mv);
        let score = match outcome(position) {
            Some(Outcome::Draw) => 0,
            Some(Outcome::Win(winner)) if winner == us => MATE,
            Some(Outcome::Win(_)) => -MATE,
            None => -self.search(position, effort).1,
        };
        position.undo();
        // A mate is one move further away from here than from there.
        if score.abs() > MATE_LIMIT { score - score.signum() } else { score }
    }

    fn search(&mut self, position: &Position, effort: Effort) -> (Decision, i32) {
        let limits = Limits {
            depth: None,
            nodes: Some(effort.nodes),
            time: effort.time.map(Budget::fixed),
            threads: if effort.nodes < WORTH_THREADS { 1 } else { effort.threads },
            profile: Profile::Yaneuraou,
        };
        let (decision, report) = search(position, self.network, self.table, limits, self.stop, &mut |_| ());
        self.nodes += report.nodes;
        (decision, report.score)
    }
}

fn half(effort: Effort) -> Effort {
    Effort { nodes: effort.nodes / 2, time: effort.time.map(|t| t / 2), ..effort }
}

/// How likely each move is chosen, relative to the first one.
fn weights(rated: &[Rated], temperature: f32) -> Vec<f32> {
    let score = |r: &Rated| {
        // Mate in n is MATE - n; being mated the same, but negative.
        let bonus = (MATE_BONUS - MATE_BONUS_PER_MOVE * (MATE - r.score.abs())).max(0);
        (r.score.clamp(-DECIDED, DECIDED) + bonus * r.score.signum()) as f32
    };
    rated.iter().map(|r| ((score(r) - score(&rated[0])) / (temperature * PAWN)).exp()).collect()
}

/// Run a search on a thread with enough stack, on a fast core. The engine's
/// own threads start from this one, so they stay on the fast cores as well.
fn on_search_thread<T: Send>(work: impl FnOnce() -> T + Send) -> T {
    std::thread::scope(|scope| {
        let thread = std::thread::Builder::new().stack_size(STACK).spawn_scoped(scope, || {
            let _on_fast_cores = OnFastCores::new();
            work()
        });
        thread.expect("the system can start a thread").join().unwrap_or_else(|e| std::panic::resume_unwind(e))
    })
}

/// The same position for the engine, with the whole game before it: without
/// that it could not notice repetitions. `None` for a position that no game
/// can have, for example without a king.
fn to_position(board: &Board) -> Option<Position> {
    let mut start = board.clone();
    while start.undo_move() {}
    let mut text = format!("sfen {} 1 moves", position_key(&start));
    for entry in &board.log {
        let mv = match *entry {
            LogEntry::Board { from, to, promoted, .. } => Move::Board { from, to, promote: promoted },
            LogEntry::Drop { kind, to, .. } => Move::Drop { kind, to },
        };
        text.push(' ');
        text.push_str(&format_usi(mv)?);
    }
    Position::from_usi(&text).ok()
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::rules::is_check;
    use crate::sfen::parse_sfen;

    static GO: AtomicBool = AtomicBool::new(false);

    fn engine() -> Engine {
        let path = concat!(env!("CARGO_MANIFEST_DIR"), "/../../models/nnue_kp256.nnue");
        Engine::new(&std::fs::read(path).unwrap()).unwrap()
    }

    fn effort(nodes: u64) -> Effort {
        Effort { nodes, time: None, threads: 1 }
    }

    fn board(moves: &str) -> Board {
        let mut b = Board::default();
        for text in moves.split_whitespace() {
            play(&mut b, parse_usi(text).unwrap());
        }
        b
    }

    fn play(b: &mut Board, mv: Move) {
        assert!(b.apply_move(mv), "{mv:?}");
        b.tag_last_move(is_check(b, b.side_to_move), position_key(b));
    }

    /// Two independent rule implementations meet here: ours for the board and
    /// the player, the engine's for the AI. They must never disagree.
    #[test]
    fn both_rule_sets_agree_in_random_games() {
        let mut state = 1u64;
        for _ in 0..25 {
            let mut b = Board::default();
            for _ in 0..200 {
                let position = to_position(&b).expect("a legal game");
                let mut ours: Vec<String> =
                    all_legal_moves(&mut b).into_iter().map(|m| format_usi(m).unwrap()).collect();
                let mut theirs: Vec<String> = legal_moves(&position).iter().map(|m| m.to_string()).collect();
                ours.sort();
                theirs.sort();
                assert_eq!(ours, theirs, "{}", position_key(&b));
                assert_eq!(is_check(&b, b.side_to_move), position.in_check());
                if ours.is_empty() || outcome(&position).is_some() {
                    break;
                }
                state = state.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407);
                play(&mut b, parse_usi(&ours[(state >> 33) as usize % ours.len()]).unwrap());
            }
        }
    }

    #[test]
    fn finds_the_mate_and_rates_it_as_won() {
        // Gold on 5b is mate; the pawn on 5c guards it.
        let b = parse_sfen("4k4/9/4P4/9/9/9/9/9/4K4 b G 1").unwrap();
        for temperature in [0.0, 0.5] {
            let choice = engine().think(&b, effort(20_000), temperature, &GO).unwrap();
            assert_eq!(format_usi(choice.mv).unwrap(), "G*5b");
            assert!(choice.win_rate() > 0.99);
        }
    }

    #[test]
    fn rates_the_best_moves_in_order() {
        let mut b = board("7g7f 3c3d 2g2f 8c8d");
        let mut engine = engine();
        let rated = engine.rate(&b, effort(20_000), 5, &GO);
        assert_eq!(rated.len(), 5);
        assert!(rated.windows(2).all(|w| w[0].score >= w[1].score && w[0].mv != w[1].mv), "{rated:?}");
        let legal = all_legal_moves(&mut b);
        assert!(rated.iter().all(|r| legal.contains(&r.mv)));
        assert!((0.4..0.6).contains(&rated[0].win_rate()), "an even opening: {rated:?}");
        // Never more moves than there are.
        assert_eq!(engine.rate(&b, effort(20_000), 500, &GO).len(), legal.len());
    }

    #[test]
    fn the_effort_is_a_limit() {
        let b = board("7g7f 3c3d");
        let mut engine = engine();
        for keep in [1, 8] {
            engine.rate(&b, effort(50_000), keep, &GO);
            assert!((20_000..70_000).contains(&engine.nodes()), "{} nodes", engine.nodes());
            let started = Instant::now();
            let limited = Effort { nodes: u64::MAX, time: Some(Duration::from_millis(300)), threads: 2 };
            assert_eq!(engine.rate(&b, limited, keep, &GO).len(), keep);
            assert!(started.elapsed() < Duration::from_millis(900), "{:?}", started.elapsed());
        }
    }

    #[test]
    fn a_stopped_search_still_gives_a_move() {
        let b = board("7g7f 3c3d");
        for temperature in [0.0, 1.0] {
            let started = Instant::now();
            assert!(engine().think(&b, effort(u64::MAX), temperature, &AtomicBool::new(true)).is_some());
            assert!(started.elapsed() < Duration::from_secs(2));
        }
    }

    #[test]
    fn a_finished_game_has_no_moves() {
        let repeated = board(&" 2h3h 8b7b 3h2h 7b8b".repeat(3));
        let mated = parse_sfen("4k4/4G4/4P4/9/9/9/9/9/4K4 w - 1").unwrap();
        for b in [repeated, mated] {
            assert!(engine().rate(&b, effort(1000), 3, &GO).is_empty());
            assert!(engine().think(&b, effort(1000), 0.0, &GO).is_none());
        }
    }

    /// The engine would declare the win instead of moving; we want moves.
    #[test]
    fn gives_moves_when_a_win_could_be_declared() {
        let b = parse_sfen("KGGSS+R+R+B+B/+P+P+P+P5/9/9/9/9/9/9/4k4 b 2G2S4N4L14P 1").unwrap();
        assert!(dojo_engine::rules::can_declare_win(&to_position(&b).unwrap()));
        assert_eq!(engine().rate(&b, effort(20_000), 3, &GO).len(), 3);
        assert!(engine().think(&b, effort(20_000), 0.0, &GO).unwrap().win_rate() > 0.9);
    }

    #[test]
    fn worse_moves_become_likelier_with_temperature() {
        let mv = parse_usi("7g7f").unwrap();
        let rated = [Rated { mv, score: 50 }, Rated { mv, score: -50 }, Rated { mv, score: -MATE }];
        let calm = weights(&rated, 0.5);
        let loose = weights(&rated, 1.0);
        assert_eq!((calm[0], loose[0]), (1.0, 1.0));
        assert!((loose[1] - (-1.0f32).exp()).abs() < 1e-6 && calm[1] < loose[1]);
        assert!(loose[2] < 1e-9);
    }

    #[test]
    fn a_mate_beats_other_winning_moves() {
        let mv = parse_usi("7g7f").unwrap();
        let rate = |scores: &[i32], t| weights(&scores.iter().map(|&score| Rated { mv, score }).collect::<Vec<_>>(), t);
        // Lv 7 always mates, and at once. Lv 1 usually, but not always.
        let strong = rate(&[MATE, MATE - 2, 9000, 4000], 0.1);
        assert!(strong[1] < 0.001 && strong[2] < 1e-6 && strong[2] == strong[3], "{strong:?}");
        let weak = rate(&[MATE, 9000], 1.2);
        assert!((0.02..0.2).contains(&weak[1]), "{weak:?}");
        // A lost side puts the mate off.
        let lost = rate(&[-9000, 6 - MATE, 2 - MATE], 0.1);
        assert!(lost[0] > lost[1] && lost[1] > 1000.0 * lost[2], "{lost:?}");
    }

    #[test]
    fn plays_a_mate_although_everything_wins() {
        let b = parse_sfen("4k4/9/4P4/9/9/9/9/9/4K4 b 2R2B2G2S 1").unwrap();
        let mut engine = engine();
        for _ in 0..20 {
            let choice = engine.think(&b, effort(20_000), 0.1, &GO).unwrap();
            assert_eq!(format_usi(choice.mv).unwrap(), "G*5b");
        }
    }

    #[test]
    fn rejects_a_damaged_network() {
        assert!(Engine::new(b"not a network").is_err());
    }
}
