//! A no_std component imports no `wasi:*` interface (#796).
//!
//! Instrument: a byte scan of the component for the text `wasi:`. Import
//! names sit in the binary as plain strings, so any wasi import is caught.
//! It over-reports (a `wasi:` string anywhere fails the check), which fails
//! closed. Planted control: the std build of the same component must be
//! reported, or the scan is proven blind.

use std::path::Path;

fn wasm_files(var: &str) -> Vec<String> {
    let v = std::env::var(var).unwrap_or_else(|_| panic!("{var} is not set"));
    let files: Vec<String> = v
        .split_whitespace()
        .filter(|p| p.ends_with(".wasm"))
        .map(String::from)
        .collect();
    assert!(!files.is_empty(), "{var} names no .wasm file: {v:?}");
    files
}

fn wasi_mentions(path: &str) -> usize {
    let bytes = std::fs::read(Path::new(path)).unwrap_or_else(|e| panic!("{path}: {e}"));
    bytes.windows(5).filter(|w| *w == b"wasi:").count()
}

#[test]
fn no_std_components_import_no_wasi() {
    for var in ["NO_STD_WASM", "NO_STD_ASYNC_WASM"] {
        for f in wasm_files(var) {
            assert_eq!(wasi_mentions(&f), 0, "{f} mentions wasi: (std linked?)");
        }
    }
}

#[test]
fn planted_std_component_is_reported() {
    for f in wasm_files("STD_WASM") {
        assert!(wasi_mentions(&f) > 0, "{f}: the std control shows no wasi: import, so the scan is blind");
    }
}
