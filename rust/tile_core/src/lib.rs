//! tile_core — image pipeline and layout geometry for Tile Boss.
//!
//! `imaging` (and later `layout`, `geometry`, `export`) hold pure Rust logic
//! that is unit-tested on its own. `api` is the thin surface exposed to
//! Flutter via flutter_rust_bridge.

pub mod api;
pub mod browse;
pub mod compose;
pub mod export;
mod frb_generated;
pub mod geometry;
pub mod imaging;
pub mod layout;
