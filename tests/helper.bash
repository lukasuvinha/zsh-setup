# Ambiente isolado para os testes.
# O PATH contém só stubs (programas falsos) e uma lista de utilitários permitidos.
# Assim é impossível um teste chamar o sudo, o apt ou o chsh de verdade.

ROOT_DIR="$(cd "${BATS_TEST_DIRNAME}/.." && pwd)"
# SCRIPT_UNDER_TEST permite rodar os testes contra outra versão do script (por
# exemplo a anterior, para provar que o teste novo falha antes da correção)
SCRIPT="${SCRIPT_UNDER_TEST:-${ROOT_DIR}/install_zsh_setup.sh}"

setup_sandbox() {
    SANDBOX="${BATS_TEST_TMPDIR}"
    FAKE_HOME="${SANDBOX}/home"
    STUBS="${SANDBOX}/stubs"
    TOOLS="${SANDBOX}/tools"
    LOG="${SANDBOX}/log"
    mkdir -p "$FAKE_HOME" "$STUBS" "$TOOLS" "$LOG"

    local tool path
    for tool in sh dash bash zsh env cat cp mv rm mkdir dirname basename date cut grep \
        awk sed mktemp cmp touch chmod ls head wc git id readlink tr printf sort ln find stat sleep kill rmdir; do
        path="$(command -v "$tool")" && ln -sf "$path" "${TOOLS}/${tool}"
    done

    # LIB = o script sem a chamada final de main, para testar função por função
    LIB="${SANDBOX}/lib.sh"
    sed '/^main "\$@"$/d' "$SCRIPT" > "$LIB"

    # curl falso. Modos (FAKE_CURL): ok, fail, empty, noop, garbage, partial, lento, script.
    # Aceita -o arquivo, como o curl de verdade.
    stub curl <<'EOF'
echo "$*" >> "$LOG/curl"
saida=""
while [ $# -gt 0 ]; do
    if [ "$1" = "-o" ]; then saida="$2"; shift; fi
    shift
done
emit() { if [ -n "$saida" ]; then cat > "$saida"; else cat; fi; }
case "${FAKE_CURL:-ok}" in
    fail)    echo "curl: (6) Could not resolve host" >&2; exit 6 ;;
    empty)   : | emit ;;
    noop)    echo 'true' | emit ;;
    garbage) echo '<html><body>Faça login no Wi-Fi (</body></html>' | emit ;;
    partial) echo 'mkdir -p "$ZSH/custom"; echo "caiu no meio" >&2; exit 1' | emit ;;
    lento)   sleep 2; echo 'mkdir -p "$ZSH" && touch "$ZSH/oh-my-zsh.sh"' | emit ;;
    script)  echo 'echo EXECUTOU' | emit ;;
    ok)      echo 'mkdir -p "$ZSH" && touch "$ZSH/oh-my-zsh.sh"' | emit ;;
esac
EOF
    stub chsh <<'EOF'
echo "$*" >> "$LOG/chsh"
EOF
    stub getent <<'EOF'
echo "u:x:1000:1000::/home/u:${FAKE_SHELL:-/bin/bash}"
EOF
}

stub() {
    { echo '#!/bin/sh'; cat; } > "${STUBS}/$1"
    chmod +x "${STUBS}/$1"
}

in_sandbox() {
    env -i HOME="$FAKE_HOME" PATH="${STUBS}:${TOOLS}" LOG="$LOG" TERM=xterm \
        FAKE_CURL="${FAKE_CURL:-ok}" FAKE_SHELL="${FAKE_SHELL:-/bin/bash}" \
        SUDO_USER="${FAKE_SUDO_USER:-}" "$@"
}

# Carrega as funções do script e executa o trecho recebido (usa dash, o sh mais restrito)
run_lib() {
    in_sandbox dash -c '. "$0"; eval "$1"' "$LIB" "$1"
}

# Cria um repositório git local que faz o papel do GitHub e imprime o SHA
make_repo() {
    local dir="$1" nome
    nome="$(basename "$dir")"
    git init -q "$dir"
    echo "# ${nome}" > "${dir}/${nome}.plugin.zsh"
    commit_repo "$dir" "primeiro"
}

commit_repo() {
    git -C "$1" add -A
    git -C "$1" -c user.name=t -c user.email=t@t commit -q --allow-empty -m "$2"
    git -C "$1" rev-parse HEAD
}

# Cria $SANDBOX/script.sh: o script inteiro, mas baixando os plugins de repositórios
# locais (que fazem o papel do GitHub) e com os commits fixados trocados pelos locais
make_full_script() {
    local ra rc rs
    ra="$(make_repo "$SANDBOX/gh/zsh-autosuggestions")"
    rc="$(make_repo "$SANDBOX/gh/zsh-completions")"
    rs="$(make_repo "$SANDBOX/gh/zsh-syntax-highlighting")"
    sed -e "s/^REF_AUTOSUGGESTIONS=.*/REF_AUTOSUGGESTIONS=\"$ra\"/" \
        -e "s/^REF_COMPLETIONS=.*/REF_COMPLETIONS=\"$rc\"/" \
        -e "s/^REF_SYNTAX_HIGHLIGHTING=.*/REF_SYNTAX_HIGHLIGHTING=\"$rs\"/" \
        -e "s#https://github.com/zsh-users/#file://$SANDBOX/gh/#" \
        -e 's#\.git" "\$REF_#" "$REF_#' \
        "$SCRIPT" > "$SANDBOX/script.sh"
}
