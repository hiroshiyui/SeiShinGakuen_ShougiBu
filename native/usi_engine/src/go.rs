//! `go` arguments and how long to think.

use std::time::Duration;

/// Left on the clock for the GUI and the last playout.
const MARGIN_MS: u64 = 300;
/// Share of the remaining main time to use on one move.
const MOVES_TO_GO: u64 = 40;

#[derive(Debug, Default)]
pub struct Go {
    pub infinite: bool,
    pub mate: bool,
    pub nodes: Option<u32>,
    movetime: Option<u64>,
    time: [Option<u64>; 2],
    inc: [u64; 2],
    byoyomi: u64,
}

impl Go {
    pub fn parse(args: &str) -> Self {
        let mut go = Self::default();
        let mut words = args.split_whitespace().peekable();
        while let Some(word) = words.next() {
            match word {
                // Pondering just thinks until `ponderhit` or `stop`.
                "infinite" | "ponder" => go.infinite = true,
                "mate" => go.mate = true,
                "btime" | "wtime" | "binc" | "winc" | "byoyomi" | "movetime" | "nodes" => {
                    let Some(n) = words.next_if(|w| w.parse::<i64>().is_ok()) else { continue };
                    // Some GUIs send a negative clock when the time is up.
                    let n = n.parse::<i64>().unwrap_or(0).max(0) as u64;
                    match word {
                        "btime" => go.time[0] = Some(n),
                        "wtime" => go.time[1] = Some(n),
                        "binc" => go.inc[0] = n,
                        "winc" => go.inc[1] = n,
                        "byoyomi" => go.byoyomi = n,
                        "movetime" => go.movetime = Some(n),
                        _ => go.nodes = Some(n.min(u32::MAX.into()) as u32),
                    }
                }
                _ => {}
            }
        }
        go
    }

    /// `None` = no clock.
    pub fn think_time(&self, gote: bool) -> Option<Duration> {
        if self.infinite {
            return None;
        }
        let side = usize::from(gote);
        let ms = if let Some(ms) = self.movetime {
            ms.saturating_sub(MARGIN_MS)
        } else {
            let main = self.time[side];
            if main.is_none() && self.byoyomi == 0 {
                return None;
            }
            let main = main.unwrap_or(0);
            // Never plan past what is on the clock for this move.
            let extra = self.byoyomi.saturating_add(self.inc[side]);
            let available = main.saturating_add(extra).saturating_sub(MARGIN_MS);
            (main / MOVES_TO_GO).saturating_add(extra).min(available)
        };
        Some(Duration::from_millis(ms.max(1)))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn ms(args: &str, gote: bool) -> Option<u128> {
        Go::parse(args).think_time(gote).map(|d| d.as_millis())
    }

    #[test]
    fn clocks() {
        assert_eq!(ms("btime 0 wtime 0 byoyomi 10000", false), Some(9700));
        assert_eq!(ms("btime 400000 wtime 80000 byoyomi 0", false), Some(10_000));
        assert_eq!(ms("btime 400000 wtime 80000 byoyomi 0", true), Some(2_000));
        assert_eq!(ms("btime 0 wtime 0 binc 5000 winc 5000", false), Some(4_700));
        assert_eq!(ms("movetime 1000", false), Some(700));
        let huge = i64::MAX;
        assert!(ms(&format!("btime {huge} binc {huge} byoyomi {huge}"), false) > Some(1_000_000));
        assert_eq!(ms("btime -50 wtime 0 byoyomi 0", false), Some(1));
    }

    #[test]
    fn no_clock() {
        assert_eq!(ms("infinite", false), None);
        assert_eq!(ms("ponder btime 1000 wtime 1000", false), None);
        assert_eq!(ms("nodes 256", false), None);
        assert_eq!(Go::parse("nodes 256").nodes, Some(256));
        assert!(Go::parse("mate infinite").mate);
    }
}
