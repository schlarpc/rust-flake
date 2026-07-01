#!/usr/bin/env bash

set -euo pipefail

# Derive the cookiecutter template from this live, CI-tested project by rewriting
# the project identifier across every file path and file body. Because the
# template is generated from a working project, it can never drift or break.
PROJECT_NAME_PATTERN='s/rust-flake/{{cookiecutter.project_name}}/g'
REPO="$(git rev-parse --show-toplevel)"
DEST="$REPO/.template/{{cookiecutter.project_name}}"
mkdir --parents "$DEST"

# Remove existing template generation output. Hand-authored overrides are
# un-ignored in .template/.gitignore, so `git clean -X` leaves them in place.
git clean --force --quiet -X -d -- "$DEST"

if [[ -n "${GITHUB_REF-}" ]]; then
    # In Actions: strip refs/heads/ or refs/tags/ → branch|tag name
    FILE_CMD=(git ls-tree -r -z "${GITHUB_REF##*/}" --name-only)
else
    # Local run: include tracked *and* untracked files, honor .gitignore
    FILE_CMD=(git ls-files -z --cached --others --exclude-standard)
fi
while IFS= read -r -d '' entry; do
    NEW_NAME="$(sed "$PROJECT_NAME_PATTERN" <<< "$entry")"
    ENTRY_DEST="$DEST/$NEW_NAME"
    mkdir --parents "$(dirname "$ENTRY_DEST")"
    # Skip files that already exist: hand-authored overrides win over the
    # mechanical transform (e.g. README.md, CLAUDE.md, .cruft.json).
    if [ ! -e "$ENTRY_DEST" ]; then
        cp --preserve=mode,ownership,timestamps --no-clobber -- "$entry" "$ENTRY_DEST"
        sed --in-place "$PROJECT_NAME_PATTERN" "$DEST/$NEW_NAME"
    fi
done < <("${FILE_CMD[@]}")

# Remove files only needed for template generation or this specific repo
rm --recursive --force -- "$DEST/.template" "$DEST/.github/workflows/generate-template."{yml,sh} "$DEST/.github/workflows/auto-merge-dependabot.yml"

# Normalize package metadata so generated projects don't inherit this repo's
# version or maintainer identity.
sed --in-place 's/^version = ".*"/version = "0.1.0"/' "$DEST/Cargo.toml"
sed --in-place '/^authors = /d; /^repository = /d' "$DEST/Cargo.toml"
sed --in-place 's/^version = ".*"/version = "0.1.0"/' "$DEST/Cargo.lock"
