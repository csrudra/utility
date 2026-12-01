//! The memory this build aims at, compiled in.
//!
//! This is the **6 GB / 16 GB edition** of VIctory-NVIDIA: the memory decisions
//! take their defaults from the numbers below instead of the fork's own (which
//! were measured on 12 to 32 GB cards), and `victory budget` prints them, so a
//! build that lost its patch is caught before it is installed.
//!
//! What matters most here is [`VRAM_BUDGET_MB`]. This fork sizes the whole
//! separation model from the card's DXGI budget: the texture queue's line, the
//! card copies of title buffers and the room kept for render targets are all
//! shares of it (`host`, `resource`, `shadow`). Capping the budget at 5 GiB is
//! therefore one decision, not four, and it holds whatever the driver reports.
//!
//! An environment variable still wins over a compiled default, so one run can
//! ask for another value. Nothing here reads the environment by itself:
//! [`summary`] reports the compiled value and the override in force.
//!
//! `victory budget` prints [`summary`]; `build-6gb.ps1` runs it on the
//! executable it just built and refuses to install one that does not answer.

use std::fmt::Write as _;

/// What this edition was compiled for.
pub const EDITION: &str = "6 GB / 16 GB edition (VIctory-NVIDIA)";

/// The card's total, in MB, this edition is built for.
pub const VRAM_TARGET_MB: u64 = 6144;
/// The most of the card this process takes as its budget, in MB. The system's
/// DXGI budget on a 6 GiB card is about 5.6 GiB; 5 GiB leaves the compositor
/// and other windows their share, and every other VRAM line is a share of this.
pub const VRAM_BUDGET_MB: u64 = 5120;
/// The PC's total system memory, in MB, this edition is built for.
pub const RAM_TARGET_MB: u64 = 16384;

/// Card bytes the texture sweep leaves free for the driver's own command lists
/// (`VICTORY_TEXTURE_KEEP_FREE_MB`, upstream default 512). A run that reached
/// its budget had the driver refuse a command list and end; on a 5 GiB budget
/// the last stretch needs a little more room than on a big card.
pub const TEXTURE_KEEP_FREE_MB: u64 = 640;
/// The most the ray-tracing arenas of title memory by address may hold on the
/// card (`VICTORY_MEMORY_CARD_MB`, upstream default 4096).
pub const ARENA_CARD_MB: u64 = 3072;
/// The most title memory placed in place at once (`VICTORY_INPLACE_MB`,
/// upstream default 4096). Opening it locks the pages into the PC's memory,
/// which cannot be paged out: 1 GiB, not 4, on a 16 GB PC.
pub const INPLACE_MB: u64 = 1024;
/// Past this many bytes of host texture copies the idle sweep starts letting
/// go (`VICTORY_TEXTURE_SOFT_MB`; the fork's script sets 3000). It never
/// refuses a new copy — that is what turned a scene black at 5000 — so this is
/// the safe knob, and 2560 leaves the separation model room above it.
pub const TEXTURE_SOFT_MB: u64 = 2560;
/// The default scene resolution of `victory play` (`--res`): 1920x1080 upscaled
/// to 2560x1440 instead of a 1440p scene. The F1 menu still changes it per run.
pub const SCENE_RES: &str = "1080to1440";

/// The budget has to add up, at compile time: an edit that does not fit stops
/// the build here instead of on the card.
const _: () = {
    assert!(
        TEXTURE_KEEP_FREE_MB + ARENA_CARD_MB <= VRAM_BUDGET_MB,
        "the 6 GB edition's arena cap and free reserve do not fit its VRAM budget"
    );
    assert!(
        TEXTURE_SOFT_MB + TEXTURE_KEEP_FREE_MB <= VRAM_BUDGET_MB,
        "the texture soft budget leaves no room for the free reserve"
    );
    assert!(VRAM_BUDGET_MB <= VRAM_TARGET_MB);
    assert!(INPLACE_MB < RAM_TARGET_MB);
};

/// Every compiled default an environment variable can still override:
/// (variable, compiled value in MB, what it holds).
const KNOBS: [(&str, u64, &str); 4] = [
    (
        "VICTORY_VRAM_BUDGET_MB",
        VRAM_BUDGET_MB,
        "the card's budget every other VRAM line is a share of",
    ),
    (
        "VICTORY_TEXTURE_KEEP_FREE_MB",
        TEXTURE_KEEP_FREE_MB,
        "card bytes the texture sweep leaves free",
    ),
    (
        "VICTORY_MEMORY_CARD_MB",
        ARENA_CARD_MB,
        "ray-tracing arenas of title memory on the card",
    ),
    ("VICTORY_INPLACE_MB", INPLACE_MB, "title pages locked in RAM"),
];

/// The compiled budget, the overrides in force, and what each number holds.
pub fn summary() -> String {
    let mut out = String::new();
    let _ = writeln!(
        out,
        "{EDITION}: compiled for {VRAM_TARGET_MB} MB of VRAM and {RAM_TARGET_MB} MB of system RAM"
    );
    let _ = writeln!(
        out,
        "  card budget        : {VRAM_BUDGET_MB} MB of the card, whatever the driver reports"
    );
    let _ = writeln!(
        out,
        "                       (the texture line, the card copies of title buffers and the targets' \
         room are shares of this, in the fork's own code)"
    );
    let _ = writeln!(
        out,
        "  kept free          : {TEXTURE_KEEP_FREE_MB} MB for the driver's command lists"
    );
    let _ = writeln!(
        out,
        "  arenas on the card : at most {ARENA_CARD_MB} MB; in place: at most {INPLACE_MB} MB of page-locked RAM"
    );
    let _ = writeln!(
        out,
        "  texture soft budget: {TEXTURE_SOFT_MB} MB (idle copies go past it; no copy is ever refused)"
    );
    let _ = writeln!(out, "  `victory play` scene: {SCENE_RES} (F1 changes it per run)");
    let _ = writeln!(out, "  compiled defaults (an environment variable still wins):");
    for (name, mb, what) in KNOBS {
        let now = match std::env::var(name) {
            Ok(value) => format!("env={value}"),
            Err(_) => "default".to_owned(),
        };
        let _ = writeln!(out, "    {name:34} {mb:>6} MB  {now:<14} {what}");
    }
    let soft = match std::env::var("VICTORY_TEXTURE_SOFT_MB") {
        Ok(value) => format!("env={value}"),
        Err(_) => "default".to_owned(),
    };
    let _ = writeln!(
        out,
        "    {name:34} {mb:>6} MB  {soft:<14} {what}",
        name = "VICTORY_TEXTURE_SOFT_MB",
        mb = TEXTURE_SOFT_MB,
        what = "idle host copies let go"
    );
    out
}

/// Prints [`summary`] on stdout (`victory budget`).
pub fn print_summary() {
    print!("{}", summary());
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_parts_fit_the_budget() {
        assert!(TEXTURE_KEEP_FREE_MB + ARENA_CARD_MB <= VRAM_BUDGET_MB);
        assert!(TEXTURE_SOFT_MB + TEXTURE_KEEP_FREE_MB <= VRAM_BUDGET_MB);
        assert!(VRAM_BUDGET_MB < VRAM_TARGET_MB);
    }

    #[test]
    fn the_summary_names_the_edition_and_every_knob() {
        let text = summary();
        assert!(text.contains(EDITION));
        for (name, _, _) in KNOBS {
            assert!(text.contains(name), "{name} missing from the summary");
        }
        assert!(text.contains("VICTORY_TEXTURE_SOFT_MB"));
        assert!(text.contains(SCENE_RES));
    }
}
