use std::{env, path::PathBuf, process::Command};

fn main() {
    for key in ["SILVERFIRE_LIB_DIR", "SILVERFIRE_LINK_KIND", "CC", "AR"] {
        println!("cargo:rerun-if-env-changed={key}");
    }
    let kind = env::var("SILVERFIRE_LINK_KIND").unwrap_or_else(|_| "static".into());
    assert!(
        matches!(kind.as_str(), "static" | "dylib"),
        "expected static or dylib"
    );
    let dir = if let Some(dir) = env::var_os("SILVERFIRE_LIB_DIR") {
        let dir = PathBuf::from(dir);
        assert!(dir.is_absolute(), "SILVERFIRE_LIB_DIR must be absolute");
        let lib = dir.join(if kind == "static" {
            "libsilverfire.a"
        } else {
            "libsilverfire.so"
        });
        assert!(lib.is_file(), "missing {}", lib.display());
        println!("cargo:rerun-if-changed={}", lib.display());
        dir
    } else {
        assert_eq!(
            env::var("HOST"),
            env::var("TARGET"),
            "set SILVERFIRE_LIB_DIR to a target build for cross-compilation"
        );
        let src = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../ffi/c");
        for file in [
            "Makefile",
            "src/silverfire_client.c",
            "include/silverfire.h",
            "silverfire.map",
        ] {
            println!("cargo:rerun-if-changed={}", src.join(file).display());
        }
        let out = PathBuf::from(env::var_os("OUT_DIR").unwrap());
        // Always rebuild when Cargo detects a changed compiler or input.
        let status = Command::new("make")
            .current_dir(src)
            .arg("-B")
            .arg(if kind == "static" { "static" } else { "shared" })
            .arg(format!("BUILD_DIR={}", out.display()))
            .status()
            .expect("need make and a full checkout containing ffi/c, or set SILVERFIRE_LIB_DIR");
        assert!(status.success(), "Silverfire C client build failed");
        out
    };
    println!("cargo:rustc-link-search=native={}", dir.display());
    println!("cargo:rustc-link-lib={kind}=silverfire");
}
