#!/bin/sh
# Run the installation in a child shell so sourcing this file only changes
# the caller's PATH and completion settings.
if ZDOTDIR="${ZDOTDIR:-$HOME}" sh -s -- "$@" <<'CODEXRESUME_INSTALLER'
set -eu

die() {
    printf '%s\n' "$*" >&2
    exit 1
}

[ "$#" -le 1 ] || die 'Usage: source install.sh [release-tag]'
case $(uname -s) in
    Linux) platform=linux ;;
    Darwin) platform=macos ;;
    *) die 'This installer requires Linux or macOS.' ;;
esac
case $(uname -m) in
    x86_64) arch=x86_64 ;;
    aarch64|arm64) arch=aarch64 ;;
    *) die "Unsupported architecture: $(uname -m)" ;;
esac

release_base=https://github.com/daquexian/codexresume/releases
if [ "$#" -eq 0 ]; then
    release_url=$release_base/latest/download
else
    case $1 in
        *[!a-zA-Z0-9.-]*|.*|*-|v) die "Invalid release tag: $1" ;;
        v[0-9]*) release_url=$release_base/download/$1 ;;
        *) die "Invalid release tag: $1" ;;
    esac
fi

asset=codexresume-$platform-$arch.tar.gz
work=$(mktemp -d "${TMPDIR:-/tmp}/codexresume.XXXXXXXX")
stage=
cleanup() {
    rm -f -- "$work/$asset" "$work/$asset.sha256" "$work/codexresume"
    rmdir -- "$work"
    if [ -n "$stage" ]; then
        rm -f -- "$stage"
    fi
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

curl -fLsS --retry 3 "$release_url/$asset" -o "$work/$asset"
curl -fLsS --retry 3 "$release_url/$asset.sha256" -o "$work/$asset.sha256"
checksum=$(awk -v wanted="$asset" '$2 == wanted { print $1 }' "$work/$asset.sha256")
case $checksum in
    ''|*[!0123456789abcdefABCDEF]*) die 'Missing or malformed SHA-256 checksum.' ;;
esac
[ "${#checksum}" -eq 64 ] || die 'Malformed SHA-256 checksum.'
verify_checksum() {
    cd "$work"
    if command -v sha256sum >/dev/null 2>&1; then
        printf '%s  %s\n' "$checksum" "$asset" | sha256sum -c -
    else
        printf '%s  %s\n' "$checksum" "$asset" | shasum -a 256 -c -
    fi
}
(verify_checksum)
tar -xOzf "$work/$asset" codexresume > "$work/codexresume"

replace_file() {
    [ ! -d "$2" ] || die "Cannot replace a directory: $2"
    mv -f -- "$1" "$2"
}

bin_dir=${CODEXRESUME_INSTALL_DIR:-"$HOME/.local/bin"}
mkdir -p -- "$bin_dir"
bin_dir=$(cd -- "$bin_dir" && pwd -P)
case $bin_dir in
    *:*|*"$(printf '\r')"*|*'
'*) die 'The installation directory must be a single line without a colon.' ;;
esac
stage=$(mktemp "$bin_dir/.codexresume.XXXXXX")
install -m 0755 -- "$work/codexresume" "$stage"
"$stage" --version
replace_file "$stage" "$bin_dir/codexresume"
stage=
printf 'Installed %s\n' "$bin_dir/codexresume"

[ "${CODEXRESUME_NO_SHELL_SETUP:-0}" != 1 ] || exit 0
shell_dir=$HOME/.local/share/codexresume
mkdir -p -- "$shell_dir"
stage=$(mktemp "$shell_dir/.bin-dir.XXXXXX")
printf '%s\n' "$bin_dir" > "$stage"
replace_file "$stage" "$shell_dir/bin-dir"
stage=$(mktemp "$shell_dir/.shell-init.XXXXXX")
cat > "$stage" <<'SHELL_INIT'
if IFS= read -r _codexresume_bin_dir < "$HOME/.local/share/codexresume/bin-dir"; then
    case :$PATH: in
        *:"$_codexresume_bin_dir":*) ;;
        *) export PATH="$_codexresume_bin_dir:$PATH" ;;
    esac
fi
unset _codexresume_bin_dir

case $- in *i*) ;; *) return 0 ;; esac

_codexresume_options='-h --help -V --version --last --all --include-non-interactive --include-archived --only-openai --codex-home --sqlite-home -C --cd -m --model'
if [ -n "${BASH_VERSION:-}" ]; then
    _codexresume_bash_complete() {
        local current=${COMP_WORDS[COMP_CWORD]}
        local previous=${COMP_WORDS[COMP_CWORD-1]}
        local match matches
        COMPREPLY=()
        case $previous in
            --codex-home|--sqlite-home|-C|--cd)
                matches=$(compgen -d -- "$current") || return 0 ;;
            *)
                [[ $current == -* ]] || return 0
                matches=$(compgen -W "$_codexresume_options" -- "$current") || return 0 ;;
        esac
        while IFS= read -r match; do
            COMPREPLY+=("$match")
        done <<< "$matches"
    }
    complete -o default -o filenames -F _codexresume_bash_complete codexresume
elif [ -n "${ZSH_VERSION:-}" ]; then
    if ! command -v compdef >/dev/null 2>&1; then
        autoload -Uz compinit
        compinit
    fi
    _codexresume_zsh_complete() {
        case ${words[CURRENT-1]} in
            --codex-home|--sqlite-home|-C|--cd) _files -/ ;;
            *)
                if [[ $PREFIX == -* ]]; then
                    local -a _codexresume_choices
                    _codexresume_choices=( ${=_codexresume_options} )
                    compadd -a _codexresume_choices
                else
                    _files
                fi ;;
        esac
    }
    compdef _codexresume_zsh_complete codexresume
fi
SHELL_INIT
replace_file "$stage" "$shell_dir/shell-init.sh"
stage=

add_shell_hook() {
    rc=$1
    if [ -f "$rc" ] && grep -Fqx '# codexresume shell integration' "$rc"; then
        return
    fi
    cat >> "$rc" <<'SHELL_HOOK'

# codexresume shell integration
if [ -n "${BASH_VERSION:-}${ZSH_VERSION:-}" ] && [ -r "$HOME/.local/share/codexresume/shell-init.sh" ]; then
    . "$HOME/.local/share/codexresume/shell-init.sh"
fi
SHELL_HOOK
}

if command -v bash >/dev/null 2>&1 || [ -f "$HOME/.bashrc" ]; then
    add_shell_hook "$HOME/.bashrc"
    bash_profile=$HOME/.profile
    for candidate in "$HOME/.bash_profile" "$HOME/.bash_login"; do
        if [ -r "$candidate" ]; then
            bash_profile=$candidate
            break
        fi
    done
    add_shell_hook "$bash_profile"
fi
zshrc=${ZDOTDIR:-"$HOME"}/.zshrc
if command -v zsh >/dev/null 2>&1 || [ -f "$zshrc" ]; then
    mkdir -p -- "${zshrc%/*}"
    add_shell_hook "$zshrc"
fi
CODEXRESUME_INSTALLER
then
    if [ "${CODEXRESUME_NO_SHELL_SETUP:-0}" != 1 ]; then
        case $- in
            *i*) . "$HOME/.local/share/codexresume/shell-init.sh" ;;
            *)
                printf '%s\n' \
                    'New Bash and Zsh sessions load Tab completion automatically.' \
                    'To enable it in your current terminal, run:' \
                    '  . "$HOME/.local/share/codexresume/shell-init.sh"' ;;
        esac
    fi
else
    false
fi
