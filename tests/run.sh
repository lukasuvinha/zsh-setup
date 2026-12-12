#!/bin/sh
# Roda a suíte inteira: shellcheck, checagem de sintaxe e testes bats.
# As ferramentas são baixadas em versão fixa para tests/.deps (fora do git),
# então nada é instalado no sistema.
set -eu

TESTS_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
ROOT_DIR="$(dirname "$TESTS_DIR")"
DEPS="${TESTS_DIR}/.deps"

# Versões fixadas: o commit (ou o sha256) garante que o conteúdo é o mesmo sempre
BATS_REF="eb7f42f8d608ac693d7a4b67474f6714ea68cfc5"      # bats-core v1.14.0
OMZ_REF="ee24ce51c7b898718ec5a250ce48f5a88ed01568"       # usado só nos testes de integração
SC_VERSION="v0.12.0"
SC_SHA256="28827970d4166f58329182a0593f506ea54b40e34f18414ff43392baff9dc754"

fetch_repo() {
    if [ "$(git -C "$3" rev-parse --verify -q HEAD 2>/dev/null || true)" = "$2" ] && [ -d "$3/.git" ]; then
        return 0
    fi
    [ -d "$3/.git" ] || git init -q "$3"
    git -C "$3" fetch -q --depth=1 "$1" "$2"
    git -C "$3" -c advice.detachedHead=false checkout -q "$2"
}

mkdir -p "$DEPS"
fetch_repo https://github.com/bats-core/bats-core.git "$BATS_REF" "${DEPS}/bats"
fetch_repo https://github.com/ohmyzsh/ohmyzsh.git "$OMZ_REF" "${DEPS}/ohmyzsh"

SHELLCHECK="${DEPS}/shellcheck-${SC_VERSION}/shellcheck"
if [ ! -x "$SHELLCHECK" ]; then
    # O binário publicado usado aqui é o de Linux x86_64
    curl -fsSL -o "${DEPS}/shellcheck.tar.xz" \
        "https://github.com/koalaman/shellcheck/releases/download/${SC_VERSION}/shellcheck-${SC_VERSION}.linux.x86_64.tar.xz"
    printf '%s  %s\n' "$SC_SHA256" "${DEPS}/shellcheck.tar.xz" | sha256sum -c - >/dev/null
    tar -xf "${DEPS}/shellcheck.tar.xz" -C "$DEPS"
fi

echo "== shellcheck =="
"$SHELLCHECK" "${ROOT_DIR}/install_zsh_setup.sh" "${TESTS_DIR}/run.sh" "${TESTS_DIR}/e2e-container.sh" "${TESTS_DIR}/e2e-container-inner.sh"
echo "ok"

echo "== sintaxe (dash, bash, zsh) =="
for interpretador in dash bash zsh; do
    "$interpretador" -n "${ROOT_DIR}/install_zsh_setup.sh"
    echo "ok: ${interpretador}"
done

echo "== testes =="
"${DEPS}/bats/bin/bats" "$TESTS_DIR"
