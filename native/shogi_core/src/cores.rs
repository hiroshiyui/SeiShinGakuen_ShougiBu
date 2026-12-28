//! How many search threads suit this device.
//!
//! Phones mix fast and slow cores. On a Snapdragon 480 (2 fast + 6 slow) the
//! network runs about 4x slower on a slow core, and the search waits for
//! every thread, so a thread that lands on a slow core costs more than it
//! brings. Only the fast cores are counted.

use std::fs;
use std::path::Path;

/// Beyond this the threads mostly repeat each other's work.
const MAX_THREADS: usize = 4;
/// A core counts as fast from this share of the best core's rating. The
/// slow cores of that Snapdragon are rated at 52 %.
const FAST_SHARE: f64 = 0.6;

const CPU_DIR: &str = "/sys/devices/system/cpu";

/// 1 to `MAX_THREADS`; 1 when the device doesn't tell.
pub fn search_threads() -> usize {
    fast_cores(&ratings(Path::new(CPU_DIR))).len().clamp(1, MAX_THREADS)
}

/// Keeps the calling thread on the fast cores until dropped. Left alone,
/// Android ran the threads of a two-thread search on slow cores for a third
/// of the time (50 ms per playout instead of 37). Does nothing when all
/// cores are alike or the system refuses.
pub struct OnFastCores {
    #[cfg(any(target_os = "linux", target_os = "android"))]
    before: Option<libc::cpu_set_t>,
}

#[cfg(any(target_os = "linux", target_os = "android"))]
impl OnFastCores {
    pub fn new() -> Self {
        let all = ratings(Path::new(CPU_DIR));
        let fast = fast_cores(&all);
        if fast.is_empty() || fast.len() == all.len() {
            return Self { before: None };
        }
        // SAFETY: cpu_set_t is a plain bit set, valid when zeroed. Both calls
        // get its real size, and pid 0 means the calling thread.
        unsafe {
            let size = std::mem::size_of::<libc::cpu_set_t>();
            let mut before: libc::cpu_set_t = std::mem::zeroed();
            if libc::sched_getaffinity(0, size, &mut before) != 0 {
                return Self { before: None };
            }
            let mut wanted: libc::cpu_set_t = std::mem::zeroed();
            for id in fast.into_iter().filter(|&id| id < libc::CPU_SETSIZE as usize) {
                libc::CPU_SET(id, &mut wanted);
            }
            let ok = libc::sched_setaffinity(0, size, &wanted) == 0;
            Self { before: ok.then_some(before) }
        }
    }
}

#[cfg(any(target_os = "linux", target_os = "android"))]
impl Drop for OnFastCores {
    fn drop(&mut self) {
        if let Some(before) = &self.before {
            // SAFETY: as above; `before` came from sched_getaffinity.
            unsafe {
                libc::sched_setaffinity(0, std::mem::size_of::<libc::cpu_set_t>(), before);
            }
        }
    }
}

#[cfg(not(any(target_os = "linux", target_os = "android")))]
impl OnFastCores {
    pub fn new() -> Self {
        Self {}
    }
}

/// (core number, rating) of every core; empty when nothing can be read.
fn ratings(dir: &Path) -> Vec<(usize, f64)> {
    // The kernel's own rating first; top speed alone hides that a slow core
    // also does less per tick. PCs only have the latter.
    ["cpu_capacity", "cpufreq/cpuinfo_max_freq"]
        .iter()
        .map(|file| read_ratings(dir, file))
        .find(|r| !r.is_empty())
        .unwrap_or_default()
}

fn read_ratings(dir: &Path, file: &str) -> Vec<(usize, f64)> {
    let Ok(entries) = fs::read_dir(dir) else { return Vec::new() };
    entries
        .flatten()
        .filter_map(|e| {
            // "cpu7", not "cpufreq"
            let id = e.file_name().to_str()?.strip_prefix("cpu")?.parse().ok()?;
            let rating = fs::read_to_string(e.path().join(file)).ok()?.trim().parse().ok()?;
            Some((id, rating))
        })
        .collect()
}

fn fast_cores(ratings: &[(usize, f64)]) -> Vec<usize> {
    let best = ratings.iter().map(|r| r.1).fold(0.0, f64::max);
    ratings.iter().filter(|r| r.1 > 0.0 && r.1 >= best * FAST_SHARE).map(|r| r.0).collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn fast(values: &[f64]) -> Vec<usize> {
        fast_cores(&values.iter().copied().enumerate().collect::<Vec<_>>())
    }

    #[test]
    fn picks_only_the_fast_cores() {
        // Snapdragon 480; prime + big + little; all alike; unreadable.
        assert_eq!(fast(&[533., 533., 533., 533., 533., 533., 1024., 1024.]), [6, 7]);
        assert_eq!(fast(&[325., 325., 325., 325., 828., 828., 828., 1024.]), [4, 5, 6, 7]);
        assert_eq!(fast(&[1024.; 8]).len(), 8);
        assert!(ratings(Path::new("/nonexistent")).is_empty());
        assert!((1..=MAX_THREADS).contains(&search_threads()));
        drop(OnFastCores::new());
    }
}
