#!/usr/bin/env bash
# Linux only. Install into a private prefix without overwriting existing tools.
set -euo pipefail
lock=$(dirname "$(realpath "$0")")/../toolchain.lock
die() { echo "install-locked-tools: $*" >&2; exit 1; }
pin() {
  awk -F'"' -v section="[$1]" -v key="$2 = " '
    /^\[/ { active = ($0 == section) }
    active && $1 == key && NF == 3 && $2 != "" { value = $2; count++ }
    END { if (count != 1) exit 1; print value }
  ' "$lock" || die "missing or ambiguous [$1] $2"
}
expect() {
  [[ $1 == "$2" ]] || die "$3 expected $2, got $1"
}
if [[ ${1:-} == --versions ]]; then
  for name in node quint; do
    version=$(pin platform "$name")
    [[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "invalid $name version"
    echo "$name=$version"
  done
  exit 0
fi
(( $# >= 2 )) && [[ -n $1 ]] || die "usage: $0 PREFIX {moonbit|z3|cvc5|clang} ..."
arch=$(uname -m)
case "$(uname -s)/$arch" in
  Linux/x86_64)
    z3_arch=x64-glibc-2.43
    z3_sha=fad139a681b8cbf5bb3a26e910238235b4a7a6e4dff592e76dc15321f128740e
    cvc5_arch=x86_64
    cvc5_sha=1627d6a1debbb64d1f7ae3659233d8e14e1ac53db22c1f4e5663da8972ddd6a6 ;;
  Linux/aarch64)
    z3_arch=arm64-glibc-2.38
    z3_sha=ea6cab8160d549d7e558f82f3ab0465ce2abb5d3acb53b2b846c44c02f1b9461
    cvc5_arch=arm64
    cvc5_sha=c45433d352b5ca1af8ccbccd222cc2e2fa4e7b0d83a7a86372e02e2d49883f7e ;;
  *) die "unsupported platform $(uname -s)/$arch" ;;
esac
mkdir -p -- "$1"
prefix=$(realpath "$1")
shift
tmp=$(mktemp -d "$prefix/.install.XXXXXXXX")
trap 'rm -rf "${tmp:?}"' EXIT

verify() {
  [[ $1 =~ ^[0-9a-f]{64}$ ]] || die "invalid hash for $2"
  printf '%s  %s\n' "$1" "$2" | sha256sum -c -
}
fetch() {
  # Build arguments may assert the archive hash, never replace it.
  expect "${4:-$2}" "$2" "$3 archive hash"
  curl -fsSL --retry 3 "$1" -o "$tmp/$3"
  verify "$2" "$tmp/$3"
}
binary() {
  local digest
  digest=$(pin "$1" "${2}binary_sha256_linux_$arch")
  if [[ $arch == aarch64 && $digest == NEEDS-RUN && $1 != moonbit && $1 != moonc-prove ]]; then
    echo "[$1] $arch binary pin pending. Verified archive only." >&2
  else
    verify "$digest" "$3"
  fi
}

install_moonbit() (
  local version url moon_sha core_sha
  version=$(pin moonbit toolchain)
  expect "${MOONBIT_TOOLCHAIN:-$version}" "$version" MoonBit
  expect "$(pin moonbit core)" "$version" core
  expect "$(pin moonc-prove version_string)" "$version" moonc-prove
  moon_sha=$(pin moonbit "archive_sha256_linux_$arch")
  core_sha=$(pin moonbit core_archive_sha256)
  url=${version//+/%2B}
  fetch "https://cli.moonbitlang.com/binaries/$url/moonbit-linux-$arch.tar.gz" "$moon_sha" moon.tgz "${MOONBIT_ARCHIVE_SHA256:-}"
  fetch "https://cli.moonbitlang.com/cores/core-$url.tar.gz" "$core_sha" core.tgz "${MOONBIT_CORE_ARCHIVE_SHA256:-}"
  unset MOON_CORE_OVERRIDE MOON_TOOLCHAIN_ROOT
  export MOON_HOME="$tmp/moon"
  mkdir -p "$MOON_HOME/lib"
  tar -xzf "$tmp/moon.tgz" -C "$MOON_HOME"
  tar -xzf "$tmp/core.tgz" -C "$MOON_HOME/lib"
  ln -sfn moon "$MOON_HOME/bin/moonx"
  find "$MOON_HOME/bin" -type f -exec chmod 0755 {} +
  for exe in moon moonc moonrun; do
    [[ -x $MOON_HOME/bin/$exe ]] || die "missing $exe in MoonBit archive"
    binary moonbit "${exe}_" "$MOON_HOME/bin/$exe"
  done
  binary moonc-prove "" "$MOON_HOME/bin/moonc-prove"
  verify "$(pin moonbit prelude_proof_machine_int_sha256)" "$MOON_HOME/lib/prelude_proof_machine_int/moonbit_builtin_prelude.mlw"
  expect "$(awk -F'"' '/^version = "/ {print $2}' "$MOON_HOME/lib/core/moon.mod")" "$version" "installed core"
  # Core metadata records absolute paths. Build it in the final location.
  mv -T "$MOON_HOME" "$prefix/moon"
  export MOON_HOME="$prefix/moon"
  trap 'mv -T "$MOON_HOME" "$tmp/moon"' EXIT
  export PATH="$MOON_HOME/bin:$PATH"
  expect "$(moon version)" "moon $(pin moonbit moon)" moon
  expect "$(moonc -v)" "$(pin moonbit moonc)" moonc
  expect "$(moonrun --version)" "moonrun $(pin moonbit moonrun)" moonrun
  moon -C "$MOON_HOME/lib/core" bundle --warn-list -a --all
  moon -C "$MOON_HOME/lib/core" bundle --warn-list -a --target wasm-gc --quiet
  # moon ide doc also needs check metadata, which bundle does not produce.
  moon -C "$MOON_HOME/lib/core" check --warn-list -a
  moon version --all
  trap - EXIT
)

install_solver() {
  local tool=$1 version name repo digest extra
  version=$(pin "$tool" version)
  if [[ $tool == z3 ]]; then
    expect "${Z3_VERSION:-$version}" "$version" z3
    repo=Z3Prover/z3 name=z3-$version-$z3_arch digest=$z3_sha extra=${Z3_ARCHIVE_SHA256:-}
  else
    expect "${CVC5_VERSION:-$version}" "$version" cvc5
    repo=cvc5/cvc5 name=cvc5-Linux-$cvc5_arch-static digest=$cvc5_sha extra=${CVC5_ARCHIVE_SHA256:-}
  fi
  fetch "https://github.com/$repo/releases/download/$tool-$version/$name.zip" "$digest" "$tool.zip" "$extra"
  unzip -p "$tmp/$tool.zip" "$name/bin/$tool" > "$tmp/$tool"
  binary "$tool" "" "$tmp/$tool"
  chmod 0755 "$tmp/$tool"
  "$tmp/$tool" --version
  mkdir -p "$prefix/bin"
  ln "$tmp/$tool" "$prefix/bin/$tool"
}

install_clang() {
  [[ $arch == x86_64 ]] || die "no locked LLVM archive for $arch"
  local version major tag archive digest
  version=$(pin clang version)
  expect "$version" "$(pin platform clang)" clang
  major=${version%%.*}
  tag=$(pin clang release_tag)
  archive=$(pin clang archive_linux_x86_64)
  digest=$(pin clang archive_sha256_linux_x86_64)
  fetch "https://github.com/llvm/llvm-project/releases/download/$tag/$archive" "$digest" llvm.tar.xz
  # Install the C/C++ drivers and their built-in headers and runtimes only.
  mkdir "$tmp/llvm"
  tar -xJf "$tmp/llvm.tar.xz" -C "$tmp/llvm" --strip-components=1 --wildcards \
    "*/bin/clang-$major" "*/lib/clang/$major/*"
  binary clang "" "$tmp/llvm/bin/clang-$major"
  ln -s "clang-$major" "$tmp/llvm/bin/clang"
  ln -s "clang-$major" "$tmp/llvm/bin/clang++"
  "$tmp/llvm/bin/clang" --version
  mv -T "$tmp/llvm" "$prefix/llvm"
}

for tool in "$@"; do
  case "$tool" in
    moonbit) dest=$prefix/moon ;;
    clang) dest=$prefix/llvm ;;
    z3|cvc5) dest=$prefix/bin/$tool ;;
    *) die "unknown tool $tool" ;;
  esac
  [[ ! -e $dest && ! -L $dest ]] || die "$dest already exists"
  case "$tool" in
    moonbit) install_moonbit ;;
    clang) install_clang ;;
    *) install_solver "$tool" ;;
  esac
done
