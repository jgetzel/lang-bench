use std::{env, path::PathBuf, process::Command};

fn main() {
    let out = PathBuf::from(env::var("OUT_DIR").unwrap());
    let src = "../io/ffi.c";
    println!("cargo:rerun-if-changed={src}");
    let cc = env::var("CC").unwrap_or_else(|_| "cc".into());
    let ok = |c: &mut Command| assert!(c.status().expect("run the C compiler").success());
    ok(Command::new(&cc).args(["-O2", "-DPLAIN", "-c", src, "-o"]).arg(out.join("ffi.o")));
    ok(Command::new("ar").arg("crs").arg(out.join("libiobenchffi.a")).arg(out.join("ffi.o")));
    println!("cargo:rustc-link-search=native={}", out.display());
    println!("cargo:rustc-link-lib=static=iobenchffi");
}
