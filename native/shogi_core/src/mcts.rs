//! PUCT MCTS driven by the policy+value network. The tree stays on one
//! thread; with several, positions are evaluated side by side.
//!
//! Simplifications vs. full AlphaZero:
//!   * no transposition sharing (tree only)
//!   * Dirichlet noise at the root only
//!
//! The tree is stored as an arena (`Vec<Node>` + `usize` indices) to sidestep
//! borrow-checker pain with recursive tree mutation.

use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::{Receiver, Sender, channel};
use std::time::{Duration, Instant};

use rand::RngExt;

use crate::board::{Board, LogEntry};
use crate::cores::OnFastCores;
use crate::encode::encode_position;
use crate::move_index::encode_move;
use crate::nn::NeuralNet;
use crate::rules::{SennichiteStatus, detect_sennichite, is_check, legal_drops, legal_moves_from};
use crate::types::{Color, Kind, Move, Square};

const C_PUCT: f32 = 1.5;
/// How much worse than the position itself an untried move is assumed to be,
/// see `first_play_value`. ShogiDojo's search uses the same number.
const FPU_REDUCTION: f32 = 0.25;
const DIRICHLET_ALPHA: f32 = 0.15;
const DIRICHLET_WEIGHT: f32 = 0.25;

#[derive(Clone, Debug)]
struct Child {
    mv: Move,
    node: Option<usize>,
    prior: f32,
}

#[derive(Clone, Debug)]
struct Node {
    n: u32,
    w: f32,
    /// `None` = not yet expanded. Terminal positions expand with an empty
    /// children list and store their deterministic value in `terminal_value`.
    children: Option<Vec<Child>>,
    terminal_value: Option<f32>,
}

impl Node {
    fn new() -> Self {
        Self { n: 0, w: 0.0, children: None, terminal_value: None }
    }
}

pub struct Searcher<'a> {
    nodes: Vec<Node>,
    nn: &'a NeuralNet,
    stop: Option<&'a AtomicBool>,
    threads: usize,
    done: u32,
}

/// A finished search, kept to start the next one from: the opponent's reply
/// is usually a move it already looked at.
pub struct KeptTree {
    nodes: Vec<Node>,
    /// The root's place in the game: moves played, and the position.
    ply: usize,
    key: String,
}

/// A position waiting for the network.
struct Leaf {
    path: Vec<usize>,
    legal: Vec<Move>,
    stm: Color,
    planes: Vec<f32>,
}

type Evaluation = Option<(Vec<f32>, f32)>;

/// Hands positions to an evaluation thread and takes the results back.
struct Worker {
    jobs: Sender<Vec<f32>>,
    results: Receiver<Evaluation>,
}

impl<'a> Searcher<'a> {
    pub fn new(nn: &'a NeuralNet) -> Self {
        let mut nodes = Vec::with_capacity(1024);
        nodes.push(Node::new());
        Self { nodes, nn, stop: None, threads: 1, done: 0 }
    }

    /// Evaluate `threads` positions at a time. The tree itself stays on the
    /// calling thread; nearly all the time goes to the network.
    pub fn set_threads(&mut self, threads: usize) {
        self.threads = threads.max(1);
    }

    /// Continue from an earlier search if `board` comes after it in the same
    /// game. Otherwise the search starts empty, as usual.
    pub fn resume(&mut self, kept: KeptTree, board: &Board) {
        // Ply 0 has no log entry to recognise the game by, and with no move
        // since then the root already carries its noise.
        if kept.ply == 0
            || board.log.len() <= kept.ply
            || board.log[kept.ply - 1].position_key_after() != kept.key
        {
            return;
        }
        let mut root = 0;
        for entry in &board.log[kept.ply..] {
            let mv = match *entry {
                LogEntry::Board { from, to, promoted, .. } => Move::Board { from, to, promote: promoted },
                LogEntry::Drop { kind, to, .. } => Move::Drop { kind, to },
            };
            let children = kept.nodes[root].children.as_ref();
            match children.and_then(|c| c.iter().find(|c| c.mv == mv)).and_then(|c| c.node) {
                Some(idx) => root = idx,
                None => return,
            }
        }
        if kept.nodes[root].terminal_value.is_none() && kept.nodes[root].children.is_some() {
            self.nodes = subtree(kept.nodes, root);
        }
    }

    /// The tree, for `resume` on a later turn. `board` must be the position
    /// that was searched.
    pub fn keep(self, board: &Board) -> KeptTree {
        KeptTree { nodes: self.nodes, ply: board.log.len(), key: crate::sfen::position_key(board) }
    }

    /// End the search early once `flag` is set from another thread. Like
    /// the time limit, it is checked between playouts, after the first.
    pub fn stop_on(&mut self, flag: &'a AtomicBool) {
        self.stop = Some(flag);
    }

    /// Visits this search started with, from `resume`.
    #[allow(dead_code)]
    pub fn visits_kept(&self) -> u32 {
        self.nodes[0].n - self.done
    }

    /// Playouts run by this search, without those it resumed from.
    #[allow(dead_code)]
    pub fn playouts_done(&self) -> u32 {
        self.done
    }

    /// Run `n_playouts` MCTS iterations from the current board state and
    /// pick a root move by sampling from visit counts raised to
    /// `1/temperature`. `temperature == 0.0` → greedy (most-visited).
    /// Higher τ flattens the distribution; τ=1 is proportional to visits.
    /// Gives weaker characters plausible-looking mistakes without retraining.
    ///
    /// `time_limit` ends the search early on slow devices. It is checked
    /// between playouts, and at least one playout always runs, so there is
    /// a visited move to pick.
    pub fn sample_move(
        &mut self,
        board: &mut Board,
        n_playouts: u32,
        temperature: f32,
        time_limit: Option<Duration>,
    ) -> Option<Move> {
        let started = Instant::now();
        // Expand root first so Dirichlet noise can be applied.
        if self.nodes[0].children.is_none() {
            self.expand_root(board)?;
        }
        self.add_root_dirichlet_noise();

        let nn = self.nn;
        std::thread::scope(|scope| {
            let _on_fast_cores = (self.threads > 1).then(OnFastCores::new);
            let workers: Vec<Worker> = (1..self.threads)
                .map(|_| {
                    let (jobs, job_rx) = channel::<Vec<f32>>();
                    let (result_tx, results) = channel();
                    scope.spawn(move || {
                        let _on_fast_cores = OnFastCores::new();
                        for planes in job_rx {
                            if result_tx.send(nn.forward(&planes).ok()).is_err() {
                                break;
                            }
                        }
                    });
                    Worker { jobs, results }
                })
                .collect();
            while self.done < n_playouts {
                self.playouts(board, &workers, n_playouts - self.done);
                if time_limit.is_some_and(|limit| started.elapsed() >= limit)
                    || self.stop.is_some_and(|flag| flag.load(Ordering::Relaxed))
                {
                    break;
                }
            }
        });

        let root = &self.nodes[0];
        let children = root.children.as_ref()?;
        if children.is_empty() {
            return None;
        }

        if temperature <= 1e-6 {
            return children
                .iter()
                .max_by_key(|c| c.node.map(|i| self.nodes[i].n).unwrap_or(0))
                .map(|c| c.mv);
        }

        // visits^(1/τ). Small τ sharpens toward greedy; τ=1 leaves visits as-is.
        let inv_t = 1.0_f32 / temperature;
        let weights: Vec<f64> = children
            .iter()
            .map(|c| sample_weight(c.node.map(|i| self.nodes[i].n).unwrap_or(0), inv_t))
            .collect();
        let sum: f64 = weights.iter().sum();
        if sum <= 0.0 {
            return children.first().map(|c| c.mv);
        }
        let mut rng = rand::rng();
        let r: f64 = rng.random::<f64>() * sum;
        let mut acc = 0.0;
        for (c, w) in children.iter().zip(weights.iter()) {
            acc += *w;
            if r <= acc {
                return Some(c.mv);
            }
        }
        children.last().map(|c| c.mv)
    }

    /// After a search, return up to `k` root children sorted by visit count
    /// (descending). Each entry is `(move, visits, q_from_root_pov)` where
    /// `q ∈ [-1, 1]` is the search-backed value from the root player's
    /// perspective (+1 = winning, -1 = losing). Unvisited children get `q = 0`.
    pub fn top_k_root_children(&self, k: usize) -> Vec<(Move, u32, f32)> {
        let Some(children) = self.nodes[0].children.as_ref() else { return Vec::new() };
        let mut scored: Vec<(Move, u32, f32)> = children
            .iter()
            .map(|c| {
                let (n, q) = match c.node {
                    Some(idx) => {
                        let ch = &self.nodes[idx];
                        // Child's w is from the child's STM (opponent of root).
                        // Negate to express from the root player's perspective.
                        let q = if ch.n == 0 { 0.0 } else { -ch.w / ch.n as f32 };
                        (ch.n, q)
                    }
                    None => (0, 0.0),
                };
                (c.mv, n, q)
            })
            .collect();
        scored.sort_by(|a, b| b.1.cmp(&a.1));
        scored.truncate(k);
        scored
    }

    /// After a search, the search-backed value of root move `mv` from the
    /// root player's perspective (`q ∈ [-1, 1]`). `None` when the move is
    /// not a root child or was never visited.
    pub fn root_child_q(&self, mv: Move) -> Option<f32> {
        let children = self.nodes[0].children.as_ref()?;
        let idx = children.iter().find(|c| c.mv == mv)?.node?;
        let ch = &self.nodes[idx];
        if ch.n == 0 {
            return None;
        }
        // Child's w is from the child's STM; negate for the root player.
        Some(-ch.w / ch.n as f32)
    }

    /// One round: pick a position per thread, evaluate them together, and
    /// back the values up. Runs at least one playout and at most `max`.
    fn playouts(&mut self, board: &mut Board, workers: &[Worker], max: u32) {
        let width = (workers.len() + 1).min(max as usize);
        let mut leaves: Vec<Leaf> = Vec::with_capacity(width);
        // Playouts that end in a finished game need no evaluation, so they
        // don't take up a thread, but they do count.
        for _ in 0..width {
            let (path, moves) = self.descend(board);
            let leaf = path[path.len() - 1];
            // The same position again: a forced line. Evaluate what we have.
            let repeated = leaves.iter().any(|l| l.path.last() == Some(&leaf));
            let found = if repeated { None } else { Some(self.look_at(leaf, board)) };
            let stm = board.side_to_move;
            for _ in 0..moves {
                board.undo_move();
            }
            match found {
                None => break,
                Some(Err(value)) => {
                    self.visit(&path);
                    self.back_up(&path, value);
                }
                Some(Ok((legal, planes))) => {
                    self.visit(&path);
                    if width > 1 {
                        self.add_virtual_loss(&path, 1.0);
                    }
                    leaves.push(Leaf { path, legal, stm, planes });
                }
            }
        }

        for (leaf, worker) in leaves.iter_mut().skip(1).zip(workers) {
            // Fails only if the thread died; recv() then reports it too.
            let _ = worker.jobs.send(std::mem::take(&mut leaf.planes));
        }
        let own = leaves.first().and_then(|leaf| self.nn.forward(&leaf.planes).ok());
        let results: Vec<Evaluation> = std::iter::once(own)
            .chain(workers.iter().take(leaves.len().saturating_sub(1)).map(|w| w.results.recv().ok().flatten()))
            .collect();
        for (leaf, result) in leaves.iter().zip(results) {
            if width > 1 {
                self.add_virtual_loss(&leaf.path, -1.0);
            }
            let value = match result {
                Some((policy, value)) => {
                    let idx = leaf.path[leaf.path.len() - 1];
                    self.nodes[idx].children = Some(build_child_priors(&leaf.legal, &policy, leaf.stm));
                    value
                }
                None => 0.0,
            };
            self.back_up(&leaf.path, value);
        }
    }

    /// Walk from the root to a position that isn't expanded, or is final.
    /// Leaves `board` there; returns the nodes and the number of moves made.
    fn descend(&mut self, board: &mut Board) -> (Vec<usize>, usize) {
        let mut path: Vec<usize> = vec![0];
        let mut cur = 0usize;
        while self.nodes[cur].terminal_value.is_none() {
            // `None` here = not expanded yet.
            let Some(chosen_idx) = self.select_child(cur) else { break };
            let (mv, child_slot) = {
                let c = &self.nodes[cur].children.as_ref().unwrap()[chosen_idx];
                (c.mv, c.node)
            };
            let applied = board.apply_move(mv);
            debug_assert!(applied, "MCTS child move rejected: {mv:?}");
            // Needed by the perpetual-check rule in look_at.
            board.set_last_move_check(is_check(board, board.side_to_move));
            cur = match child_slot {
                Some(idx) => idx,
                None => {
                    let idx = self.push_node();
                    self.nodes[cur].children.as_mut().unwrap()[chosen_idx].node = Some(idx);
                    idx
                }
            };
            path.push(cur);
        }
        let moves = path.len() - 1;
        (path, moves)
    }

    fn visit(&mut self, path: &[usize]) {
        self.done += 1;
        for &idx in path {
            self.nodes[idx].n += 1;
        }
    }

    /// Values alternate sign up the tree: each step flips the perspective to
    /// the ancestor's side to move.
    fn back_up(&mut self, path: &[usize], value_from_leaf_side: f32) {
        let mut v = value_from_leaf_side;
        for &idx in path.iter().rev() {
            self.nodes[idx].w += v;
            v = -v;
        }
    }

    /// Count a pending playout as lost for whoever chose each move, so the
    /// next thread looks elsewhere. A node's value is its own side's, hence
    /// the plus sign.
    fn add_virtual_loss(&mut self, path: &[usize], loss: f32) {
        for &idx in &path[1..] {
            self.nodes[idx].w += loss;
        }
    }

    /// Is the game over here (`Err` with the value for the side to move), or
    /// does the position need the network (`Ok` with its moves and input)?
    fn look_at(&mut self, idx: usize, board: &mut Board) -> Result<(Vec<Move>, Vec<f32>), f32> {
        if let Some(value) = self.nodes[idx].terminal_value {
            return Err(value);
        }
        // 千日手 inside the tree: a fourth repetition ends the game, as a
        // draw or as a loss for the side that kept giving check. Without
        // this the AI could repeat a checking line into a forfeit.
        let repetition = match detect_sennichite(board) {
            SennichiteStatus::None => None,
            SennichiteStatus::Draw => Some(0.0),
            SennichiteStatus::SenteLoses => Some(if board.side_to_move == Color::Sente { -1.0 } else { 1.0 }),
            SennichiteStatus::GoteLoses => Some(if board.side_to_move == Color::Gote { -1.0 } else { 1.0 }),
        };
        let legal = if repetition.is_none() { all_legal_moves(board) } else { Vec::new() };
        if legal.is_empty() {
            // No legal moves: a checkmated side loses from its POV.
            let terminal = repetition.unwrap_or(if is_check(board, board.side_to_move) { -1.0 } else { 0.0 });
            self.nodes[idx].children = Some(Vec::new());
            self.nodes[idx].terminal_value = Some(terminal);
            return Err(terminal);
        }
        Ok((legal, encode_position(board)))
    }

    /// `None` when the network fails, so there is nothing to search with.
    fn expand_root(&mut self, board: &mut Board) -> Option<()> {
        if let Ok((legal, planes)) = self.look_at(0, board) {
            let (policy, _) = self.nn.forward(&planes).ok()?;
            self.nodes[0].children = Some(build_child_priors(&legal, &policy, board.side_to_move));
        }
        Some(())
    }

    fn select_child(&self, node_idx: usize) -> Option<usize> {
        let node = &self.nodes[node_idx];
        let children = node.children.as_ref()?;
        if children.is_empty() {
            return None;
        }
        let mut sum_n = 0;
        let mut tried_prior = 0.0;
        for c in children {
            let n = c.node.map_or(0, |i| self.nodes[i].n);
            if n > 0 {
                sum_n += n;
                tried_prior += c.prior;
            }
        }
        let sqrt_sum = (sum_n as f32).max(1.0).sqrt();
        // No penalty at the root: it would cancel the Dirichlet noise, which
        // is there to get unlikely moves tried.
        let reduction = if node_idx == 0 { 0.0 } else { FPU_REDUCTION };
        let untried_q = first_play_value(node, tried_prior, reduction);
        let mut best_idx = 0usize;
        let mut best_score = f32::NEG_INFINITY;
        for (i, c) in children.iter().enumerate() {
            let (n_c, q_c) = match c.node {
                Some(idx) => {
                    let ch = &self.nodes[idx];
                    let q = if ch.n == 0 { untried_q } else { -ch.w / ch.n as f32 };
                    (ch.n, q)
                }
                None => (0, untried_q),
            };
            let u = C_PUCT * c.prior * sqrt_sum / (1.0 + n_c as f32);
            let score = q_c + u;
            if score > best_score {
                best_score = score;
                best_idx = i;
            }
        }
        Some(best_idx)
    }

    fn push_node(&mut self) -> usize {
        self.nodes.push(Node::new());
        self.nodes.len() - 1
    }

    fn add_root_dirichlet_noise(&mut self) {
        let Some(children) = self.nodes[0].children.as_mut() else { return };
        if children.is_empty() {
            return;
        }
        let mut rng = rand::rng();
        let noise: Vec<f32> = (0..children.len())
            .map(|_| sample_gamma(&mut rng, DIRICHLET_ALPHA))
            .collect();
        let sum: f32 = noise.iter().sum();
        if sum <= 0.0 {
            return;
        }
        for (c, g) in children.iter_mut().zip(noise.iter()) {
            let dirichlet = g / sum;
            c.prior = (1.0 - DIRICHLET_WEIGHT) * c.prior + DIRICHLET_WEIGHT * dirichlet;
        }
    }
}

/// The value to assume for a move nobody has tried yet, for the side to move
/// ("First Play Urgency").
///
/// Assuming 0, a draw, goes wrong in a lost position: next to tried moves at
/// -0.8, every untried one looks like a rescue, and the search spends its
/// playouts trying them all. So start from the value of the position itself,
/// and take off more the more of the policy's favourites have been tried.
fn first_play_value(node: &Node, tried_prior: f32, reduction: f32) -> f32 {
    let value = if node.n == 0 { 0.0 } else { node.w / node.n as f32 };
    value - reduction * tried_prior.sqrt()
}

/// Sampling weight of a root child with `visits` visits: `visits^(1/τ)`.
/// A move the search never looked at gets 0, so temperature only ever
/// chooses among examined moves (ADR-0011).
fn sample_weight(visits: u32, inv_t: f32) -> f64 {
    if visits == 0 {
        return 0.0;
    }
    (visits as f32).powf(inv_t) as f64
}

fn build_child_priors(legal: &[Move], policy_logits: &[f32], stm: Color) -> Vec<Child> {
    // Softmax over only the legal moves' logits — the net's tensor is dense
    // but we only care about legal indices.
    let mut logits = Vec::with_capacity(legal.len());
    for &mv in legal {
        let idx = encode_move(mv, stm).unwrap_or(0);
        logits.push(policy_logits.get(idx).copied().unwrap_or(f32::MIN));
    }
    let m = logits.iter().copied().fold(f32::MIN, f32::max);
    let mut exps: Vec<f32> = logits.iter().map(|&l| (l - m).exp()).collect();
    let sum: f32 = exps.iter().sum();
    if sum > 0.0 {
        for e in &mut exps {
            *e /= sum;
        }
    } else {
        let uniform = 1.0 / legal.len() as f32;
        exps.iter_mut().for_each(|e| *e = uniform);
    }
    legal
        .iter()
        .zip(exps.iter())
        .map(|(&mv, &p)| Child { mv, node: None, prior: p })
        .collect()
}

pub fn all_legal_moves(board: &mut Board) -> Vec<Move> {
    let side = board.side_to_move;
    let mut out = Vec::new();
    for r in 1..=9i8 {
        for f in 1..=9i8 {
            let sq = Square::new(f, r);
            if let Some(p) = board.piece_at(sq) {
                if p.color == side {
                    out.extend(legal_moves_from(board, sq));
                }
            }
        }
    }
    let mut kinds: Vec<Kind> = board.hand(side).keys().copied().collect();
    // HashMap order is random; sort so the move order (and greedy
    // tie-breaks) is reproducible.
    kinds.sort_by_key(|k| *k as u8);
    for k in kinds {
        out.extend(legal_drops(board, k));
    }
    out
}

// --- Gamma(α, 1) via Marsaglia-Tsang for α >= 1, fallback sqrt trick for α < 1
fn sample_gamma<R: RngExt + ?Sized>(rng: &mut R, alpha: f32) -> f32 {
    if alpha >= 1.0 {
        return sample_gamma_geq1(rng, alpha);
    }
    let g = sample_gamma_geq1(rng, alpha + 1.0);
    let u: f32 = rng.random();
    g * u.powf(1.0 / alpha)
}

fn sample_gamma_geq1<R: RngExt + ?Sized>(rng: &mut R, alpha: f32) -> f32 {
    let d = alpha - 1.0 / 3.0;
    let c = 1.0 / (9.0 * d).sqrt();
    loop {
        let (x, v) = loop {
            let x: f32 = sample_standard_normal(rng);
            let v = 1.0 + c * x;
            if v > 0.0 {
                break (x, v);
            }
        };
        let v = v * v * v;
        let u: f32 = rng.random();
        if u < 1.0 - 0.0331 * x.powi(4) {
            return d * v;
        }
        if u.ln() < 0.5 * x * x + d * (1.0 - v + v.ln()) {
            return d * v;
        }
    }
}

/// The part of the tree below `root`, with `root` first.
fn subtree(mut nodes: Vec<Node>, root: usize) -> Vec<Node> {
    let take = |nodes: &mut Vec<Node>, idx: usize| std::mem::replace(&mut nodes[idx], Node::new());
    let mut out = vec![take(&mut nodes, root)];
    let mut i = 0;
    while i < out.len() {
        let mut children = out[i].children.take();
        for child in children.iter_mut().flatten() {
            if let Some(idx) = child.node {
                child.node = Some(out.len());
                out.push(take(&mut nodes, idx));
            }
        }
        out[i].children = children;
        i += 1;
    }
    out
}

fn sample_standard_normal<R: RngExt + ?Sized>(rng: &mut R) -> f32 {
    // Box-Muller
    let u1: f32 = rng.random_range(1e-9..1.0);
    let u2: f32 = rng.random();
    (-2.0 * u1.ln()).sqrt() * (2.0 * std::f32::consts::PI * u2).cos()
}

#[cfg(test)]
mod tests {
    use std::path::Path;
    use std::sync::atomic::AtomicBool;
    use std::time::Duration;

    use super::{Child, Node, Searcher, first_play_value, sample_weight};
    use crate::board::Board;
    use crate::nn::NeuralNet;
    use crate::opening_book::{format_usi, parse_usi};
    use crate::rules::is_check;
    use crate::sfen::{parse_sfen, position_key};

    #[test]
    fn time_limit_stops_the_search_but_still_gives_a_move() {
        let model = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../models/bonanza.onnx");
        let nn = NeuralNet::load(&model).expect("load model");
        let mut board =
            parse_sfen("lnsgkgsnl/1r5b1/ppppppppp/9/9/9/PPPPPPPPP/1B5R1/LNSGKGSNL b - 1").unwrap();
        let mut limited = Searcher::new(&nn);
        assert!(limited.sample_move(&mut board, 1_000_000, 0.0, Some(Duration::ZERO)).is_some());
        assert_eq!(limited.nodes[0].n, 1);
        let flag = AtomicBool::new(true);
        let mut stopped = Searcher::new(&nn);
        stopped.stop_on(&flag);
        assert!(stopped.sample_move(&mut board, 1_000_000, 0.0, None).is_some());
        assert_eq!(stopped.playouts_done(), 1);
        let mut unlimited = Searcher::new(&nn);
        assert!(unlimited.sample_move(&mut board, 3, 0.0, None).is_some());
        assert_eq!(unlimited.nodes[0].n, 3);
    }

    fn position(moves: &str) -> Board {
        let mut board = Board::default();
        for usi in moves.split_whitespace() {
            assert!(board.apply_move(parse_usi(usi).unwrap()));
            let check = is_check(&board, board.side_to_move);
            let key = position_key(&board);
            board.tag_last_move(check, key);
        }
        board
    }

    /// Every node's visits are its children's plus the one that expanded it,
    /// and no virtual loss is left behind.
    fn assert_consistent(s: &Searcher, root_expansions: u32) {
        for (i, node) in s.nodes.iter().enumerate() {
            assert!(node.w.abs() <= node.n as f32 + 1e-3, "node {i}: w {} n {}", node.w, node.n);
            let Some(children) = node.children.as_ref().filter(|c| !c.is_empty()) else { continue };
            let below: u32 = children.iter().filter_map(|c| c.node).map(|c| s.nodes[c].n).sum();
            assert_eq!(node.n, below + if i == 0 { root_expansions } else { 1 }, "node {i}");
        }
    }

    #[test]
    fn threads_and_resuming_keep_the_tree_sound() {
        let model = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../models/bonanza.onnx");
        let nn = NeuralNet::load(&model).expect("load model");
        let mut board = position("7g7f 3c3d");
        let before = crate::sfen::to_sfen(&board);
        let mut first = Searcher::new(&nn);
        first.set_threads(3);
        assert!(first.sample_move(&mut board, 40, 0.0, None).is_some());
        assert_eq!(first.playouts_done(), 40);
        assert_eq!(crate::sfen::to_sfen(&board), before);
        assert_consistent(&first, 0);

        // Follow the most visited line for two moves and carry on there.
        let mut line = String::from("7g7f 3c3d");
        let mut idx = 0;
        for _ in 0..2 {
            let best = first.nodes[idx].children.as_ref().unwrap().iter()
                .max_by_key(|c| c.node.map_or(0, |n| first.nodes[n].n)).unwrap().clone();
            line = format!("{line} {}", format_usi(best.mv).unwrap());
            idx = best.node.unwrap();
        }
        let kept_visits = first.nodes[idx].n;
        assert!(kept_visits > 1);
        let kept = first.keep(&board);
        let mut later = position(&line);
        let mut second = Searcher::new(&nn);
        second.resume(kept, &later);
        assert_eq!(second.nodes[0].n, kept_visits);
        assert_consistent(&second, 1);
        assert!(second.sample_move(&mut later, 10, 0.0, None).is_some());
        assert_eq!((second.playouts_done(), second.visits_kept()), (10, kept_visits));
        assert_consistent(&second, 1);

        // Another game, or the same position again: start empty.
        let kept = second.keep(&later);
        let mut other = Searcher::new(&nn);
        other.resume(kept, &position("2g2f 8c8d 2f2e 8d8e 7g7f 4a3b"));
        assert_eq!(other.nodes.len(), 1);
        assert!(other.sample_move(&mut later, 2, 0.0, None).is_some());
        let kept = other.keep(&later);
        let mut again = Searcher::new(&nn);
        again.resume(kept, &later);
        assert_eq!(again.nodes.len(), 1);
    }

    #[test]
    fn first_play_value_follows_the_position() {
        let node = |n, w| Node { n, w, ..Node::new() };
        assert_eq!(first_play_value(&node(0, 0.0), 0.0, 0.25), 0.0);
        assert_eq!(first_play_value(&node(4, -2.0), 0.0, 0.25), -0.5);
        assert_eq!(first_play_value(&node(4, -2.0), 0.64, 0.25), -0.7);
        assert_eq!(first_play_value(&node(4, 2.0), 0.64, 0.0), 0.5);
    }

    /// In a lost position, stay with the move the policy likes instead of
    /// trying every unlikely one.
    #[test]
    fn a_lost_position_does_not_make_untried_moves_attractive() {
        let model = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../models/bonanza.onnx");
        let nn = NeuralNet::load(&model).expect("load model");
        let mut s = Searcher::new(&nn);
        let child = |usi, prior, node| Child { mv: parse_usi(usi).unwrap(), node, prior };
        // Node 1 is worth -0.8 for its side; its likely move was tried twice.
        s.nodes.push(Node {
            n: 3,
            w: -2.4,
            children: Some(vec![child("7g7f", 0.9, Some(2)), child("9g9f", 0.02, None)]),
            terminal_value: None,
        });
        s.nodes.push(Node { n: 2, w: 1.6, ..Node::new() });
        assert_eq!(s.select_child(1), Some(0));
        // An untried move the policy likes still gets its turn.
        s.nodes[1].children = Some(vec![child("7g7f", 0.3, Some(2)), child("2g2f", 0.6, None)]);
        assert_eq!(s.select_child(1), Some(1));
    }

    #[test]
    fn unvisited_moves_are_never_sampled() {
        assert_eq!(sample_weight(0, 1.0 / 1.2), 0.0);
        assert_eq!(sample_weight(0, 2.0), 0.0);
    }

    #[test]
    fn visited_moves_are_weighted_by_visits() {
        assert_eq!(sample_weight(1, 2.0), 1.0);
        assert_eq!(sample_weight(4, 1.0), 4.0);
        assert_eq!(sample_weight(3, 2.0), 9.0);
    }
}
