#!/usr/bin/env bats
# Integração: o .zshrc gerado é carregado por um zsh de verdade com o Oh My Zsh de verdade.

setup() {
    load helper
    # O compaudit do zsh recusa pastas graváveis pelo grupo; aqui interessa testar o
    # .zshrc, e as permissões que o script cria têm teste próprio (B9)
    umask 022
    setup_sandbox
    export OMZ_FIXTURE="${BATS_TEST_DIRNAME}/.deps/ohmyzsh"
    [ -f "$OMZ_FIXTURE/oh-my-zsh.sh" ] || { echo "rode tests/run.sh para baixar as dependências"; return 1; }
    cp -r "$OMZ_FIXTURE" "$FAKE_HOME/.oh-my-zsh"
}

# Monta plugins falsos. O zsh-completions.plugin.zsh tem a mesma linha do oficial.
fake_plugins() {
    local base="$1/plugins" p
    for p in zsh-autosuggestions zsh-syntax-highlighting zsh-completions; do
        mkdir -p "$base/$p"
        : > "$base/$p/$p.plugin.zsh"
    done
    echo 'fpath+="${0:A:h}/src"' > "$base/zsh-completions/zsh-completions.plugin.zsh"
    mkdir -p "$base/zsh-completions/src"
    printf '#compdef ferramentafake\n_ferramentafake() { :; }\n' > "$base/zsh-completions/src/_ferramentafake"
}

load_shell() {
    in_sandbox env DISABLE_AUTO_UPDATE=true zsh -i -c 'print "COMP=${_comps[ferramentafake]-nenhum}"' 2>&1
}

@test "[M2] os completions extras ficam disponíveis já no primeiro shell" {
    fake_plugins "$FAKE_HOME/.oh-my-zsh/custom"
    run_lib 'configure_zshrc'
    run load_shell
    echo "$output"
    [[ "$output" == *"COMP=_ferramentafake"* ]]
    [[ "$output" != *"not found"* ]]
}

@test "[M1] plugins em ZSH_CUSTOM_DIR personalizado são encontrados" {
    fake_plugins "$FAKE_HOME/meu-custom"
    run_lib 'ZSH_CUSTOM_DIR="$HOME/meu-custom"; configure_zshrc'
    run load_shell
    echo "$output"
    [[ "$output" == *"COMP=_ferramentafake"* ]]
    [[ "$output" != *"not found"* ]]
}

@test "~/.zshrc.local é carregado e a ausência dele não gera erro" {
    fake_plugins "$FAKE_HOME/.oh-my-zsh/custom"
    run_lib 'configure_zshrc'
    run in_sandbox env DISABLE_AUTO_UPDATE=true zsh -i -c 'print OK' 2>&1
    [ "$status" -eq 0 ]
    echo 'alias do_local="echo sim"' > "$FAKE_HOME/.zshrc.local"
    run in_sandbox env DISABLE_AUTO_UPDATE=true zsh -i -c 'alias do_local' 2>&1
    [[ "$output" == *"echo sim"* ]]
}
