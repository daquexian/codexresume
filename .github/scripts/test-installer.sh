#!/usr/bin/env bash
set -euo pipefail

export CODEXRESUME_TEST_COMMAND
CODEXRESUME_TEST_COMMAND=$(sed -n '/^source <(curl /p' README.md)
test -n "$CODEXRESUME_TEST_COMMAND"
test "$CODEXRESUME_TEST_COMMAND" = "$(sed -n '/^source <(curl /p' README.zh-CN.md)"
export CODEXRESUME_TEST_INSTALLER="$PWD/install.sh"
export CODEXRESUME_TEST_ASSETS="$PWD/dist"
export HOME="$RUNNER_TEMP/installer/home"
stub="$RUNNER_TEMP/installer/bin"
mkdir -p "$HOME" "$stub"

test_shell=/bin/bash
if [[ "$PLATFORM" == macos ]]; then
    test_shell=/bin/zsh
    unset ZDOTDIR
    printf '%s\n' 'ZDOTDIR="$HOME/custom-zsh"' > "$HOME/.zshenv"
fi

cat > "$stub/curl" <<'SH'
#!/bin/sh
set -eu
if [ "$#" -eq 2 ] && [ "$2" = https://raw.githubusercontent.com/daquexian/codexresume/main/install.sh ]; then
    cat "$CODEXRESUME_TEST_INSTALLER"
else
    case $4 in https://github.com/daquexian/codexresume/releases/*) ;; *) exit 1 ;; esac
    test "$5" = -o
    cp "$CODEXRESUME_TEST_ASSETS/${4##*/}" "$6"
fi
SH
chmod +x "$stub/curl"
export PATH="$stub:$PATH"

export CODEXRESUME_TEST_CHECK='test "$(command -v codexresume)" = "$HOME/.local/bin/codexresume" || exit 1
codexresume --version || exit 1
if [ -n "${ZSH_VERSION:-}" ]; then
    test -f "$ZDOTDIR/.zshrc" && test "${_comps[codexresume]}" = _codexresume_zsh_complete || exit 1
    words=(codexresume --la)
    CURRENT=2
    PREFIX=--la
    compadd() { [[ $1 = -a && " ${_codexresume_choices[*]} " = *" --last "* ]]; }
    _codexresume_zsh_complete
else
    complete -p codexresume && COMP_WORDS=(codexresume --la) && COMP_CWORD=1 &&
        _codexresume_bash_complete && test "${COMPREPLY[*]}" = --last
fi'

"$test_shell" -ic '
    if command -v codexresume >/dev/null 2>&1; then exit 1; fi
    eval "$CODEXRESUME_TEST_COMMAND" && eval "$CODEXRESUME_TEST_CHECK"
'
"$test_shell" -ic 'eval "$CODEXRESUME_TEST_CHECK"'
