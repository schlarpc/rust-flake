# rust-flake - Agent Documentation

This document provides technical guidance for AI agents working on this Rust + Nix codebase.

## Quick Reference

| Task | Command |
|------|---------|
| Build (debug) | `cargo build` |
| Build (release) | `cargo build --release` |
| Run | `cargo run` |
| Test | `cargo nextest run` |
| Lint | `cargo clippy --all-targets` |
| Format | `cargo fmt` |
| Format check | `cargo fmt --check` |
| Coverage | `cargo llvm-cov nextest` |
| Nix build | `nix build` |
| Nix check all | `nix flake check` |
| Windows cross-build (Nix) | `nix build .#windows` |
| Windows cross-build (cargo) | `cargo xwin build --release --target x86_64-pc-windows-msvc` |

## Build System

### Nix (flake.nix)

The project uses Nix flakes with Crane for Rust builds.

**Key inputs:**
- `nixpkgs` - Package repository
- `rust-overlay` (oxalica) - Rust toolchain provider
- `crane` - Rust-aware Nix build library
- `systems` (nix-systems/default) - Multi-platform support

**Outputs:**
- `packages.${system}.default` - Production binary
- `packages.${system}.windows` - Windows binary cross-compiled for x86_64-pc-windows-msvc
- `devShells.${system}.default` - Development environment
- `checks.${system}.*` - CI checks (build, clippy, fmt, test, coverage)

**Build caching:** Crane splits dependency compilation (`buildDepsOnly`) from source compilation (`buildPackage`). Dependencies are cached separately, so source-only changes rebuild quickly.

### Cargo (Cargo.toml)

Standard Cargo project with these conventions:
- Production deps in `[dependencies]`
- Test/dev-only deps in `[dev-dependencies]`
- Lints configured in `[lints.rust]` and `[lints.clippy]`

## File Locations

| Purpose | Location |
|---------|----------|
| Main entry point | `src/main.rs` |
| Package manifest | `Cargo.toml` |
| Locked deps | `Cargo.lock` |
| Nix flake | `flake.nix` |
| Rust toolchain pin | `rust-toolchain.toml` |
| Format config | `rustfmt.toml` |
| Cargo config | `.cargo/config.toml` |

## Code Style

### Formatting
Configured in `rustfmt.toml`. Run `cargo fmt` before committing.

Key settings:
- Max line width: 100
- Spaces, not tabs (4 spaces)
- Imports grouped: std, external, crate

### Linting
Clippy lints configured in `Cargo.toml` under `[lints.clippy]`.

Current policy: `all = "warn"` with pedantic/nursery disabled.

To check: `cargo clippy --all-targets`
To fix: `cargo clippy --all-targets --fix --allow-dirty`

## Testing

### Unit Tests
Located in `#[cfg(test)] mod tests` blocks within source files.

```bash
# Fast parallel execution
cargo nextest run

# With coverage
cargo llvm-cov nextest

# HTML coverage report
cargo llvm-cov nextest --html
# Output: target/llvm-cov/html/index.html
```

### Writing Tests
```rust
#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_example() {
        assert_eq!(function_to_test(input), expected);
    }
}
```

## Adding Dependencies

### Production Dependencies
```bash
cargo add <crate-name>
```
Or edit `Cargo.toml` under `[dependencies]`.

### Dev-Only Dependencies
```bash
cargo add --dev <crate-name>
```
Or edit `Cargo.toml` under `[dev-dependencies]`.

After adding dependencies, run `cargo build` to update `Cargo.lock`.

## Nix-Specific Notes

### Entering Dev Shell
The dev shell provides all tools (rust-analyzer, clippy, rustfmt, cargo-nextest, cargo-llvm-cov, bacon, cargo-edit, cargo-audit, cargo-expand).

```bash
# With direnv (auto-activates)
direnv allow

# Manual
nix develop
```

### Building with Nix
```bash
# Build package
nix build

# Binary located at
./result/bin/rust-flake

# Check all CI conditions
nix flake check
```

### Updating Nix Inputs
```bash
# Update all
nix flake update

# Update specific input
nix flake lock --update-input rust-overlay
```

### Cross-compiling to Windows

The flake supports cross-compiling to `x86_64-pc-windows-msvc` two ways:

```bash
# Pure Nix build (output: ./result/bin/rust-flake.exe)
nix build .#windows

# From the dev shell, via cargo-xwin (downloads CRT/SDK to ~/.cache/cargo-xwin on first use)
cargo xwin build --release --target x86_64-pc-windows-msvc
```

How it works:
- The target is declared in `rust-toolchain.toml` (`targets`), so both Nix and rustup
  toolchains include the Windows std library.
- The Nix build can't use cargo-xwin's downloader (no network in the sandbox), so the
  MSVC CRT + Windows SDK come from a fixed-output derivation in `flake.nix` that runs
  `xwin splat` with pinned `--crt-version`/`--sdk-version`. Linking uses `lld-link`;
  `clang-cl`/`llvm-lib` are wired up for crates with C dependencies.
- To bump the pinned CRT/SDK versions: check availability with
  `nix run nixpkgs#xwin -- --accept-license --temp list`, update the versions in
  `flake.nix`, set `outputHash = pkgs.lib.fakeHash`, build, and copy the real hash
  from the mismatch error.
- Windows binaries can't run on the build host, so tests are skipped (`doCheck = false`).
  To run the .exe locally, use wine (not included in the dev shell).

### Rust Toolchain

The Rust version is pinned in `rust-toolchain.toml` (single source of truth).
Nix reads it via `rust-bin.fromRustupToolchainFile`, so the exact build stays
reproducible through `rust-overlay` in `flake.lock`; bare `rustup` users get the
same version. `nix flake update` does NOT change the Rust version — to upgrade,
bump `channel` in `rust-toolchain.toml` and commit.

Note: flakes only see git-tracked files, so a new/edited `rust-toolchain.toml`
must be `git add`-ed before `nix build`/`nix develop` will pick it up.

## CI Checks

The flake defines these checks in `checks.${system}`:

| Check | Purpose |
|-------|---------|
| `build` | Compile the package |
| `clippy` | Lint with --deny warnings |
| `fmt` | Verify formatting |
| `test` | Run test suite via nextest |
| `coverage` | Generate coverage report |

Run all: `nix flake check`

## Common Tasks

### Add a new function
1. Add function to `src/main.rs` or new module
2. Add tests in the `mod tests` block
3. Run `cargo fmt && cargo clippy --all-targets && cargo nextest run`

### Add a new binary
1. Create `src/bin/<name>.rs`
2. Add `[[bin]]` section to `Cargo.toml` if customization needed
3. Run with `cargo run --bin <name>`

### Add a library alongside binary
1. Create `src/lib.rs`
2. Move shared code there
3. Use `use rust_flake::*;` in `main.rs`

### Create a module
1. Create `src/<module_name>.rs` or `src/<module_name>/mod.rs`
2. Add `mod <module_name>;` to `main.rs` or `lib.rs`
3. Use `pub` for items that need external visibility

## Error Resolution

### Clippy warnings
```bash
# See all warnings
cargo clippy --all-targets

# Auto-fix what's possible
cargo clippy --all-targets --fix --allow-dirty
```

### Format issues
```bash
cargo fmt
```

### Test failures
```bash
# Run specific test
cargo nextest run <test_name>

# Run with output
cargo nextest run --no-capture
```

### Nix build failures
```bash
# Verbose output
nix build -L

# Check if it's a check failure
nix flake check -L
```

## Template Generation

This repo is a **cookiecutter base template** in addition to being a working project. The
template is *generated from this project*, not hand-maintained — so it can never drift from a
configuration that CI actually builds and tests.

### How it works

| Piece | Role |
|-------|------|
| `.github/workflows/generate-template.sh` | Walks every file (`git ls-files` locally, `git ls-tree` in CI) and rewrites `rust-flake` → `{{cookiecutter.project_name}}` in both paths and contents, copying into `.template/{{cookiecutter.project_name}}/`. |
| `.template/cookiecutter.json` | Declares the single `project_name` variable. |
| `.template/hooks/pre_gen_project.py` | Validates `project_name` against a regex before generation. |
| `.template/hooks/post_gen_project.py` | `git init` + initial commit in the generated project. |
| `.template/{{cookiecutter.project_name}}/.cruft.json` | Captures the template's git remote/commit/branch at render time (via a Jinja expression) so a plain `cookiecutter` run still produces a `cruft`-updatable project. |
| `.template/{{cookiecutter.project_name}}/{README,CLAUDE}.md` | Hand-authored **overrides** — the generator skips any file that already exists (`if [ ! -e ]`), so these win over the mechanical transform. |
| `.template/.gitignore` | On `main`, only the overrides are tracked; the rest of the generated tree is regenerated by CI. **Deleted by the publish job before upload** — it lands at the published branch root, where the publish action's `git add` would honor it and drop the whole generated tree. |
| `.github/workflows/generate-template.yml` | After the `Test` workflow passes on `main`, regenerates `.template/` and publishes it to the `template` branch. |

### Working on the template

- **Add/change project files normally** — they flow into the template automatically via the
  `rust-flake` rewrite. Nothing extra needed unless a file needs template-specific content.
- **Never hardcode `rust-flake` where it shouldn't be templated** (bare `rust`, `rust-overlay`,
  `rustfmt`, etc. are left untouched — only the exact `rust-flake` token is rewritten).
- **Test generation locally:**
  ```bash
  .github/workflows/generate-template.sh          # populate .template/{{cookiecutter.project_name}}/
  cookiecutter .template --no-input project_name=my-tool -o /tmp/out
  ```
- If a library crate (`src/lib.rs`) is later added and referenced by its underscore name, add a
  second token then (e.g. `rust_flake` → `{{cookiecutter.module_name}}`); it isn't needed now.

## Performance Tips

- Use `cargo check` instead of `cargo build` for quick syntax validation
- Use `bacon` for continuous background checking
- Debug builds (`cargo build`) compile faster than release
- Nix caches dependencies; source-only changes rebuild quickly
