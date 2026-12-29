mod board;
mod cores;
mod encode;
mod kifu;
mod lan_mdns;
mod mate;
mod mcts;
mod move_index;
mod movegen;
mod nn;
mod opening_book;
mod rules;
mod sfen;
mod types;

#[cfg(test)]
mod parity_tests;
#[cfg(test)]
mod tests;

use std::path::PathBuf;
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};
use std::time::{Duration, Instant};

use godot::prelude::*;

use crate::board::Board;
use crate::encode::encode_position;
use crate::mate::{DEFAULT_NODE_BUDGET, Defense, Solver, flipped};
use crate::mcts::{KeptTree, Searcher, all_legal_moves};
use crate::opening_book::{OpeningBook, format_usi, parse_usi};
use crate::move_index::encode_move;
use crate::nn::NeuralNet;
use crate::rules::{DeclareResult, SennichiteStatus, can_declare_jishogi, detect_sennichite, has_any_legal_move, is_check, is_checkmate, jishogi_points, king_entered, legal_drops, legal_moves_from, pieces_in_opponent_camp};
use crate::sfen::parse_sfen;
use crate::types::{Color, Kind, Move, Square};

struct ShogiCoreExt;

#[gdextension]
unsafe impl ExtensionLibrary for ShogiCoreExt {}

/// Ends a search from another thread. A separate object, because any call to
/// a `ShogiCore` waits until its search is over. For one use: make a new one
/// per search or batch of searches, then there is nothing to reset.
#[derive(GodotClass)]
#[class(init, base=RefCounted)]
pub struct SearchStop {
    flag: Arc<AtomicBool>,
}

#[godot_api]
impl SearchStop {
    #[func]
    fn request(&self) {
        self.flag.store(true, Ordering::Relaxed);
    }

    #[func]
    fn is_requested(&self) -> bool {
        self.flag.load(Ordering::Relaxed)
    }
}

#[derive(GodotClass)]
#[class(base=RefCounted)]
pub struct ShogiCore {
    board: Board,
    nn: Option<NeuralNet>,
    book: OpeningBook,
    /// Win rate (0..1, mover's perspective) of the move the last
    /// `think_sampled` call returned; negative when unknown.
    last_think_win_rate: f64,
    /// Playouts the last think ran, for the log.
    last_think_playouts: u32,
    /// Visits it had carried over from the search before.
    last_think_kept: u32,
    /// The last `think_sampled` search, for the next one to start from.
    kept: Option<KeptTree>,
    /// Set by `set_suggest_threads`.
    suggest_threads: usize,
    /// Set by `stop_with`; ends the searches of this core early.
    stop: Arc<AtomicBool>,
}

#[godot_api]
impl IRefCounted for ShogiCore {
    fn init(_base: Base<RefCounted>) -> Self {
        Self {
            board: Board::default(),
            nn: None,
            book: OpeningBook::default(),
            last_think_win_rate: -1.0,
            last_think_playouts: 0,
            last_think_kept: 0,
            kept: None,
            suggest_threads: 1,
            stop: Arc::default(),
        }
    }
}

#[godot_api]
impl ShogiCore {
    // --- queries ------------------------------------------------------------

    #[func]
    fn to_sfen(&self) -> GString {
        sfen::to_sfen(&self.board).as_str().into()
    }

    #[func]
    fn position_key(&self) -> GString {
        sfen::position_key(&self.board).as_str().into()
    }

    #[func]
    fn side_to_move_gote(&self) -> bool {
        self.board.side_to_move.is_gote()
    }

    #[func]
    fn move_log_size(&self) -> i64 {
        self.board.log.len() as i64
    }

    #[func]
    fn move_log_kifu_lines(&self) -> PackedStringArray {
        let mut arr = PackedStringArray::new();
        for s in kifu::log_to_lines(&self.board) {
            arr.push(&GString::from(s.as_str()));
        }
        arr
    }

    /// Parse a KIF document into the same packed-i32 log shape
    /// `move_log_packed()` produces. Returns an empty array on failure
    /// (caller should treat as "could not parse — show error").
    #[func]
    fn parse_kif_to_packed(&self, text: GString) -> PackedInt32Array {
        let mut out = PackedInt32Array::new();
        match kifu::parse_kif(&text.to_string()) {
            Ok(packed) => {
                for v in packed {
                    out.push(v);
                }
            }
            Err(e) => {
                godot_warn!("parse_kif: {}", e);
            }
        }
        out
    }

    #[func]
    /// `terminator` is the KIF closing line (投了 / 詰み / 千日手 /
    /// 持将棋 / 入玉勝ち), empty for a mid-game 中断 save. `result` is a
    /// free-form outcome written as a `結果：` header when non-empty.
    fn to_kif(
        &self,
        sente_name: GString,
        gote_name: GString,
        started_at: GString,
        terminator: GString,
        result: GString,
    ) -> GString {
        kifu::to_kif(
            &self.board,
            &sente_name.to_string(),
            &gote_name.to_string(),
            &started_at.to_string(),
            &terminator.to_string(),
            &result.to_string(),
        )
        .as_str()
        .into()
    }

    #[func]
    fn move_log_packed(&self) -> PackedInt32Array {
        let mut arr = PackedInt32Array::new();
        for v in kifu::pack_log(&self.board) {
            arr.push(v);
        }
        arr
    }

    /// Reset to the standard starting position and replay each packed move
    /// in turn (with sennichite + check tags). Returns false if any move
    /// fails to apply — caller should `reset_starting()` and treat as a
    /// fresh game.
    #[func]
    fn apply_packed(&mut self, packed: PackedInt32Array) -> bool {
        self.board.reset_starting();
        for i in 0..packed.len() {
            let Some(mv) = kifu::unpack_move(packed.get(i).unwrap_or(0)) else {
                return false;
            };
            // The log comes from a save file or a KIF the player picked,
            // so check full legality, not just `apply_move`'s geometry.
            if !is_legal_quick(&mut self.board, mv) || !self.board.apply_move(mv) {
                return false;
            }
            let was_check = is_check(&self.board, self.board.side_to_move);
            let key = sfen::position_key(&self.board);
            self.board.tag_last_move(was_check, key);
        }
        true
    }

    #[func]
    fn piece_at(&self, file: i64, rank: i64) -> Variant {
        let Some(sq) = board_square(file, rank) else { return Variant::nil() };
        let Some(piece) = self.board.piece_at(sq) else {
            return Variant::nil();
        };
        let mut d = VarDictionary::new();
        d.set("kind", piece.kind as i64);
        d.set("is_gote", piece.color.is_gote());
        d.to_variant()
    }

    #[func]
    fn hand(&self, is_gote: bool) -> VarDictionary {
        let mut d = VarDictionary::new();
        for (&k, &n) in self.board.hand(Color::from_gote(is_gote)) {
            d.set(k as i64, n as i64);
        }
        d
    }

    // --- mutations ----------------------------------------------------------

    #[func]
    fn reset_starting(&mut self) {
        self.board.reset_starting();
    }

    #[func]
    fn clear_board(&mut self) {
        self.board.clear();
    }

    #[func]
    fn place(&mut self, file: i64, rank: i64, kind: i64, is_gote: bool) {
        let Some(k) = kind_from_i64(kind) else { return };
        let Some(sq) = board_square(file, rank) else { return };
        self.board.place(sq, crate::types::Piece::new(k, Color::from_gote(is_gote)));
    }

    #[func]
    fn set_hand_count(&mut self, is_gote: bool, kind: i64, count: i64) {
        let Some(k) = kind_from_i64(kind) else { return };
        // 18 is the most of one kind anyone can hold (all the pawns).
        self.board.set_hand_count(Color::from_gote(is_gote), k, count.clamp(0, 18) as u32);
    }

    #[func]
    fn set_side_to_move_gote(&mut self, is_gote: bool) {
        self.board.side_to_move = Color::from_gote(is_gote);
    }

    #[func]
    fn seal_initial_position(&mut self) {
        self.board.position_counts.clear();
        let key = sfen::position_key(&self.board);
        *self.board.position_counts.entry(key).or_insert(0) += 1;
    }

    #[func]
    fn apply_move(&mut self, move_dict: VarDictionary) -> bool {
        let Some(mv) = dict_to_move(&move_dict) else { return false };
        if !self.board.apply_move(mv) {
            return false;
        }
        let was_check = is_check(&self.board, self.board.side_to_move);
        let key = sfen::position_key(&self.board);
        self.board.tag_last_move(was_check, key);
        true
    }

    // --- USI + legality, for moves from an untrusted source (LAN peer) ------

    /// USI text for a move dictionary (`7g7f`, `2b3a+`, `P*5e`), or "" if
    /// the dictionary isn't a well-formed move.
    #[func]
    fn move_to_usi(&self, move_dict: VarDictionary) -> GString {
        dict_to_move(&move_dict)
            .and_then(format_usi)
            .map(|s| GString::from(s.as_str()))
            .unwrap_or_default()
    }

    /// Move dictionary for USI text, or null on a syntax error. Says
    /// nothing about legality — see `is_legal_move`.
    #[func]
    fn usi_to_move(&self, usi: GString) -> Variant {
        match parse_usi(&usi.to_string()) {
            Some(mv) => move_to_dict(mv).to_variant(),
            None => Variant::nil(),
        }
    }

    /// True only when the move is one of the side to move's fully legal
    /// moves (own king safe, 二歩, 打ち歩詰め, forced promotion). Unlike
    /// `apply_move`, which trusts the tap-driven UI, this is the check
    /// for moves arriving from a peer.
    #[func]
    fn is_legal_move(&mut self, move_dict: VarDictionary) -> bool {
        let Some(mv) = dict_to_move(&move_dict) else { return false };
        all_legal_moves(&mut self.board).contains(&mv)
    }

    #[func]
    fn undo_move(&mut self) -> bool {
        self.board.undo_move()
    }

    // --- rules --------------------------------------------------------------

    #[func]
    fn legal_moves_from(&mut self, file: i64, rank: i64) -> Array<VarDictionary> {
        let Some(sq) = board_square(file, rank) else { return Array::new() };
        let moves = legal_moves_from(&mut self.board, sq);
        moves.into_iter().map(move_to_dict).collect()
    }

    #[func]
    fn legal_drops(&mut self, kind: i64) -> Array<VarDictionary> {
        let Some(k) = kind_from_i64(kind) else { return Array::new() };
        let moves = legal_drops(&mut self.board, k);
        moves.into_iter().map(move_to_dict).collect()
    }

    #[func]
    fn is_check(&self) -> bool {
        is_check(&self.board, self.board.side_to_move)
    }

    #[func]
    fn is_checkmate(&mut self) -> bool {
        is_checkmate(&mut self.board)
    }

    #[func]
    fn has_any_legal_move(&mut self) -> bool {
        has_any_legal_move(&mut self.board)
    }

    #[func]
    fn detect_sennichite(&self) -> GString {
        match detect_sennichite(&self.board) {
            SennichiteStatus::None => "none".into(),
            SennichiteStatus::Draw => "draw".into(),
            SennichiteStatus::SenteLoses => "sente_loses".into(),
            SennichiteStatus::GoteLoses => "gote_loses".into(),
        }
    }

    #[func]
    fn king_entered(&self, is_gote: bool) -> bool {
        king_entered(&self.board, Color::from_gote(is_gote))
    }

    #[func]
    fn jishogi_points(&self, is_gote: bool) -> i64 {
        jishogi_points(&self.board, Color::from_gote(is_gote)) as i64
    }

    #[func]
    fn pieces_in_opponent_camp(&self, is_gote: bool) -> i64 {
        pieces_in_opponent_camp(&self.board, Color::from_gote(is_gote)) as i64
    }

    /// Returns a VarDictionary describing whether `is_gote` may declare
    /// 入玉宣言 win at the current position. Shape:
    ///   { ok: bool,
    ///     reason: String,            # one of: "ok" / "king_not_entered" /
    ///                                #   "in_check" / "insufficient_pieces" /
    ///                                #   "insufficient_points"
    ///     points_have: i64, points_need: i64,    # always populated
    ///     pieces_have: i64, pieces_need: i64 }   # always populated
    #[func]
    fn can_declare_jishogi(&self, is_gote: bool) -> VarDictionary {
        let color = Color::from_gote(is_gote);
        let result = can_declare_jishogi(&self.board, color);
        let mut d = VarDictionary::new();
        let (ok, reason) = match &result {
            DeclareResult::Ok => (true, "ok"),
            DeclareResult::KingNotEntered => (false, "king_not_entered"),
            DeclareResult::InCheck => (false, "in_check"),
            DeclareResult::InsufficientPieces { .. } => (false, "insufficient_pieces"),
            DeclareResult::InsufficientPoints { .. } => (false, "insufficient_points"),
        };
        d.set("ok", ok);
        d.set("reason", reason);
        d.set("points_have", jishogi_points(&self.board, color) as i64);
        d.set("points_need", crate::rules::jishogi_point_threshold(color) as i64);
        d.set("pieces_have", pieces_in_opponent_camp(&self.board, color) as i64);
        d.set("pieces_need", crate::rules::JISHOGI_PIECE_THRESHOLD as i64);
        d
    }

    // --- SFEN import --------------------------------------------------------

    #[func]
    fn load_sfen(&mut self, sfen: GString) -> bool {
        match parse_sfen(&sfen.to_string()) {
            Ok(b) => {
                self.board = b;
                true
            }
            Err(e) => {
                godot_warn!("load_sfen failed: {e}");
                false
            }
        }
    }

    // --- AI -----------------------------------------------------------------

    #[func]
    fn load_model(&mut self, path: GString) -> bool {
        match NeuralNet::load(&PathBuf::from(path.to_string())) {
            Ok(nn) => {
                self.nn = Some(nn);
                self.kept = None;
                true
            }
            Err(e) => {
                godot_warn!("load_model failed: {e}");
                false
            }
        }
    }

    #[func]
    fn has_model(&self) -> bool {
        self.nn.is_some()
    }

    /// Policy-only move suggestions for 先生 (teacher) mode. Runs a single
    /// NN forward pass, softmaxes the policy logits over legal moves, and
    /// returns the top `top_k` as move dicts with an added `score` field
    /// (prior probability, 0..1). Cheap (~few ms) so safe to call on the
    /// main thread. Empty if no model / no legal moves.
    #[func]
    fn suggest_moves(&mut self, top_k: i64) -> Array<VarDictionary> {
        let Some(nn) = self.nn.as_ref() else {
            godot_warn!("suggest_moves called before load_model");
            return Array::new();
        };
        let legal = all_legal_moves(&mut self.board);
        if legal.is_empty() {
            return Array::new();
        }
        let (policy, _value) = match nn.forward(&encode_position(&self.board)) {
            Ok(p) => p,
            Err(e) => {
                godot_warn!("suggest_moves: nn.forward failed: {e}");
                return Array::new();
            }
        };
        let stm = self.board.side_to_move;
        let mut logits: Vec<f32> = legal
            .iter()
            .map(|&mv| {
                let idx = encode_move(mv, stm).unwrap_or(0);
                policy.get(idx).copied().unwrap_or(f32::MIN)
            })
            .collect();
        let m = logits.iter().copied().fold(f32::MIN, f32::max);
        for l in &mut logits {
            *l = (*l - m).exp();
        }
        let sum: f32 = logits.iter().sum();
        if sum > 0.0 {
            for l in &mut logits {
                *l /= sum;
            }
        }
        let mut scored: Vec<(Move, f32)> =
            legal.iter().zip(logits.iter()).map(|(&mv, &p)| (mv, p)).collect();
        scored.sort_by(|a, b| b.1.partial_cmp(&a.1).unwrap_or(std::cmp::Ordering::Equal));
        let k = (top_k.max(1) as usize).min(scored.len());
        let mut out = Array::new();
        for (mv, p) in scored.into_iter().take(k) {
            let mut d = move_to_dict(mv);
            d.set("score", p as f64);
            out.push(&d);
        }
        out
    }

    /// Let `stop` end the searches from now on (`think_sampled` and
    /// `suggest_moves_mcts`): each then returns within about one playout, with
    /// whatever it has. Call it before the search starts.
    #[func]
    fn stop_with(&mut self, stop: Gd<SearchStop>) {
        self.stop = stop.bind().flag.clone();
    }

    /// Positions `suggest_moves_mcts` evaluates at a time from now on (1 at
    /// first), see `search_threads`.
    #[func]
    fn set_suggest_threads(&mut self, threads: i64) {
        self.suggest_threads = threads.clamp(1, 16) as usize;
    }

    /// MCTS-backed move suggestions for 先生 (teacher) mode. Runs a full
    /// search for `playouts` iterations, then returns the top `top_k` root
    /// moves sorted by visit count. Each dict has the same fields as
    /// `legal_moves_from` plus `visits` (i64) and `win_rate` (f64, 0..1 from
    /// the current player's perspective — search-backed, not policy-only).
    /// `time_limit_ms` works as in `think_sampled`.
    /// Blocks for the duration of the search — call from a Godot `Thread`.
    #[func]
    fn suggest_moves_mcts(&mut self, top_k: i64, playouts: i64, time_limit_ms: i64) -> Array<VarDictionary> {
        let Some(nn) = self.nn.as_ref() else {
            godot_warn!("suggest_moves_mcts called before load_model");
            return Array::new();
        };
        let n = playouts.max(1) as u32;
        let k = top_k.max(1) as usize;
        let mut searcher = Searcher::new(nn);
        searcher.stop_on(&self.stop);
        searcher.set_threads(self.suggest_threads);
        // Temperature is irrelevant for suggestions — we only consume the
        // populated tree, not the sampled move.
        let _ = searcher.sample_move(&mut self.board, n, 0.0, time_limit(time_limit_ms));
        let mut out = Array::new();
        for (mv, visits, q) in searcher.top_k_root_children(k) {
            let mut d = move_to_dict(mv);
            d.set("visits", visits as i64);
            let win_rate = ((q + 1.0) / 2.0).clamp(0.0, 1.0) as f64;
            d.set("win_rate", win_rate);
            out.push(&d);
        }
        out
    }

    /// Run MCTS from the current position and return the best move as a
    /// `VarDictionary` (same shape as `legal_moves_from`). Returns `null` if
    /// no model is loaded or the search found no legal moves.
    ///
    /// This is synchronous and will block for the duration of the search.
    /// GDScript is expected to call it from a `Thread` to avoid UI stalls.
    #[func]
    fn think_best_move(&mut self, playouts: i64) -> Variant {
        self.think_sampled(playouts, 0.0, 0, 1)
    }

    /// Load the opening book from a JSON string. Small file (~few KB)
    /// so we hand it across the FFI as content rather than a path —
    /// sidesteps the `res://` extraction dance the ONNX model needs on
    /// Android. Returns true on success; logs the parse error on
    /// failure.
    #[func]
    fn load_opening_book_json(&mut self, json: GString) -> bool {
        match OpeningBook::load_from_str(&json.to_string()) {
            Ok(book) => {
                self.book = book;
                true
            }
            Err(e) => {
                godot_warn!("load_opening_book_json: {}", e);
                false
            }
        }
    }

    /// Try the opening book at the current position. Returns the move
    /// dict on hit, `nil` on miss. Caller falls through to think_best_move.
    #[func]
    fn opening_book_pick(&mut self, temperature: f64) -> Variant {
        // The book itself only checks geometry; a wrong entry must not be
        // played, so fall back to the search instead.
        match self.book.pick(&self.board, temperature.max(0.0) as f32) {
            Some(mv) if all_legal_moves(&mut self.board).contains(&mv) => move_to_dict(mv).to_variant(),
            _ => Variant::nil(),
        }
    }

    #[func]
    fn opening_book_size(&self) -> i64 {
        self.book.len() as i64
    }

    /// MCTS with visit-count sampling. `temperature == 0.0` is greedy
    /// (most-visited root move); larger values flatten the
    /// distribution for weaker / more varied play. The search stops at
    /// `playouts` or after `time_limit_ms`, whichever comes first (0 = no
    /// time limit). Blocks for the duration
    /// of the search — call from a Godot `Thread`.
    ///
    /// `threads`: positions to evaluate at a time, see `search_threads`.
    ///
    /// The search starts from what the last one in this game already found
    /// about the position (`Searcher::resume`); `playouts` come on top.
    #[func]
    fn think_sampled(&mut self, playouts: i64, temperature: f64, time_limit_ms: i64, threads: i64) -> Variant {
        let Some(nn) = self.nn.as_ref() else {
            godot_warn!("think_sampled called before load_model");
            return Variant::nil();
        };
        let mut searcher = Searcher::new(nn);
        searcher.stop_on(&self.stop);
        searcher.set_threads(threads.clamp(1, 16) as usize);
        if let Some(kept) = self.kept.take() {
            searcher.resume(kept, &self.board);
        }
        let n = playouts.max(1) as u32;
        let t = temperature.max(0.0) as f32;
        let picked = searcher.sample_move(&mut self.board, n, t, time_limit(time_limit_ms));
        self.last_think_win_rate = picked
            .and_then(|m| searcher.root_child_q(m))
            .map(|q| ((q + 1.0) / 2.0).clamp(0.0, 1.0) as f64)
            .unwrap_or(-1.0);
        self.last_think_playouts = searcher.playouts_done();
        self.last_think_kept = searcher.visits_kept();
        self.kept = Some(searcher.keep(&self.board));
        match picked {
            Some(m) => move_to_dict(m).to_variant(),
            None => Variant::nil(),
        }
    }

    /// Playouts the last `think_sampled` ran, not counting what it carried
    /// over.
    #[func]
    fn last_think_playouts(&self) -> i64 {
        i64::from(self.last_think_playouts)
    }

    /// Visits the last `think_sampled` carried over from the one before.
    #[func]
    fn last_think_kept(&self) -> i64 {
        i64::from(self.last_think_kept)
    }

    /// Threads worth using for `think_sampled`: the number of fast cores.
    #[func]
    fn search_threads(&self) -> i64 {
        cores::search_threads() as i64
    }

    /// Milliseconds per playout with `threads` threads, measured for about
    /// `time_limit_ms`, for the benchmark. 0 without a model or a legal move.
    #[func]
    fn measure_playout_ms(&mut self, time_limit_ms: i64, threads: i64) -> f64 {
        let Some(nn) = self.nn.as_ref() else { return 0.0 };
        let mut searcher = Searcher::new(nn);
        searcher.set_threads(threads.clamp(1, 16) as usize);
        // The first call also evaluates the root, alone on one thread, which
        // would weigh heavily in a short measurement.
        if searcher.sample_move(&mut self.board, 1, 0.0, None).is_none() {
            return 0.0;
        }
        let before = searcher.playouts_done();
        let started = Instant::now();
        searcher.sample_move(&mut self.board, u32::MAX, 0.0, time_limit(time_limit_ms.max(1)));
        let playouts = searcher.playouts_done() - before;
        started.elapsed().as_secs_f64() * 1000.0 / f64::from(playouts.max(1))
    }

    // --- 詰将棋 -------------------------------------------------------------

    /// Shortest forced mate (every attacker move a check) for the side to
    /// move within `max_plies`. Returns `{plies, unique, solution}`:
    /// `plies` is 0 when there is none (or the search budget ran out),
    /// `unique` is true when exactly one first move mates in that many
    /// plies, and `solution` is the line as move dicts with the
    /// defender's longest replies. `node_budget` caps the search effort
    /// (0 = the default); the puzzle generator passes a small one so it
    /// only keeps mates that are cheap to verify, the hint button the
    /// default.
    #[func]
    fn tsume_solve(&mut self, max_plies: i64, node_budget: i64) -> VarDictionary {
        let mut d = VarDictionary::new();
        let mut solution = Array::<VarDictionary>::new();
        let mut plies = 0i64;
        let mut unique = false;
        let budget = max_plies.clamp(1, 15) as u32;
        let nodes = if node_budget > 0 { node_budget as u64 } else { DEFAULT_NODE_BUDGET };
        if let Some(pv) = Solver::new(nodes).solve(&mut self.board, budget) {
            plies = pv.len() as i64;
            unique = Solver::new(DEFAULT_NODE_BUDGET)
                .count_first_moves(&mut self.board, pv.len() as u32)
                == 1;
            for mv in pv {
                solution.push(&move_to_dict(mv));
            }
        }
        d.set("plies", plies);
        d.set("unique", unique);
        d.set("solution", &solution);
        d
    }

    /// First move of the shortest forced mate within `max_plies`, or
    /// `nil` when there is none. The hint button's query: unlike
    /// `tsume_solve` it skips the uniqueness count, which can cost far
    /// more than finding the mate itself.
    #[func]
    fn tsume_first_move(&mut self, max_plies: i64) -> Variant {
        let budget = max_plies.clamp(1, 15) as u32;
        match Solver::new(DEFAULT_NODE_BUDGET).solve(&mut self.board, budget) {
            Some(pv) if !pv.is_empty() => move_to_dict(pv[0]).to_variant(),
            _ => Variant::nil(),
        }
    }

    /// Judge the attacker move that was just applied in a puzzle, with
    /// `plies_left` plies remaining for the rest of the solution.
    /// Returns `{status, reply}` where status is `"mate"`, `"continue"`
    /// (forced mate remains; `reply` is the defender's longest defence,
    /// not yet applied), `"escaped"` (the defender survives the budget)
    /// or `"not_check"`.
    #[func]
    fn tsume_defense(&mut self, plies_left: i64) -> VarDictionary {
        let mut d = VarDictionary::new();
        let left = plies_left.clamp(0, 15) as u32;
        let status = match Solver::new(DEFAULT_NODE_BUDGET).defense(&mut self.board, left) {
            Defense::NotCheck => "not_check",
            Defense::Mate => "mate",
            Defense::Escaped => "escaped",
            Defense::Continue(reply) => {
                d.set("reply", &move_to_dict(reply));
                "continue"
            }
        };
        d.set("status", status);
        d
    }

    /// SFEN of the current position rotated 180° with colours swapped,
    /// so a problem where 後手 attacks can be shown with the attacker
    /// as 先手 at the bottom.
    #[func]
    fn sfen_flipped(&self) -> GString {
        GString::from(&crate::sfen::to_sfen(&flipped(&self.board)))
    }

    /// How the AI rates the move its last `think_sampled` call returned:
    /// win rate 0..1 from the mover's perspective, search-backed. Returns
    /// a negative number when unknown (no search yet, or the chosen move
    /// was never visited). Drives the opponent portrait's expression.
    #[func]
    fn last_think_win_rate(&self) -> f64 {
        self.last_think_win_rate
    }
}

// --- move <-> dict conversions ---------------------------------------------

fn move_to_dict(mv: Move) -> VarDictionary {
    let mut d = VarDictionary::new();
    match mv {
        Move::Board { from, to, promote } => {
            d.set("from", Vector2i::new(from.file as i32, from.rank as i32));
            d.set("to", Vector2i::new(to.file as i32, to.rank as i32));
            d.set("promote", promote);
        }
        Move::Drop { kind, to } => {
            d.set("drop_kind", kind as i64);
            d.set("to", Vector2i::new(to.file as i32, to.rank as i32));
        }
    }
    d
}

fn dict_to_move(d: &VarDictionary) -> Option<Move> {
    if let Some(v) = d.get("drop_kind") {
        let kind = kind_from_i64(v.try_to::<i64>().ok()?)?;
        let to: Vector2i = d.get("to")?.try_to().ok()?;
        return Some(Move::Drop { kind, to: board_square(to.x as i64, to.y as i64)? });
    }
    let from: Vector2i = d.get("from")?.try_to().ok()?;
    let to: Vector2i = d.get("to")?.try_to().ok()?;
    let promote: bool = d.get("promote").and_then(|v| v.try_to().ok()).unwrap_or(false);
    Some(Move::Board {
        from: board_square(from.x as i64, from.y as i64)?,
        to: board_square(to.x as i64, to.y as i64)?,
        promote,
    })
}

/// Full legality of `mv`, generating only the moved piece's moves (or
/// the dropped kind's drops) rather than every legal move — the replay
/// paths call this once per ply, and the reviewer replays on every tap.
fn is_legal_quick(board: &mut Board, mv: Move) -> bool {
    match mv {
        Move::Board { from, .. } => from.in_bounds() && legal_moves_from(board, from).contains(&mv),
        Move::Drop { kind, .. } => legal_drops(board, kind).contains(&mv),
    }
}

/// A square on the board, or None. Rejects values that a plain `as i8`
/// would wrap onto the board (e.g. 257 → 1).
fn board_square(file: i64, rank: i64) -> Option<Square> {
    let sq = Square::new(i8::try_from(file).ok()?, i8::try_from(rank).ok()?);
    sq.in_bounds().then_some(sq)
}

fn kind_from_i64(kind: i64) -> Option<Kind> {
    Kind::from_u8(u8::try_from(kind).ok()?)
}

/// Search time limit from GDScript; zero or less means none.
fn time_limit(ms: i64) -> Option<Duration> {
    (ms > 0).then(|| Duration::from_millis(ms as u64))
}
