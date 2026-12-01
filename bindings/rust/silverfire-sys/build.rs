use std::env;
use std::path::PathBuf;

fn main() {
    println!("cargo:rerun-if-env-changed=SILVERFIRE_LIB_DIR");
    println!("cargo:rerun-if-env-changed=SILVERFIRE_LINK_KIND");

    if let Ok(dir) = env::var("SILVERFIRE_LIB_DIR") {
        println!("cargo:rustc-link-search=native={dir}");
    } else if let Ok(manifest_dir) = env::var("CARGO_MANIFEST_DIR") {
        let manifest_path = PathBuf::from(manifest_dir);
        let default_build_dir = manifest_path.join("../../../ffi/c/build");
        let fallback_c_dir = manifest_path.join("../../../ffi/c");
        if default_build_dir.exists() {
            println!(
                "cargo:rustc-link-search=native={}",
                default_build_dir.display()
            );
        } else if fallback_c_dir.exists() {
            println!(
                "cargo:rustc-link-search=native={}",
                fallback_c_dir.display()
            );
        }
    }

    let kind = env::var("SILVERFIRE_LINK_KIND").unwrap_or_else(|_| "static".to_string());
    if kind == "dylib" {
        println!("cargo:rustc-link-lib=dylib=silverfire");
    } else {
        println!("cargo:rustc-link-lib=static=silverfire");
    }
}
