//! The memory this build aims at, compiled in.
//!
//! This is the **6 GB / 16 GB edition**: the memory decisions in `victory-gpu`
//! take their defaults from the numbers below instead of the upstream ones,
//! and a texture ceiling applies whether or not the card's DXGI budget would
//! allow more (see `resource::room` in `victory-gpu`). The point is that the numbers
//! live in the binary: a run cannot be starved or overcommitted by a stale
//! environment variable, and the log says which edition produced it.
//!
//! An environment variable still wins over a compiled default, so one run can
//! ask for another value. Nothing here reads the environment by itself:
//! [`summary`] reports both the compiled value and the override in force.
//!
//! `victory budget` prints [`summary`], which is how the launcher's build
//! script proves that the executable it produced carries these numbers.

use std::fmt::Write as _;

/// What this edition was compiled for.
pub const EDITION: &str = "6 GB / 16 GB edition";

/// The card's total, in MB, this edition is built for.
pub const VRAM_TARGET_MB: u64 = 6144;
/// The most this process means to hold on the card, in MB, headroom included.
/// (Windows, the compositor and the driver keep the rest of the 6 GB.)
pub const VRAM_WORKING_MB: u64 = 5632;
/// The PC's total system memory, in MB, this edition is built for.
pub const RAM_TARGET_MB: u64 = 16384;
/// The most this process means to commit, in MB. The rest is Windows and the
/// other windows on the desktop.
pub const RAM_WORKING_MB: u64 = 11264;

/// Bindless copies of textures stop here (`victory_gpu::resource::room`):
/// the hard ceiling this edition puts on the largest VRAM consumer, whatever
/// the card's budget allows.
pub const TEXTURE_CEILING_MB: u64 = 3072;

/// The card's share, in percent, up to which bindless texture copies are made
/// on a card of 8 GiB or less.
pub const TEXTURE_ROOM_PERCENT_SMALL: u64 = 62;
/// Added to the above when levels are given memory on demand (`tiles`).
pub const TEXTURE_ROOM_PERCENT_LEVELS_EXTRA: u64 = 12;
/// The same share on a card with more than 8 GiB (left as upstream).
pub const TEXTURE_ROOM_PERCENT_LARGE: u64 = 90;

/// The card's bytes kept free for render targets the queue does not make.
pub const TARGETS_ROOM_MB_SMALL: u64 = 1024;
/// The most bytes of title-buffer copies that go to the card.
pub const CARD_BUFFERS_MB: u64 = 768;
/// The pages of title memory locked into the PC's memory for raw-address
/// shaders (`inplace`): 1 GiB, not 4.
pub const INPLACE_MB: u64 = 1024;
/// The texture staging ring a frame may use (`draw`).
pub const TEXTURE_STAGE_MB: u64 = 96;
/// The texture bytes one skin-bake draw may bring up (`draw`).
pub const BAKE_SOURCES_MB: u64 = 32;
/// The landing buffers of the second queue (`queue2`).
pub const QUEUE2_LANDING_MB: u64 = 48;
/// The bytes in flight in the card's fetch ring (`host`).
pub const CARD_FETCH_INFLIGHT_MB: u64 = 32;
/// The read-back memory a capture frame may take (`shot`).
pub const SHOT_MB: u64 = 256;
/// The staging buffers kept spare (`texture`).
pub const STAGING_POOL_MB: u64 = 128;
/// The title-buffer snapshots kept for a shader that reads them later
/// (`shadow`).
pub const KEEP_SNAPSHOTS_MB: u64 = 128;
/// The 4 MiB copies of title memory a raw-address shader may number
/// (`memory`): 255 copies, 1020 MB at most, not 1023.
pub const TITLE_MEMORY_COPIES: u32 = 255;
/// The tiles an upload may still give a texture on a full card, in MB, so a
/// level that does not fit shows blurred instead of black.
pub const TILES_SMALL_WHEN_FULL_MB: u64 = 512;

/// The budget has to add up, at compile time: if an edit below pushes the
/// parts over the working set, the build stops here instead of on the card.
const _: () = {
    // The three parts that claim VRAM by themselves.
    assert!(
        TEXTURE_CEILING_MB + CARD_BUFFERS_MB + TARGETS_ROOM_MB_SMALL <= VRAM_WORKING_MB,
        "the 6 GB edition's VRAM parts do not fit its working set"
    );
    assert!(VRAM_WORKING_MB <= VRAM_TARGET_MB);
    assert!(TEXTURE_ROOM_PERCENT_SMALL + TEXTURE_ROOM_PERCENT_LEVELS_EXTRA < 100);
    // The buffers and rings that hold system memory at once.
    assert!(
        INPLACE_MB
            + STAGING_POOL_MB
            + TEXTURE_STAGE_MB
            + BAKE_SOURCES_MB
            + QUEUE2_LANDING_MB
            + CARD_FETCH_INFLIGHT_MB
            + SHOT_MB
            + KEEP_SNAPSHOTS_MB
            + TITLE_MEMORY_COPIES as u64 * 4
            <= RAM_WORKING_MB,
        "the 6 GB edition's RAM parts do not fit its working set"
    );
};

/// Every compiled default an environment variable can still override:
/// (variable, compiled value in MB, what it holds).
const KNOBS: [(&str, u64, &str); 12] = [
    (
        "VICTORY_TEXTURE_BUDGET_MB",
        TEXTURE_CEILING_MB,
        "bindless texture copies (a ceiling in this edition)",
    ),
    (
        "VICTORY_CARD_BUFFERS_MB",
        CARD_BUFFERS_MB,
        "title-buffer copies on the card",
    ),
    (
        "VICTORY_CARD_ROOM_FOR_TARGETS_MB",
        TARGETS_ROOM_MB_SMALL,
        "card bytes kept for render targets",
    ),
    ("VICTORY_INPLACE_MB", INPLACE_MB, "title pages locked in RAM"),
    (
        "VICTORY_TEXTURE_STAGE_MB",
        TEXTURE_STAGE_MB,
        "texture staging a frame",
    ),
    (
        "VICTORY_BAKE_SOURCES_MB",
        BAKE_SOURCES_MB,
        "textures one bake draw uploads",
    ),
    (
        "VICTORY_QUEUE2_LANDING_MB",
        QUEUE2_LANDING_MB,
        "second-queue landing buffers",
    ),
    (
        "VICTORY_CARD_FETCH_INFLIGHT_MB",
        CARD_FETCH_INFLIGHT_MB,
        "card fetch ring in flight",
    ),
    ("VICTORY_SHOT_MB", SHOT_MB, "capture frame read-back"),
    (
        "VICTORY_STAGING_POOL_MB",
        STAGING_POOL_MB,
        "staging buffers kept spare",
    ),
    (
        "VICTORY_KEEP_SNAPSHOTS_MB",
        KEEP_SNAPSHOTS_MB,
        "title-buffer snapshots kept",
    ),
    (
        "VICTORY_TILES_SMALL_WHEN_FULL_MB",
        TILES_SMALL_WHEN_FULL_MB,
        "tiles still given on a full card",
    ),
];

/// The compiled budget, the environment overrides in force, and what each
/// number holds. One string, so a log or a support bundle carries it whole.
pub fn summary() -> String {
    let mut out = String::new();
    let vram_parts = TEXTURE_CEILING_MB + CARD_BUFFERS_MB + TARGETS_ROOM_MB_SMALL;
    let ram_parts = INPLACE_MB
        + STAGING_POOL_MB
        + TEXTURE_STAGE_MB
        + BAKE_SOURCES_MB
        + QUEUE2_LANDING_MB
        + CARD_FETCH_INFLIGHT_MB
        + SHOT_MB
        + KEEP_SNAPSHOTS_MB;
    let _ = writeln!(
        out,
        "{EDITION}: compiled for {VRAM_TARGET_MB} MB of VRAM and {RAM_TARGET_MB} MB of system RAM"
    );
    let _ = writeln!(
        out,
        "  card working set   : {VRAM_WORKING_MB} MB  (textures {TEXTURE_CEILING_MB} + card buffers \
         {CARD_BUFFERS_MB} + targets {TARGETS_ROOM_MB_SMALL} = {vram_parts} MB)"
    );
    let _ = writeln!(
        out,
        "  system working set : {RAM_WORKING_MB} MB  (in place {INPLACE_MB} + staging {STAGING_POOL_MB} \
         + texture stage {TEXTURE_STAGE_MB} + bake {BAKE_SOURCES_MB} + queue2 {QUEUE2_LANDING_MB} + \
         fetch {CARD_FETCH_INFLIGHT_MB} + capture {SHOT_MB} + snapshots {KEEP_SNAPSHOTS_MB} = {ram_parts} MB)"
    );
    let _ = writeln!(
        out,
        "  texture room       : {TEXTURE_ROOM_PERCENT_SMALL} % of the card's budget on 8 GiB or less \
         ({TEXTURE_ROOM_PERCENT_LEVELS_EXTRA} more with levels on demand), {TEXTURE_ROOM_PERCENT_LARGE} % \
         above; hard ceiling {TEXTURE_CEILING_MB} MB"
    );
    let _ = writeln!(
        out,
        "  title memory copies: at most {TITLE_MEMORY_COPIES} ({} MB)",
        u64::from(TITLE_MEMORY_COPIES) * 4
    );
    let _ = writeln!(out, "  compiled defaults (an environment variable still wins):");
    for (name, mb, what) in KNOBS {
        let now = match std::env::var(name) {
            Ok(value) => format!("env={value}"),
            Err(_) => "default".to_owned(),
        };
        let _ = writeln!(out, "    {name:34} {mb:>6} MB  {now:<14} {what}");
    }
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
    fn the_parts_fit_the_working_sets() {
        assert!(TEXTURE_CEILING_MB + CARD_BUFFERS_MB + TARGETS_ROOM_MB_SMALL <= VRAM_WORKING_MB);
        assert!(VRAM_WORKING_MB < VRAM_TARGET_MB);
        assert!(RAM_WORKING_MB < RAM_TARGET_MB);
    }

    #[test]
    fn the_summary_names_the_edition_and_every_knob() {
        let text = summary();
        assert!(text.contains(EDITION));
        for (name, _, _) in KNOBS {
            assert!(text.contains(name), "{name} missing from the summary");
        }
    }
}
