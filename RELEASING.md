# Releasing `codexresume`

## Before the first public release

- Create the public repository.
- Add the repository URL to `Cargo.toml`.
- Review `README.md` and `README.zh-CN.md` for any machine-specific paths.

## Release checklist

```bash
cargo fmt
cargo test
cargo package
cargo publish --dry-run
```

If those pass, publish to crates.io and push the matching Git tag.

```bash
cargo publish
version=0.1.1 # Set this to the version in Cargo.toml.
git tag "v$version"
git push origin "v$version"
```

The **Release binaries** workflow builds native x86_64 and ARM64 archives for
Linux and macOS. It verifies the binaries and tests the installer in the current
and a new shell on each runner. After all checks pass, it publishes the archives
and SHA-256 files to GitHub Releases. Run the workflow manually on a branch to
validate the artifacts without publishing a release.

## Notes

- `codexresume` intentionally does not depend on Codex Rust crates.
- It reads `config.toml`, `session_index.jsonl`, and `state_*.sqlite` directly.
- If Codex changes the SQLite schema in the future, test against a recent local
  `~/.codex` before publishing a new release.
