#[flutter_rust_bridge::frb(init)]
pub fn init_app() {
    crate::imaging::tune_heap();
    flutter_rust_bridge::setup_default_user_utils();
}

/// Version of the Rust core, shown in the UI as a bridge sanity check.
#[flutter_rust_bridge::frb(sync)]
pub fn core_version() -> String {
    env!("CARGO_PKG_VERSION").to_string()
}
