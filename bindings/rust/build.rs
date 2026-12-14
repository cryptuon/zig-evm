// Tells cargo where to find libzigevm. Build it first from the repository
// root with `zig build lib -Doptimize=ReleaseFast`, which installs into
// zig-out/lib. Set ZIGEVM_LIB_DIR to link against a library elsewhere.
use std::env;
use std::path::PathBuf;

fn main() {
    println!("cargo:rerun-if-env-changed=ZIGEVM_LIB_DIR");

    let lib_dir = match env::var("ZIGEVM_LIB_DIR") {
        Ok(dir) => PathBuf::from(dir),
        Err(_) => {
            let manifest = PathBuf::from(env::var("CARGO_MANIFEST_DIR").unwrap());
            manifest.join("..").join("..").join("zig-out").join("lib")
        }
    };

    println!("cargo:rerun-if-changed={}", lib_dir.display());
    println!("cargo:rustc-link-search=native={}", lib_dir.display());
    // Link the static archive so tests and binaries do not need
    // LD_LIBRARY_PATH; it overrides the kind on the #[link] attribute.
    println!("cargo:rustc-link-lib=static=zigevm");
}
