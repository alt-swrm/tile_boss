# Tile Boss

Cut photos into separate prints that read as one picture across the pockets,
gaps and spine of a slip-in photo album. Flutter UI + Rust core.

See [PLAN.md](PLAN.md) for the design and milestones.

## Layout

```
app/             Flutter app (Linux, Android)
rust/tile_core/  Rust core: imaging, layout, geometry, export
```

## Develop

Requirements: Flutter (stable), Rust (stable), `flutter_rust_bridge_codegen` 2.13,
Linux desktop deps (clang, cmake, ninja, libgtk-3-dev).

```sh
cd app
flutter run -d linux                         # Rust is built automatically (cargokit)
flutter_rust_bridge_codegen generate         # after changing rust/tile_core/src/api
flutter test integration_test -d linux

cd ../rust/tile_core
cargo test
cargo run --release --example bench_preview -- photo.jpg 2048
```

## License

[Apache License 2.0](LICENSE). Free for any use, including commercial;
redistributions and derivative works must keep the [NOTICE](NOTICE) file
crediting the author.
