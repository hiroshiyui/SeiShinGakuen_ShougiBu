//! USI (Universal Shogi Interface) front end for the game's AI, so desktop
//! Shogi GUIs and engine-match tools can play against it.
//! Setup and options: docs/usi-engine.md.
//!
//! The rules, search and inference are shogi_core's own source files, so
//! this always plays exactly like the app's search does.

#[allow(dead_code)]
#[path = "../../shogi_core/src/board.rs"]
mod board;
#[allow(dead_code)]
#[path = "../../shogi_core/src/cores.rs"]
mod cores;
#[allow(dead_code)]
#[path = "../../shogi_core/src/encode.rs"]
mod encode;
#[allow(dead_code)]
#[path = "../../shogi_core/src/mcts.rs"]
mod mcts;
#[allow(dead_code)]
#[path = "../../shogi_core/src/move_index.rs"]
mod move_index;
#[allow(dead_code)]
#[path = "../../shogi_core/src/movegen.rs"]
mod movegen;
#[allow(dead_code)]
#[path = "../../shogi_core/src/nn.rs"]
mod nn;
#[allow(dead_code)]
#[path = "../../shogi_core/src/rules.rs"]
mod rules;
#[allow(dead_code)]
#[path = "../../shogi_core/src/sfen.rs"]
mod sfen;
#[allow(dead_code)]
#[path = "../../shogi_core/src/types.rs"]
mod types;
#[allow(dead_code)]
#[path = "../../shogi_core/src/opening_book.rs"]
mod opening_book;

mod go;

use std::io::{BufRead, Write};
use std::path::PathBuf;
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc;
use std::time::{Duration, Instant};

use board::Board;
use go::Go;
use mcts::{KeptTree, Searcher, all_legal_moves};
use nn::NeuralNet;
use opening_book::{format_usi, parse_usi};
use rules::{DeclareResult, can_declare_jishogi, is_check};
use types::Color;

/// Keeps `go infinite` from using up the memory: each playout keeps the
/// legal moves of one position.
const MAX_PLAYOUTS: u32 = 500_000;

/// One line from the GUI, plus the stop flag of the search it starts. The
/// reader thread makes a new flag per `go`, so a `stop` that overtakes
/// the search's start is not lost, and a late one can't hit the next search.
struct Line {
    text: String,
    stop: Arc<AtomicBool>,
}

fn main() {
    let (tx, rx) = mpsc::channel::<Line>();
    std::thread::spawn(move || {
        let mut stop = Arc::new(AtomicBool::new(false));
        for line in std::io::stdin().lock().lines() {
            let Ok(text) = line else { break };
            match text.split_whitespace().next() {
                Some("go") => stop = Arc::new(AtomicBool::new(false)),
                Some("stop" | "ponderhit" | "gameover" | "quit") => stop.store(true, Ordering::Relaxed),
                _ => {}
            }
            let quit = text.trim() == "quit";
            if tx.send(Line { text, stop: stop.clone() }).is_err() || quit {
                return;
            }
        }
        // Input closed: let a search in progress end, then main() too.
        stop.store(true, Ordering::Relaxed);
    });

    let mut engine = Engine::new();
    for line in rx {
        if !engine.handle(&line) {
            break;
        }
    }
}

fn say(line: &str) {
    let mut out = std::io::stdout().lock();
    // A closed pipe means the GUI is gone; stdin ends next.
    let _ = writeln!(out, "{line}");
    let _ = out.flush();
}

struct Engine {
    board: Board,
    /// Why `board` is not the position the GUI asked for, if it isn't.
    position_error: Option<String>,
    nn: Option<NeuralNet>,
    model: PathBuf,
    playouts: u32,
    temperature: f32,
    threads: usize,
    /// The app's habit of carrying on from the last search.
    keep_search: bool,
    kept: Option<KeptTree>,
}

impl Engine {
    fn new() -> Self {
        let mut board = Board::default();
        board.reset_starting();
        Self {
            board,
            position_error: None,
            nn: None,
            model: default_model(),
            playouts: 0,
            temperature: 0.0,
            threads: 1,
            keep_search: false,
            kept: None,
        }
    }

    /// Returns false on `quit`.
    fn handle(&mut self, line: &Line) -> bool {
        let text = line.text.trim();
        let (cmd, rest) = text.split_once(char::is_whitespace).unwrap_or((text, ""));
        match cmd {
            "usi" => {
                say("id name SeiShinGakuen ShougiBu");
                say("id author Hui-Hong You");
                say(&format!("option name EvalFile type filename default {}", self.model.display()));
                say(&format!("option name Playouts type spin default 0 min 0 max {MAX_PLAYOUTS}"));
                say("option name TemperaturePercent type spin default 0 min 0 max 200");
                say("option name Threads type spin default 1 min 1 max 16");
                say("option name KeepSearch type check default false");
                say(&format!("info string this device suits {} search threads", cores::search_threads()));
                say("usiok");
            }
            "isready" => {
                // Without a model there is nothing to play with, so leave
                // `readyok` out: the GUI then reports the engine as failed.
                if self.load_model() {
                    say("readyok");
                }
            }
            "setoption" => self.set_option(rest),
            "position" => match parse_position(rest) {
                Ok(b) => {
                    self.board = b;
                    self.position_error = None;
                }
                Err(e) => {
                    say(&format!("info string bad position: {e}"));
                    self.position_error = Some(e);
                }
            },
            "go" => self.go(rest, &line.stop),
            "quit" => return false,
            _ => {}
        }
        true
    }

    fn load_model(&mut self) -> bool {
        if self.nn.is_none() {
            match NeuralNet::load(&self.model) {
                Ok(nn) => self.nn = Some(nn),
                Err(e) => say(&format!("info string cannot load {}: {e}", self.model.display())),
            }
        }
        self.nn.is_some()
    }

    /// `name <id> value <x>`; the value may contain spaces.
    fn set_option(&mut self, rest: &str) {
        let Some((name, value)) = rest.strip_prefix("name ").and_then(|r| r.split_once(" value ")) else {
            return;
        };
        let value = value.trim();
        match name.trim() {
            "EvalFile" => {
                self.model = PathBuf::from(value);
                self.nn = None;
                self.kept = None;
            }
            "Threads" => self.threads = value.parse().unwrap_or(1).clamp(1, 16),
            "KeepSearch" => {
                self.keep_search = value == "true";
                self.kept = None;
            }
            "Playouts" => self.playouts = value.parse().unwrap_or(0).min(MAX_PLAYOUTS),
            "TemperaturePercent" => self.temperature = value.parse::<u32>().unwrap_or(0).min(200) as f32 / 100.0,
            _ => {}
        }
    }

    fn go(&mut self, args: &str, stop: &AtomicBool) {
        let go = Go::parse(args);
        if go.mate {
            say("checkmate notimplemented");
            return;
        }
        // Playing on in some other position would send an illegal move.
        if self.position_error.is_some() || !self.load_model() {
            wait_if(go.infinite, stop);
            say("bestmove resign");
            return;
        }
        let stm = self.board.side_to_move;
        if can_declare_jishogi(&self.board, stm) == DeclareResult::Ok {
            wait_if(go.infinite, stop);
            say("bestmove win");
            return;
        }
        let limit = go.think_time(stm == Color::Gote);
        let mut playouts = if self.playouts > 0 { self.playouts } else { MAX_PLAYOUTS };
        if let Some(nodes) = go.nodes {
            playouts = playouts.min(nodes.max(1));
        }
        // Nothing would ever end this search: a bare `go` with no option set.
        let limit = if limit.is_none() && !go.infinite && playouts == MAX_PLAYOUTS {
            Some(Duration::from_secs(10))
        } else {
            limit
        };

        let started = Instant::now();
        let nn = self.nn.as_ref().expect("model loaded above");
        let mut searcher = Searcher::new(nn);
        searcher.stop_on(stop);
        searcher.set_threads(self.threads);
        if let Some(kept) = self.kept.take() {
            searcher.resume(kept, &self.board);
        }
        let best = searcher.sample_move(&mut self.board, playouts, self.temperature, limit);
        let usi = best.and_then(format_usi);
        if let (Some(mv), Some(text)) = (best, &usi) {
            let ms = started.elapsed().as_millis().max(1);
            let nodes = searcher.playouts_done();
            let score = searcher.root_child_q(mv).map(|q| format!(" score cp {}", centipawns(q))).unwrap_or_default();
            say(&format!(
                "info time {ms} nodes {nodes} nps {}{score} pv {text}",
                u128::from(nodes) * 1000 / ms
            ));
        }
        if self.keep_search {
            self.kept = Some(searcher.keep(&self.board));
        }
        wait_if(go.infinite, stop);
        say(&format!("bestmove {}", usi.as_deref().unwrap_or("resign")));
    }
}

/// USI forbids answering `go infinite` / `go ponder` before `stop`.
fn wait_if(infinite: bool, stop: &AtomicBool) {
    while infinite && !stop.load(Ordering::Relaxed) {
        std::thread::sleep(Duration::from_millis(5));
    }
}

/// Search value (-1..1) as a GUI score, on the usual scale where 600 is a
/// win rate of about 73 %.
fn centipawns(q: f32) -> i32 {
    let p = ((q + 1.0) / 2.0).clamp(0.001, 0.999);
    (600.0 * (p / (1.0 - p)).ln()).round() as i32
}

/// The repository's model when run from a build in `native/usi_engine`,
/// else `bonanza.onnx` in the current directory.
fn default_model() -> PathBuf {
    let repo = PathBuf::from(concat!(env!("CARGO_MANIFEST_DIR"), "/../../models/bonanza.onnx"));
    repo.canonicalize().unwrap_or_else(|_| PathBuf::from("bonanza.onnx"))
}

/// `startpos [moves …]` or `sfen <4 fields> [moves …]`. Every move must be
/// legal; the first one that isn't rejects the whole position.
fn parse_position(args: &str) -> Result<Board, String> {
    let words: Vec<&str> = args.split_whitespace().collect();
    let split = words.iter().position(|w| *w == "moves").unwrap_or(words.len());
    let mut board = match words[..split].split_first() {
        Some((&"startpos", _)) => {
            let mut b = Board::default();
            b.reset_starting();
            b
        }
        Some((&"sfen", fields)) => {
            let mut b = sfen::parse_sfen(&fields.join(" ")).map_err(|e| e.to_string())?;
            b.position_counts.clear();
            b.position_counts.insert(sfen::position_key(&b), 1);
            b
        }
        _ => return Err("expected startpos or sfen".into()),
    };
    for text in words.iter().skip(split + 1) {
        let mv = parse_usi(text).ok_or_else(|| format!("not a move: {text}"))?;
        if !all_legal_moves(&mut board).contains(&mv) || !board.apply_move(mv) {
            return Err(format!("illegal move: {text}"));
        }
        // As in ShogiCore::apply_move: 千日手 needs the check and the key.
        let check = is_check(&board, board.side_to_move);
        let key = sfen::position_key(&board);
        board.tag_last_move(check, key);
    }
    Ok(board)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::rules::{SennichiteStatus, detect_sennichite};

    #[test]
    fn position_accepts_moves_drops_promotions_and_captures() {
        let b = parse_position("startpos moves 7g7f 3c3d 8h2b+ 3a2b B*5e").unwrap();
        assert_eq!(
            sfen::to_sfen(&b),
            "lnsgkg1nl/1r5s1/pppppp1pp/6p2/4B4/2P6/PP1PPPPPP/7R1/LNSGKGSNL w b 6"
        );
        let same = parse_position(&format!("sfen {}", sfen::to_sfen(&b))).unwrap();
        assert_eq!(sfen::to_sfen(&same), sfen::to_sfen(&b));
    }

    #[test]
    fn position_rejects_illegal_input() {
        for bad in ["startpos moves 7g7e", "startpos moves P*5e", "startpos moves 7g7f+", "startpos moves x", "sfen nonsense", ""] {
            assert!(parse_position(bad).is_err(), "{bad}");
        }
    }

    #[test]
    fn repetition_is_counted_across_moves() {
        let cycle = " 2h3h 8b7b 3h2h 7b8b";
        let b = parse_position(&format!("startpos moves{}", cycle.repeat(3))).unwrap();
        assert!(matches!(detect_sennichite(&b), SennichiteStatus::Draw));
    }

    #[test]
    fn score_is_symmetric() {
        assert_eq!(centipawns(0.0), 0);
        assert_eq!(centipawns(0.5), -centipawns(-0.5));
        assert!(centipawns(1.0) < 10_000);
    }
}
