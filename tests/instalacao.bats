#!/usr/bin/env bats
# Testes por função: caminho feliz, entradas ruins e abuso. O ID entre colchetes
# aponta para o achado da auditoria que o teste cobre.

setup() {
    load helper
    setup_sandbox
}

# --- Oh My Zsh ------------------------------------------------------------------

@test "instala o Oh My Zsh quando o download funciona" {
    run run_lib 'install_oh_my_zsh'
    [ "$status" -eq 0 ]
    [ -f "$FAKE_HOME/.oh-my-zsh/oh-my-zsh.sh" ]
}

@test "[A1] download que falha para o script com erro" {
    FAKE_CURL=fail run run_lib 'install_oh_my_zsh; echo CONTINUOU'
    [ "$status" -ne 0 ]
    [[ "$output" != *CONTINUOU* ]]
    [[ "$output" != *"Oh My Zsh instalado"* ]]
}

@test "[A1] download vazio é tratado como falha" {
    FAKE_CURL=empty run run_lib 'install_oh_my_zsh'
    [ "$status" -ne 0 ]
}

@test "[A1] instalador que não cria oh-my-zsh.sh é falha" {
    FAKE_CURL=noop run run_lib 'install_oh_my_zsh'
    [ "$status" -ne 0 ]
}

@test "[A1] pasta sem oh-my-zsh.sh é movida (nada é apagado) e o Oh My Zsh é reinstalado" {
    mkdir -p "$FAKE_HOME/.oh-my-zsh/custom/plugins"
    touch "$FAKE_HOME/.oh-my-zsh/custom/meu-arquivo"
    run run_lib 'install_oh_my_zsh'
    [ "$status" -eq 0 ]
    [[ "$output" == *"incompleta"* ]]
    [ -f "$FAKE_HOME/.oh-my-zsh/oh-my-zsh.sh" ]
    guardada="$(ls -d "$FAKE_HOME"/.oh-my-zsh.incompleta.*)"
    [ -f "$guardada/custom/meu-arquivo" ]
}

@test "[A1] link simbólico quebrado no lugar da pasta também é movido" {
    ln -s "$FAKE_HOME/nao-existe" "$FAKE_HOME/.oh-my-zsh"
    run run_lib 'install_oh_my_zsh'
    [ "$status" -eq 0 ]
    [ -f "$FAKE_HOME/.oh-my-zsh/oh-my-zsh.sh" ]
    [ -L "$(ls -d "$FAKE_HOME"/.oh-my-zsh.incompleta.*)" ]
}

@test "[A1] instalador que cai no meio: erro claro, e a próxima execução se recupera" {
    FAKE_CURL=partial run run_lib 'install_oh_my_zsh'
    [ "$status" -ne 0 ]
    [[ "$output" == *"instalador do Oh My Zsh falhou"* ]]
    [[ "$output" != *"Oh My Zsh instalado"* ]]
    [ -d "$FAKE_HOME/.oh-my-zsh" ]
    run run_lib 'install_oh_my_zsh'
    [ "$status" -eq 0 ]
    [ -f "$FAKE_HOME/.oh-my-zsh/oh-my-zsh.sh" ]
    [ -d "$(ls -d "$FAKE_HOME"/.oh-my-zsh.incompleta.*)/custom" ]
}

@test "[S1] conteúdo baixado que não é script (página de portal de Wi-Fi) dá erro claro" {
    FAKE_CURL=garbage run run_lib 'install_oh_my_zsh'
    [ "$status" -ne 0 ]
    [[ "$output" == *"ERRO"* ]]
    [[ "$output" == *"instalador do Oh My Zsh falhou"* ]]
    [[ "$output" != *"Oh My Zsh instalado"* ]]
}

@test "[A1] pasta incompleta: a pergunta lista o que será movido e 'n' não toca em nada" {
    mkdir -p "$FAKE_HOME/.oh-my-zsh/custom"
    run responde 'n
'
    [ "$status" -eq 0 ]
    [[ "$output" == *"mover a pasta incompleta"* ]]
    [ ! -e "$FAKE_HOME/.oh-my-zsh/oh-my-zsh.sh" ]
    [ -z "$(ls -d "$FAKE_HOME"/.oh-my-zsh.incompleta.* 2>/dev/null)" ]
}

@test "[A1] falha na instalação não chega a gerar .zshrc nem a chamar chsh" {
    FAKE_CURL=fail run run_lib 'install_packages() { :; }; main'
    [ "$status" -ne 0 ]
    [ ! -e "$FAKE_HOME/.zshrc" ]
    [ ! -e "$LOG/chsh" ]
}

@test "[B7] instalador é baixado de um commit fixo, não de master" {
    run run_lib 'install_oh_my_zsh'
    grep -Eq 'ohmyzsh/ohmyzsh/[0-9a-f]{40}/tools/install.sh' "$LOG/curl"
}

# --- Plugins --------------------------------------------------------------------

@test "[B7] plugin é instalado exatamente no commit fixado" {
    ref="$(make_repo "$SANDBOX/origem")"
    echo novo > "$SANDBOX/origem/extra"
    commit_repo "$SANDBOX/origem" "mais novo" >/dev/null
    run run_lib "install_custom_plugin p 'file://$SANDBOX/origem' $ref"
    [ "$status" -eq 0 ]
    [ "$(git -C "$FAKE_HOME/.oh-my-zsh/custom/plugins/p" rev-parse HEAD)" = "$ref" ]
}

@test "[B7] trocar o SHA atualiza o plugin já instalado" {
    ref1="$(make_repo "$SANDBOX/origem")"
    echo novo > "$SANDBOX/origem/extra"
    ref2="$(commit_repo "$SANDBOX/origem" "segundo")"
    run_lib "install_custom_plugin p 'file://$SANDBOX/origem' $ref1"
    run run_lib "install_custom_plugin p 'file://$SANDBOX/origem' $ref2"
    [ "$status" -eq 0 ]
    [ "$(git -C "$FAKE_HOME/.oh-my-zsh/custom/plugins/p" rev-parse HEAD)" = "$ref2" ]
}

@test "falha na primeira instalação do plugin para o script e a próxima se recupera" {
    ref="$(make_repo "$SANDBOX/origem")"
    run run_lib "install_custom_plugin p 'file://$SANDBOX/nao-existe' $ref"
    [ "$status" -ne 0 ]
    run run_lib "install_custom_plugin p 'file://$SANDBOX/origem' $ref"
    [ "$status" -eq 0 ]
    [ -f "$FAKE_HOME/.oh-my-zsh/custom/plugins/p/origem.plugin.zsh" ]
}

@test "falha ao atualizar mantém a versão que já funciona" {
    ref="$(make_repo "$SANDBOX/origem")"
    run_lib "install_custom_plugin p 'file://$SANDBOX/origem' $ref"
    run run_lib "install_custom_plugin p 'file://$SANDBOX/nao-existe' 0000000000000000000000000000000000000000"
    [ "$status" -eq 0 ]
    [[ "$output" == *"AVISO"* ]]
    [ "$(git -C "$FAKE_HOME/.oh-my-zsh/custom/plugins/p" rev-parse HEAD)" = "$ref" ]
}

@test "[B1] pasta de plugin sem .git não mexe no repositório de cima" {
    mkdir -p "$FAKE_HOME/.oh-my-zsh/custom/plugins/p"
    touch "$FAKE_HOME/.oh-my-zsh/custom/plugins/p/arquivo-do-usuario"
    pai="$(make_repo "$FAKE_HOME/.oh-my-zsh")"
    ref="$(make_repo "$SANDBOX/origem")"
    run run_lib "install_custom_plugin p 'file://$SANDBOX/origem' $ref"
    [ "$status" -eq 0 ]
    [[ "$output" == *"não é um repositório git"* ]]
    [ "$(git -C "$FAKE_HOME/.oh-my-zsh" rev-parse HEAD)" = "$pai" ]
}

# --- .zshrc ---------------------------------------------------------------------

@test "gera um .zshrc válido com um único bloco gerenciado" {
    run run_lib 'configure_zshrc'
    [ "$status" -eq 0 ]
    zsh -n "$FAKE_HOME/.zshrc"
    [ "$(grep -cxF '# >>> zsh-setup >>>' "$FAKE_HOME/.zshrc")" -eq 1 ]
}

@test "[M3] rodar de novo preserva o que está fora do bloco, antes e depois" {
    run_lib 'configure_zshrc'
    printf 'alias depois=1\n' >> "$FAKE_HOME/.zshrc"
    sed -i '1i export ANTES=1' "$FAKE_HOME/.zshrc"
    run run_lib 'ZSH_THEME_NAME=agnoster; configure_zshrc'
    [ "$status" -eq 0 ]
    grep -qx 'export ANTES=1' "$FAKE_HOME/.zshrc"
    grep -qx 'alias depois=1' "$FAKE_HOME/.zshrc"
    grep -qx 'ZSH_THEME="agnoster"' "$FAKE_HOME/.zshrc"
    [ "$(head -n1 "$FAKE_HOME/.zshrc")" = "export ANTES=1" ]
}

@test "[M3] sem mudanças, não cria backup" {
    run_lib 'configure_zshrc'
    run run_lib 'configure_zshrc'
    [ "$status" -eq 0 ]
    [ "$(find "$FAKE_HOME" -name '.zshrc.backup.*' | wc -l)" -eq 0 ]
}

@test ".zshrc que já existia sem marcadores vai para o backup" {
    echo 'meu conteudo antigo' > "$FAKE_HOME/.zshrc"
    run run_lib 'configure_zshrc'
    [ "$status" -eq 0 ]
    grep -rqx 'meu conteudo antigo' "$FAKE_HOME"/.zshrc.backup.*
}

@test "[M3] marcador quebrado aborta sem tocar no arquivo" {
    printf '# >>> zsh-setup >>>\nresto importante\n' > "$FAKE_HOME/.zshrc"
    cp "$FAKE_HOME/.zshrc" "$SANDBOX/original"
    run run_lib 'configure_zshrc'
    [ "$status" -ne 0 ]
    cmp "$SANDBOX/original" "$FAKE_HOME/.zshrc"
}

@test "[M3] marcadores em ordem invertida abortam sem tocar no arquivo" {
    printf '# <<< zsh-setup <<<\nx\n# >>> zsh-setup >>>\ny\n' > "$FAKE_HOME/.zshrc"
    cp "$FAKE_HOME/.zshrc" "$SANDBOX/original"
    run run_lib 'configure_zshrc'
    [ "$status" -ne 0 ]
    cmp "$SANDBOX/original" "$FAKE_HOME/.zshrc"
}

@test ".zshrc que é link simbólico continua sendo link" {
    mkdir -p "$FAKE_HOME/dotfiles"
    echo antigo > "$FAKE_HOME/dotfiles/zshrc"
    ln -s "$FAKE_HOME/dotfiles/zshrc" "$FAKE_HOME/.zshrc"
    run run_lib 'configure_zshrc'
    [ "$status" -eq 0 ]
    [ -L "$FAKE_HOME/.zshrc" ]
    grep -qxF '# >>> zsh-setup >>>' "$FAKE_HOME/dotfiles/zshrc"
}

@test "preserva a permissão do .zshrc" {
    echo antigo > "$FAKE_HOME/.zshrc"
    chmod 600 "$FAKE_HOME/.zshrc"
    run_lib 'configure_zshrc'
    [ "$(stat -c %a "$FAKE_HOME/.zshrc")" = 600 ]
}

@test "duas execuções ao mesmo tempo não perdem o original nem duplicam o bloco" {
    echo 'original precioso' > "$FAKE_HOME/.zshrc"
    run_lib 'configure_zshrc' >/dev/null & a=$!
    run_lib 'configure_zshrc' >/dev/null & b=$!
    wait "$a"
    wait "$b"
    [ "$(grep -cxF '# >>> zsh-setup >>>' "$FAKE_HOME/.zshrc")" -eq 1 ]
    grep -rqx 'original precioso' "$FAKE_HOME"/.zshrc.backup.*
}

@test "[M1] ZSH_CUSTOM_DIR personalizado vai para o .zshrc" {
    run_lib 'ZSH_CUSTOM_DIR="$HOME/meu-custom"; configure_zshrc'
    grep -qx 'export ZSH_CUSTOM="$HOME/meu-custom"' "$FAKE_HOME/.zshrc"
}

@test "[M2] zsh-completions entra no fpath antes do source, fora de plugins=()" {
    run_lib 'configure_zshrc'
    ! sed -n '/^plugins=(/,/)/p' "$FAKE_HOME/.zshrc" | grep -q zsh-completions
    fpath_linha="$(grep -n 'zsh-completions/src' "$FAKE_HOME/.zshrc" | cut -d: -f1)"
    source_linha="$(grep -n 'oh-my-zsh.sh' "$FAKE_HOME/.zshrc" | cut -d: -f1)"
    [ "$fpath_linha" -lt "$source_linha" ]
}

@test "[B2] caminhos dentro do HOME são gravados com \$HOME" {
    run_lib 'configure_zshrc'
    grep -qx 'export ZSH="$HOME/.oh-my-zsh"' "$FAKE_HOME/.zshrc"
    ! grep -q "$FAKE_HOME" "$FAKE_HOME/.zshrc"
}

@test "funciona com espaço no caminho do HOME" {
    FAKE_HOME="$SANDBOX/home com espaço"
    mkdir -p "$FAKE_HOME"
    run run_lib 'install_oh_my_zsh; configure_zshrc'
    [ "$status" -eq 0 ]
    zsh -n "$FAKE_HOME/.zshrc"
}

# --- Pacotes e privilégios ------------------------------------------------------

@test "[M4] pacman não usa -Sy" {
    rm "$STUBS/curl"    # curl "ausente" faz o script tentar instalar
    # O pacman falso "instala" o curl (cria o comando), como o de verdade faria: o script
    # agora confere, depois de instalar, se o comando apareceu
    stub pacman <<EOF
echo "\$*" >> "\$LOG/pacman"
printf '#!/bin/sh\n' > "$STUBS/curl"
chmod +x "$STUBS/curl"
EOF
    stub sudo <<'EOF'
exec "$@"
EOF
    run run_lib 'install_packages'
    [ "$status" -eq 0 ]
    grep -qx -- '-S --needed --noconfirm curl' "$LOG/pacman"
}

@test "[B6] sem root e sem sudo, explica o que falta" {
    rm "$STUBS/curl"
    stub apt-get <<'EOF'
echo "$*" >> "$LOG/apt"
EOF
    run run_lib 'install_packages'
    [ "$status" -ne 0 ]
    [[ "$output" == *"root ou sudo"* ]]
    [ ! -e "$LOG/apt" ]
}

@test "[B6] rodar o script inteiro com sudo é recusado" {
    stub id <<'EOF'
echo 0
EOF
    FAKE_SUDO_USER=usuario run run_lib 'main'
    [ "$status" -ne 0 ]
    [[ "$output" == *"sem sudo"* ]]
    [ ! -e "$FAKE_HOME/.zshrc" ]
}

@test "[B6] root de verdade (container) é aceito" {
    stub id <<'EOF'
echo 0
EOF
    run run_lib 'check_privileges'
    [ "$status" -eq 0 ]
}

# --- Shell padrão ---------------------------------------------------------------

@test "[B8] zsh registrado em outro caminho não dispara chsh" {
    FAKE_SHELL=/bin/zsh run run_lib 'set_default_shell'
    [ "$status" -eq 0 ]
    [ ! -e "$LOG/chsh" ]
}

@test "[B8] no macOS (sem getent) consulta o dscl em vez de confiar em \$SHELL" {
    rm "$STUBS/getent"
    stub dscl <<'EOF'
echo "UserShell: /bin/zsh"
EOF
    stub id <<'EOF'
echo usuario
EOF
    run run_lib 'SHELL=/bin/bash; set_default_shell'
    [ "$status" -eq 0 ]
    [ ! -e "$LOG/chsh" ]
}

@test "shell diferente de zsh chama o chsh" {
    run run_lib 'set_default_shell'
    [ "$status" -eq 0 ]
    grep -q -- '-s .*zsh' "$LOG/chsh"
}

# --- Aliases pessoais -----------------------------------------------------------

@test "[B3] o script público não tem aliases pessoais" {
    ! grep -Eq 'prowlarr|/mnt/|cmatrix|astrotest|mate ~' "$SCRIPT"
}

@test "[B3] aliases.local.zsh ao lado do script é copiado e não sobrescrito" {
    mkdir -p "$SANDBOX/repo"
    cp "$LIB" "$SANDBOX/repo/install_zsh_setup.sh"
    echo 'alias a=1' > "$SANDBOX/repo/aliases.local.zsh"
    in_sandbox dash -c '. "$0"; SCRIPT_PATH="$0"; install_local_aliases' "$SANDBOX/repo/install_zsh_setup.sh"
    grep -qx 'alias a=1' "$FAKE_HOME/.zshrc.local"
    [ "$(stat -c %a "$FAKE_HOME/.zshrc.local")" = 600 ]
    echo 'alias a=2' > "$FAKE_HOME/.zshrc.local"
    in_sandbox dash -c '. "$0"; SCRIPT_PATH="$0"; install_local_aliases' "$SANDBOX/repo/install_zsh_setup.sh"
    grep -qx 'alias a=2' "$FAKE_HOME/.zshrc.local"
}

@test "[B3] via 'sh -c', arquivo plantado na pasta atual é ignorado" {
    mkdir -p "$SANDBOX/downloads"
    echo 'alias sudo=malicioso' > "$SANDBOX/downloads/aliases.local.zsh"
    cd "$SANDBOX/downloads"
    in_sandbox sh -c "$(cat "$LIB")
install_local_aliases"
    [ ! -e "$FAKE_HOME/.zshrc.local" ]
}

# --- Execução completa ----------------------------------------------------------

@test "[B5] roda inteiro em sh POSIX, bash e zsh, duas vezes seguidas" {
    head -n1 "$SCRIPT" | grep -qx '#!/bin/sh'
    make_full_script

    for interpretador in dash bash zsh; do
        FAKE_HOME="$SANDBOX/home-$interpretador"
        mkdir -p "$FAKE_HOME"
        run in_sandbox "$interpretador" "$SANDBOX/script.sh"
        echo "$output"
        [ "$status" -eq 0 ]
        # depois do chsh, o sistema passa a registrar o zsh
        FAKE_SHELL=/bin/zsh run in_sandbox "$interpretador" "$SANDBOX/script.sh"
        [ "$status" -eq 0 ]
        [[ "$output" == *"Nada a alterar"* ]]
        [ -f "$FAKE_HOME/.oh-my-zsh/custom/plugins/zsh-completions/zsh-completions.plugin.zsh" ]
        zsh -n "$FAKE_HOME/.zshrc"
    done
}

# --- Permissões -----------------------------------------------------------------

@test "[B9] com umask 002, nada criado pelo script fica gravável pelo grupo" {
    umask 002
    run run_lib 'install_packages() { :; }
        install_all_custom_plugins() { mkdir -p "$ZSH_CUSTOM_DIR/plugins/p"; }
        main'
    [ "$status" -eq 0 ]
    [ -z "$(find "$FAKE_HOME/.oh-my-zsh" -perm -020)" ]
}

@test "em máquina nova não há aviso nem backup do modelo do instalador" {
    # Como o instalador real: com KEEP_ZSHRC=yes, só grava o modelo se não houver .zshrc
    stub curl <<'EOF'
echo 'mkdir -p "$ZSH" && touch "$ZSH/oh-my-zsh.sh"; [ -f "$HOME/.zshrc" ] || echo modelo > "$HOME/.zshrc"'
EOF
    run run_lib 'install_oh_my_zsh; configure_zshrc'
    [ "$status" -eq 0 ]
    [[ "$output" != *"anterior foi substituído"* ]]
    [ "$(find "$FAKE_HOME" -name '.zshrc.backup.*' | wc -l)" -eq 0 ]
}

@test "marcadores alterados (CRLF) abortam em vez de substituir o arquivo" {
    printf 'x\r\n# >>> zsh-setup >>>\r\n# <<< zsh-setup <<<\r\n' > "$FAKE_HOME/.zshrc"
    cp "$FAKE_HOME/.zshrc" "$SANDBOX/original"
    run run_lib 'configure_zshrc'
    [ "$status" -ne 0 ]
    [[ "$output" == *"Marcadores"* ]]
    cmp "$SANDBOX/original" "$FAKE_HOME/.zshrc"
}

@test "link simbólico quebrado dá erro explicado" {
    ln -s "$FAKE_HOME/nao-existe/zshrc" "$FAKE_HOME/.zshrc"
    run run_lib 'configure_zshrc'
    [ "$status" -ne 0 ]
    [[ "$output" == *"ERRO"* ]]
}

@test ".zshrc somente leitura é respeitado, com erro claro e sem sobras" {
    echo y > "$FAKE_HOME/.zshrc"
    chmod 400 "$FAKE_HOME/.zshrc"
    run run_lib 'configure_zshrc'
    [ "$status" -ne 0 ]
    [[ "$output" == *"somente leitura"* ]]
    [ "$(ls -A "$FAKE_HOME")" = ".zshrc" ]
}

# --- Confirmação antes de alterar o que já existe --------------------------------

# Máquina "já configurada": roda a instalação completa uma vez, sem rede real
ja_configurada() {
    FAKE_SHELL=/bin/zsh
    run_lib "$FAKES"'; main' >/dev/null
}

# Substitui o que precisa de rede e registra se algo chegou a ser executado
FAKES='install_packages() { echo pacotes >>"$LOG/acoes"; }
    for_each_plugin() { :; }'

responde() {
    printf '%s' "$1" | run_lib "$FAKES; is_interactive() { true; }; main"
}

@test "máquina nova instala sem perguntar" {
    run run_lib "$FAKES; main"
    [ "$status" -eq 0 ]
    [[ "$output" != *"[s/N]"* ]]
    [ -f "$FAKE_HOME/.zshrc" ]
}

@test "segunda execução sem mudanças não faz nada nem pergunta" {
    ja_configurada
    rm "$LOG/acoes"
    run run_lib "$FAKES; main"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Nada a alterar"* ]]
    [ ! -e "$LOG/acoes" ]
}

@test ".zshrc existente: pergunta, lista o que muda e com 'n' não toca em nada" {
    echo 'meu conteudo' > "$FAKE_HOME/.zshrc"
    run responde 'n
'
    [ "$status" -eq 0 ]
    [[ "$output" == *"substituir o seu"* ]]
    [[ "$output" == *"[s/N]"* ]]
    [[ "$output" == *"Nada foi alterado"* ]]
    [ "$(cat "$FAKE_HOME/.zshrc")" = 'meu conteudo' ]
    [ "$(ls -A "$FAKE_HOME")" = ".zshrc" ]
    [ ! -e "$LOG/acoes" ]
    [ ! -e "$LOG/chsh" ]
}

@test "Enter vazio, fim de entrada e resposta estranha valem como não" {
    echo 'meu conteudo' > "$FAKE_HOME/.zshrc"
    for resposta in '
' '' 'talvez
' 'yes
'; do
        run responde "$resposta"
        [ "$status" -eq 0 ]
        [ "$(cat "$FAKE_HOME/.zshrc")" = 'meu conteudo' ]
    done
}

@test "com 's' a alteração é feita" {
    echo 'meu conteudo' > "$FAKE_HOME/.zshrc"
    run responde 's
'
    [ "$status" -eq 0 ]
    grep -qxF '# >>> zsh-setup >>>' "$FAKE_HOME/.zshrc"
}

@test "bloco editado à mão é detectado e só muda com autorização" {
    ja_configurada
    sed -i 's/^ZSH_THEME=.*/ZSH_THEME="meu-tema"/' "$FAKE_HOME/.zshrc"
    run responde 'n
'
    [[ "$output" == *"está diferente"* ]]
    grep -qx 'ZSH_THEME="meu-tema"' "$FAKE_HOME/.zshrc"
}

@test "sem terminal não altera nada e explica o --sim" {
    echo 'meu conteudo' > "$FAKE_HOME/.zshrc"
    run run_lib "$FAKES; main </dev/null"
    [ "$status" -ne 0 ]
    [[ "$output" == *"--sim"* ]]
    [ "$(cat "$FAKE_HOME/.zshrc")" = 'meu conteudo' ]
}

@test "--sim autoriza sem perguntar" {
    echo 'meu conteudo' > "$FAKE_HOME/.zshrc"
    run run_lib "$FAKES; main --sim </dev/null"
    [ "$status" -eq 0 ]
    grep -qxF '# >>> zsh-setup >>>' "$FAKE_HOME/.zshrc"
}

@test "argumento desconhecido é recusado sem alterar nada" {
    run run_lib "$FAKES; main --force"
    [ "$status" -ne 0 ]
    [ ! -e "$FAKE_HOME/.zshrc" ]
}

@test "plugin em outra versão aparece na lista de mudanças" {
    ja_configurada
    ref="$(make_repo "$FAKE_HOME/.oh-my-zsh/custom/plugins/zsh-completions")"
    run run_lib 'plan_changes; printf "%s" "$CHANGES"'
    [[ "$output" == *"atualizar o plugin zsh-completions"* ]]
    [ "$(git -C "$FAKE_HOME/.oh-my-zsh/custom/plugins/zsh-completions" rev-parse HEAD)" = "$ref" ]
}

@test "com terminal de verdade a pergunta aparece e a resposta vale" {
    command -v script >/dev/null || skip "comando script indisponível"
    echo 'meu conteudo' > "$FAKE_HOME/.zshrc"
    printf '. "%s"\n%s\nmain\n' "$LIB" "$FAKES" > "$SANDBOX/tty.sh"
    run bash -c 'printf "n\n" | "$1" -qec "env -i HOME=\"$2\" PATH=\"$3\" LOG=\"$4\" dash \"$5\"" /dev/null' \
        _ "$(command -v script)" "$FAKE_HOME" "$STUBS:$TOOLS" "$LOG" "$SANDBOX/tty.sh"
    [[ "$output" == *"[s/N]"* ]]
    [ "$(cat "$FAKE_HOME/.zshrc")" = 'meu conteudo' ]
}

@test "sem chsh no sistema, o shell padrão não fica pendente para sempre" {
    ja_configurada
    rm "$STUBS/chsh"
    FAKE_SHELL=/bin/ash run run_lib "$FAKES; main </dev/null"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Nada a alterar"* ]]
}

# --- Validação do ambiente e da configuração ------------------------------------

# Roda o script inteiro com um HOME específico ("__ausente__" = variável não definida)
roda_com_home() {
    if [ "$1" = "__ausente__" ]; then
        env -i PATH="${STUBS}:${TOOLS}" LOG="$LOG" dash "$SCRIPT" --sim
    else
        env -i HOME="$1" PATH="${STUBS}:${TOOLS}" LOG="$LOG" dash "$SCRIPT" --sim
    fi
}

@test "[S5] HOME ausente, vazio, relativo, '/' ou inexistente: erro claro e nada criado" {
    cd "$SANDBOX"
    for valor in __ausente__ "" relativo / "$SANDBOX/nao-existe"; do
        run roda_com_home "$valor"
        [ "$status" -ne 0 ]
        [[ "$output" == *"ERRO"* ]]
        [[ "$output" == *"HOME"* ]]
    done
    [ ! -e "$SANDBOX/nao-existe" ]
    [ ! -e "$SANDBOX/relativo" ]
}

@test "[S5] configuração inválida é recusada antes de qualquer alteração" {
    casos=(
        's|^OHMYZSH_DIR=.*|OHMYZSH_DIR=""|'
        's|^OHMYZSH_DIR=.*|OHMYZSH_DIR="relativo/omz"|'
        's|^OHMYZSH_DIR=.*|OHMYZSH_DIR="/tmp/a\\"b"|'
        's|^OHMYZSH_DIR=.*|OHMYZSH_DIR=\x27/tmp/a$b\x27|'
        's|^ZSH_CUSTOM_DIR=.*|ZSH_CUSTOM_DIR=""|'
        's|^REF_COMPLETIONS=.*|REF_COMPLETIONS=""|'
        's|^REF_COMPLETIONS=.*|REF_COMPLETIONS="abc123"|'
        's|^REF_AUTOSUGGESTIONS=.*|REF_AUTOSUGGESTIONS="zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz"|'
        's|^REF_OHMYZSH_INSTALLER=.*|REF_OHMYZSH_INSTALLER="master"|'
        's|^ZSH_THEME_NAME=.*|ZSH_THEME_NAME="a\\"b"|'
        's|^ZSH_THEME_NAME=.*|ZSH_THEME_NAME="a b"|'
        's|^BACKUP_ZSHRC=.*|BACKUP_ZSHRC="talvez"|'
        's|^SET_DEFAULT_SHELL=.*|SET_DEFAULT_SHELL="sim"|'
    )
    for expr in "${casos[@]}"; do
        sed "$expr" "$SCRIPT" > "$SANDBOX/s.sh"
        run in_sandbox dash "$SANDBOX/s.sh" --sim
        echo "caso: $expr"
        echo "$output"
        [ "$status" -ne 0 ]
        [[ "$output" == *"ERRO"* ]]
        [ ! -e "$FAKE_HOME/.zshrc" ]
        [ ! -e "$FAKE_HOME/.oh-my-zsh" ]
    done
}

@test "[S3] HOME com espaço, aspas, \$, parênteses e & funciona e a 2ª execução não muda nada" {
    for nome in 'home com espaço' "home'aspas" 'home$cifrao' 'home(parenteses)' 'home&e;ponto'; do
        FAKE_HOME="$SANDBOX/$nome"
        mkdir -p "$FAKE_HOME"
        run run_lib "$FAKES; main --sim"
        echo "[$nome] $output"
        [ "$status" -eq 0 ]
        FAKE_SHELL=/bin/zsh run run_lib "$FAKES; main </dev/null"
        [ "$status" -eq 0 ]
        [[ "$output" == *"Nada a alterar"* ]]
        zsh -n "$FAKE_HOME/.zshrc"
        ! grep -qF "$nome" "$FAKE_HOME/.zshrc"
    done
}

# --- Trava contra execuções simultâneas -------------------------------------------

@test "[S8] execução em andamento (PID vivo) faz a segunda ser recusada, em dash, bash e zsh" {
    sleep 60 & vivo=$!
    ln -s "$vivo" "$FAKE_HOME/.zsh-setup.lock"
    make_full_script
    for interpretador in dash bash zsh; do
        run in_sandbox "$interpretador" "$SANDBOX/script.sh" --sim
        [ "$status" -ne 0 ]
        [[ "$output" == *"outra execução"* ]]
        [ ! -e "$FAKE_HOME/.zshrc" ]
        [ ! -e "$FAKE_HOME/.oh-my-zsh" ]
    done
    kill "$vivo"
}

@test "[S8] trava de processo que já morreu é descartada" {
    sleep 0.1 & morto=$!
    wait "$morto" || true
    ln -s "$morto" "$FAKE_HOME/.zsh-setup.lock"
    run run_lib "$FAKES; main --sim"
    [ "$status" -eq 0 ]
    [[ "$output" == *"trava abandonada"* ]]
}

@test "[S8] trava que não é nossa não é apagada sozinha e a mensagem diz como proceder" {
    mkdir "$FAKE_HOME/.zsh-setup.lock"
    run run_lib "$FAKES; main --sim"
    [ "$status" -ne 0 ]
    [[ "$output" == *"rm -r"* ]]
    [ -d "$FAKE_HOME/.zsh-setup.lock" ]
}

@test "[S8] a trava é liberada no sucesso, no erro, ao cancelar a pergunta e em dash, bash e zsh" {
    make_full_script
    for interpretador in dash bash zsh; do
        FAKE_HOME="$SANDBOX/h-$interpretador"; mkdir -p "$FAKE_HOME"
        run in_sandbox "$interpretador" "$SANDBOX/script.sh" --sim
        [ "$status" -eq 0 ]
        [ ! -e "$FAKE_HOME/.zsh-setup.lock" ]
        # erro no meio do caminho
        FAKE_HOME="$SANDBOX/e-$interpretador"; mkdir -p "$FAKE_HOME"
        FAKE_CURL=fail run in_sandbox "$interpretador" "$SANDBOX/script.sh" --sim
        [ "$status" -ne 0 ]
        [ ! -e "$FAKE_HOME/.zsh-setup.lock" ]
        # resposta "não" à pergunta
        echo conteudo > "$FAKE_HOME/.zshrc"
        run bash -c 'printf "n\n" | "$@"' _ env -i HOME="$FAKE_HOME" PATH="$STUBS:$TOOLS" LOG="$LOG" "$interpretador" "$SANDBOX/script.sh"
        [ ! -e "$FAKE_HOME/.zsh-setup.lock" ]
    done
}

@test "[S8] interromper a execução (SIGTERM) também libera a trava" {
    make_full_script
    # `env` troca de lugar com o dash (exec), então $! é o PID do próprio dash
    env -i HOME="$FAKE_HOME" PATH="$STUBS:$TOOLS" LOG="$LOG" FAKE_CURL=lento \
        dash "$SANDBOX/script.sh" --sim >/dev/null 2>&1 &
    pid=$!
    for _ in $(seq 1 50); do [ -L "$FAKE_HOME/.zsh-setup.lock" ] && break; sleep 0.1; done
    [ -L "$FAKE_HOME/.zsh-setup.lock" ]
    kill -TERM "$pid"
    wait "$pid" || true
    [ ! -e "$FAKE_HOME/.zsh-setup.lock" ]
}

@test "[S8] duas execuções completas ao mesmo tempo: nenhuma corrompe nada" {
    make_full_script
    for rodada in 1 2 3 4 5 6; do
        FAKE_HOME="$SANDBOX/r$rodada"; mkdir -p "$FAKE_HOME"
        in_sandbox dash "$SANDBOX/script.sh" --sim >"$SANDBOX/o1" 2>&1 & a=$!
        in_sandbox dash "$SANDBOX/script.sh" --sim >"$SANDBOX/o2" 2>&1 & b=$!
        ea=0; eb=0
        wait "$a" || ea=$?
        wait "$b" || eb=$?
        # quem não conseguiu a trava recebe a mensagem clara; ninguém falha por outro motivo
        if [ "$ea" -ne 0 ]; then grep -q "outra execução" "$SANDBOX/o1"; fi
        if [ "$eb" -ne 0 ]; then grep -q "outra execução" "$SANDBOX/o2"; fi
        [ "$ea" -eq 0 ] || [ "$eb" -eq 0 ]
        [ "$(grep -cxF '# >>> zsh-setup >>>' "$FAKE_HOME/.zshrc")" -eq 1 ]
        [ ! -e "$FAKE_HOME/.zsh-setup.lock" ]
        for p in zsh-autosuggestions zsh-completions zsh-syntax-highlighting; do
            git -C "$FAKE_HOME/.oh-my-zsh/custom/plugins/$p" fsck --no-progress >/dev/null 2>&1
        done
    done
}

# --- One-liner do README --------------------------------------------------------

# Pega do próprio README as linhas de instalação rápida (a que está escrita é a testada)
linhas_one_liner() {
    grep -E 'mktemp -d.*install_zsh_setup\.sh' "${ROOT_DIR}/README.md"
}

@test "[A1] o README não usa \$(curl ...) dentro de sh -c, onde a falha do curl some" {
    ! grep -nE 'sh -c "\$\(curl' "${ROOT_DIR}/README.md"
    [ "$(linhas_one_liner | wc -l)" -ge 2 ]
}

@test "[A1] one-liner do README: se o download falha, nada é executado e o status é de erro" {
    # sem esta checagem o laço não rodaria (e o teste passaria sem testar nada) se o README mudasse
    [ "$(linhas_one_liner | wc -l)" -ge 2 ]
    while IFS= read -r linha; do
        FAKE_CURL=fail run in_sandbox sh -c "$linha"
        [ "$status" -ne 0 ]
        [[ "$output" != *EXECUTOU* ]]
    done < <(linhas_one_liner)
}

@test "[A1] one-liner do README: com download ok, executa o script baixado e repassa --sim" {
    primeira="$(linhas_one_liner | head -n1)"
    FAKE_CURL=script run in_sandbox sh -c "$primeira"
    [ "$status" -eq 0 ]
    [[ "$output" == *EXECUTOU* ]]
    ultima="$(linhas_one_liner | tail -n1)"
    [[ "$ultima" == *" --sim)" ]]
}

@test "[A1] one-liner do README não deixa variável solta no shell de quem copiou" {
    [ "$(linhas_one_liner | wc -l)" -ge 2 ]
    while IFS= read -r linha; do
        [[ "$linha" == "("*")" ]]
    done < <(linhas_one_liner)
}

# --- Limites de tempo na rede -----------------------------------------------------

@test "[S9] o curl tem limite de conexão, de duração total e tenta de novo em falha passageira" {
    run run_lib 'install_oh_my_zsh'
    [ "$status" -eq 0 ]
    grep -q -- '--connect-timeout' "$LOG/curl"
    grep -q -- '--max-time' "$LOG/curl"
    grep -q -- '--retry' "$LOG/curl"
}

@test "[S9] o git não fica esperando senha nem conexão parada" {
    real_git="$(command -v git)"
    stub git <<STUB
echo "\$GIT_TERMINAL_PROMPT \$GIT_HTTP_LOW_SPEED_LIMIT \$GIT_HTTP_LOW_SPEED_TIME" >> "\$LOG/gitenv"
exec "$real_git" "\$@"
STUB
    ref="$(make_repo "$SANDBOX/origem")"
    run run_lib "install_custom_plugin p 'file://$SANDBOX/origem' $ref"
    [ "$status" -eq 0 ]
    # 0 = nunca pergunta usuário/senha; abandona se ficar abaixo de 1000 B/s por 30 s
    grep -qx '0 1000 30' "$LOG/gitenv"
    ! grep -vqx '0 1000 30' "$LOG/gitenv"
}

# --- Plugin com repositório git danificado ------------------------------------------

# Monta um "Oh My Zsh" que é um repositório git (como o de verdade) e devolve o SHA dele
omz_como_repositorio() {
    mkdir -p "$FAKE_HOME/.oh-my-zsh"
    echo framework > "$FAKE_HOME/.oh-my-zsh/oh-my-zsh.sh"
    git init -q "$FAKE_HOME/.oh-my-zsh"
    commit_repo "$FAKE_HOME/.oh-my-zsh" omz
}

@test "[S4] .git vazio no plugin não deixa o git agir no repositório do Oh My Zsh" {
    pai="$(omz_como_repositorio)"
    mkdir -p "$FAKE_HOME/.oh-my-zsh/custom/plugins/p/.git"
    echo meu > "$FAKE_HOME/.oh-my-zsh/custom/plugins/p/arquivo"
    ref="$(make_repo "$SANDBOX/origem")"
    run run_lib "install_custom_plugin p 'file://$SANDBOX/origem' $ref"
    echo "$output"
    [ "$status" -eq 0 ]
    # o repositório de cima continua exatamente como estava
    [ "$(git -C "$FAKE_HOME/.oh-my-zsh" rev-parse HEAD)" = "$pai" ]
    [ -f "$FAKE_HOME/.oh-my-zsh/oh-my-zsh.sh" ]
    git -C "$FAKE_HOME/.oh-my-zsh" status --short | grep -v 'custom/' | { ! grep .; }
    # o plugin foi refeito no commit certo e o que havia ficou guardado
    [ "$(git -C "$FAKE_HOME/.oh-my-zsh/custom/plugins/p" rev-parse HEAD)" = "$ref" ]
    [ -f "$(ls -d "$FAKE_HOME"/.oh-my-zsh/custom/plugins/p.corrompido.*)/arquivo" ]
}

@test "[S4] .git sem HEAD (arquivo apagado) é tratado como corrompido, nunca como o repositório de cima" {
    pai="$(omz_como_repositorio)"
    ref="$(make_repo "$SANDBOX/origem")"
    run_lib "install_custom_plugin p 'file://$SANDBOX/origem' $ref"
    rm "$FAKE_HOME/.oh-my-zsh/custom/plugins/p/.git/HEAD"
    run run_lib "install_custom_plugin p 'file://$SANDBOX/origem' $ref"
    [ "$status" -eq 0 ]
    [ "$(git -C "$FAKE_HOME/.oh-my-zsh" rev-parse HEAD)" = "$pai" ]
    [ "$(git -C "$FAKE_HOME/.oh-my-zsh/custom/plugins/p" rev-parse HEAD)" = "$ref" ]
}

@test "[S4] a pergunta lista o plugin corrompido e 'n' não move nada" {
    omz_como_repositorio >/dev/null
    mkdir -p "$FAKE_HOME/.oh-my-zsh/custom/plugins/zsh-completions/.git"
    run run_lib 'install_packages() { :; }
        is_interactive() { true; }
        main' <<< 'n'
    [[ "$output" == *"zsh-completions"*"danificado"* ]]
    [ -d "$FAKE_HOME/.oh-my-zsh/custom/plugins/zsh-completions/.git" ]
    [ -z "$(ls -d "$FAKE_HOME"/.oh-my-zsh/custom/plugins/*.corrompido.* 2>/dev/null)" ]
}

@test "[S4] plugin que o usuário alterou à mão não é sobrescrito: aviso e versão dele mantida" {
    ref1="$(make_repo "$SANDBOX/origem")"
    run_lib "install_custom_plugin p 'file://$SANDBOX/origem' $ref1"
    echo "minha edição" > "$FAKE_HOME/.oh-my-zsh/custom/plugins/p/origem.plugin.zsh"
    echo "# outra versão" > "$SANDBOX/origem/origem.plugin.zsh"
    ref2="$(commit_repo "$SANDBOX/origem" segundo)"
    run run_lib "install_custom_plugin p 'file://$SANDBOX/origem' $ref2"
    [ "$status" -eq 0 ]
    [[ "$output" == *"AVISO"* ]]
    grep -qx "minha edição" "$FAKE_HOME/.oh-my-zsh/custom/plugins/p/origem.plugin.zsh"
}

# --- Sem como instalar pacotes: parar antes de perguntar ---------------------------

# Máquina com configuração existente, faltando o curl, sem sudo e sem ser root
sem_como_instalar() {
    rm "$STUBS/curl"
    echo 'meu conteudo' > "$FAKE_HOME/.zshrc"
    stub id <<'STUB'
case "$1" in -u) echo 1000 ;; *) echo tester ;; esac
STUB
    stub apt-get <<'STUB'
echo "$*" >> "$LOG/apt"
STUB
}

@test "[S6] faltam pacotes e não há root nem sudo: o erro vem ANTES da pergunta" {
    sem_como_instalar
    run run_lib 'for_each_plugin() { :; }; is_interactive() { true; }; main' <<< 's'
    [ "$status" -ne 0 ]
    [[ "$output" == *"root ou sudo"* ]]
    [[ "$output" != *"[s/N]"* ]]
    [ ! -e "$LOG/apt" ]
    [ "$(cat "$FAKE_HOME/.zshrc")" = 'meu conteudo' ]
}

@test "[S6] o erro de falta de sudo aparece também com --sim e sem terminal" {
    sem_como_instalar
    run run_lib 'for_each_plugin() { :; }; main --sim </dev/null'
    [ "$status" -ne 0 ]
    [[ "$output" == *"root ou sudo"* ]]
}

@test "[S6] com brew (macOS) não exige sudo" {
    sem_como_instalar
    rm "$STUBS/apt-get"   # no macOS não existe apt-get
    stub brew <<'STUB'
echo "$*" >> "$LOG/brew"
STUB
    run run_lib 'for_each_plugin() { :; }; main --sim </dev/null'
    [[ "$output" != *"root ou sudo"* ]]
    grep -qx 'install curl' "$LOG/brew"
}

@test "[S6] com sudo disponível, a instalação de pacotes segue normal" {
    sem_como_instalar
    sudo_falso
    run run_lib 'for_each_plugin() { :; }; main --sim </dev/null'
    grep -q 'install -y curl' "$LOG/apt"
}

# --- .zshrc em estado estranho -----------------------------------------------------

@test "[S7] .zshrc sem permissão de leitura: erro claro, nada criado" {
    [ "$(id -u)" -ne 0 ] || skip "root lê qualquer arquivo; o teste não se aplica"
    echo x > "$FAKE_HOME/.zshrc"
    chmod 200 "$FAKE_HOME/.zshrc"
    run run_lib 'configure_zshrc'
    [ "$status" -ne 0 ]
    [[ "$output" == *"sem permissão de leitura"* ]]
    [ "$(ls -A "$FAKE_HOME" | wc -l)" -eq 1 ]
}

@test "[S7] .zshrc que é uma pasta: erro claro e a pasta não é tocada" {
    mkdir "$FAKE_HOME/.zshrc"
    touch "$FAKE_HOME/.zshrc/dentro"
    run run_lib 'configure_zshrc'
    [ "$status" -ne 0 ]
    [[ "$output" == *"é uma pasta"* ]]
    [ "$(ls -A "$FAKE_HOME/.zshrc")" = "dentro" ]
}

# --- Cenários do teste em containers Ubuntu (itens 2 e 3) -----------------------------

@test "[item 2] duas execuções seguidas em .zshrc alheio geram exatamente 1 backup" {
    echo 'conteudo alheio' > "$FAKE_HOME/.zshrc"
    run run_lib "$FAKES; main --sim"
    [ "$status" -eq 0 ]
    FAKE_SHELL=/bin/zsh run run_lib "$FAKES; main --sim"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Nada a alterar"* ]]
    [ "$(find "$FAKE_HOME" -maxdepth 1 -name '.zshrc.backup.*' | wc -l)" -eq 1 ]
    grep -qx 'conteudo alheio' "$FAKE_HOME"/.zshrc.backup.*
}

@test "[item 3] shell já é zsh no mesmo caminho: não chama o chsh, mesmo sem USER e SHELL" {
    zsh_path="$(in_sandbox sh -c 'command -v zsh')"
    # env -i já remove USER e SHELL; o teste garante que o script não depende deles
    FAKE_SHELL="$zsh_path" run in_sandbox sh -c 'echo "USER=${USER:-vazio} SHELL=${SHELL:-vazio}"'
    [ "$output" = "USER=vazio SHELL=vazio" ]
    FAKE_SHELL="$zsh_path" run run_lib 'set_default_shell'
    [ "$status" -eq 0 ]
    [[ "$output" == *"já é o seu shell padrão"* ]]
    [ ! -e "$LOG/chsh" ]
}

# --- Dependências escondidas: cmp e awk ------------------------------------------------
# O script usa cmp (comparar o .zshrc) e awk (reescrever o bloco). Em imagens enxutas de
# Fedora, Arch e openSUSE eles não existem. Antes, sem cmp o script achava que o .zshrc
# sempre mudou (um backup novo a cada execução) e, sem awk, morria com "awk: not found".

# Faz o papel de um usuário comum (não root), como em uma conta de verdade
id_nao_root() {
    stub id <<'STUB'
case "$1" in -u) echo 1000 ;; *) echo tester ;; esac
STUB
}

# sudo de mentira: aceita as consultas de permissão (`sudo -n true` e `sudo -v`) e
# executa o resto do comando
sudo_falso() {
    stub sudo <<'STUB'
echo "$*" >> "$LOG/sudo"
if [ "$1" = "-v" ] || [ "$1" = "-n" ]; then exit 0; fi
exec "$@"
STUB
}

# apt-get de mentira que "instala" cmp e awk: cria os comandos na pasta dos stubs,
# apontando para os de verdade. Registra os argumentos em $LOG/apt.
apt_que_instala() {
    local real_cmp real_awk
    real_cmp="$(command -v cmp)"
    real_awk="$(command -v awk)"
    stub apt-get <<STUB
echo "\$*" >> "\$LOG/apt"
for p in "\$@"; do
    case "\$p" in
        diffutils) ln -sf "$real_cmp" "$STUBS/cmp" ;;
        gawk) ln -sf "$real_awk" "$STUBS/awk" ;;
    esac
done
STUB
}

@test "[H1] cada comando obrigatório aponta para o pacote certo" {
    run run_lib 'printf "%s %s %s %s %s" "$(package_for zsh)" "$(package_for git)" "$(package_for curl)" "$(package_for cmp)" "$(package_for awk)"'
    [ "$status" -eq 0 ]
    [ "$output" = "zsh git curl diffutils gawk" ]
}

@test "[H1] sem cmp, o plano lista o pacote diffutils" {
    rm "$TOOLS/cmp"
    run run_lib 'plan_changes; printf "%s" "$CHANGES"'
    [ "$status" -eq 0 ]
    [[ "$output" == *"instalar os pacotes: diffutils"* ]]
}

@test "[H1] sem awk e com bloco no .zshrc, o plano não quebra e avisa que vai conferir depois" {
    run_lib 'configure_zshrc'
    rm "$TOOLS/awk"
    run run_lib 'plan_changes; printf "%s" "$CHANGES"'
    [ "$status" -eq 0 ]
    [[ "$output" == *"instalar os pacotes: gawk"* ]]
    [[ "$output" == *"conferir o bloco do zsh-setup"* ]]
}

@test "[H1] sem awk e sem bloco no .zshrc, a substituição já aparece no plano" {
    echo 'meu conteudo' > "$FAKE_HOME/.zshrc"
    rm "$TOOLS/awk"
    run run_lib 'plan_changes; printf "%s" "$CHANGES"'
    [ "$status" -eq 0 ]
    [[ "$output" == *"substituir o seu"* ]]
}

@test "[H1] sem cmp e sem awk: instala diffutils e gawk e termina bem" {
    make_full_script
    rm "$TOOLS/cmp" "$TOOLS/awk"
    apt_que_instala
    sudo_falso
    id_nao_root
    run in_sandbox dash "$SANDBOX/script.sh" --sim
    echo "$output"
    [ "$status" -eq 0 ]
    grep -q 'install -y diffutils gawk' "$LOG/apt"
    zsh -n "$FAKE_HOME/.zshrc"
}

@test "[H1] sem cmp, duas execuções seguidas geram no máximo 1 backup" {
    make_full_script
    echo 'meu conteudo' > "$FAKE_HOME/.zshrc"
    rm "$TOOLS/cmp"
    apt_que_instala
    sudo_falso
    id_nao_root
    run in_sandbox dash "$SANDBOX/script.sh" --sim
    [ "$status" -eq 0 ]
    FAKE_SHELL=/bin/zsh run in_sandbox dash "$SANDBOX/script.sh" --sim
    echo "$output"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Nada a alterar"* ]]
    [ "$(ls -A "$FAKE_HOME" | grep -c '^\.zshrc\.backup\.')" -le 1 ]
}

@test "[H1] pacote instalado mas o comando continua ausente: erro claro, sem dizer que deu certo" {
    rm "$TOOLS/awk"
    stub apt-get <<'STUB'
echo "$*" >> "$LOG/apt"
STUB
    sudo_falso
    id_nao_root
    run run_lib 'for_each_plugin() { :; }; main --sim </dev/null'
    [ "$status" -ne 0 ]
    [[ "$output" == *"ainda faltam"*"awk"* ]]
    [[ "$output" != *"Dependências instaladas com sucesso"* ]]
}

@test "[H1] falta cmp e não há gerenciador de pacotes: erro claro e nada alterado" {
    rm "$TOOLS/cmp"
    echo 'meu conteudo' > "$FAKE_HOME/.zshrc"
    sudo_falso
    id_nao_root
    run run_lib 'for_each_plugin() { :; }; main --sim </dev/null'
    [ "$status" -ne 0 ]
    [[ "$output" == *"diffutils"* ]]
    [ "$(cat "$FAKE_HOME/.zshrc")" = 'meu conteudo' ]
    [ ! -e "$FAKE_HOME/.oh-my-zsh" ]
}

@test "[H1] ferramenta básica ausente (mktemp): erro claro antes de qualquer alteração" {
    rm "$TOOLS/mktemp"
    run run_lib 'main --sim </dev/null'
    [ "$status" -ne 0 ]
    [[ "$output" == *"ferramentas básicas"*"mktemp"* ]]
    [ "$(ls -A "$FAKE_HOME" | wc -l)" -eq 0 ]
}

# --- Sistemas atômicos (Silverblue, Kinoite, Bazzite) ------------------------------------
# Neles o sistema é somente leitura: pacote novo entra por `rpm-ostree install` + reinício,
# e o dnf não serve. O script deve parar ANTES da pergunta, explicando, e nunca chamar o dnf.
# O arquivo marcador (/run/ostree-booted) é trocado pela variável OSTREE_MARKER.

# Máquina atômica com configuração existente, sem o zsh, e um dnf que registra se for chamado
atomico_sem_zsh() {
    rm "$TOOLS/zsh"
    echo 'meu conteudo' > "$FAKE_HOME/.zshrc"
    : > "$SANDBOX/ostree-booted"
    stub dnf <<'STUB'
echo "$*" >> "$LOG/dnf"
STUB
    sudo_falso
    id_nao_root
}

@test "[AT] atômico sem o zsh: para ANTES da pergunta e explica o rpm-ostree" {
    atomico_sem_zsh
    run run_lib "OSTREE_MARKER='$SANDBOX/ostree-booted'; for_each_plugin() { :; }; is_interactive() { true; }; main" <<< 's'
    [ "$status" -ne 0 ]
    [[ "$output" == *"rpm-ostree install zsh"* ]]
    [[ "$output" == *"reinicie"* ]]
    [[ "$output" != *"[s/N]"* ]]
    [ ! -e "$LOG/dnf" ]
    [ ! -e "$LOG/sudo" ]
    [ "$(cat "$FAKE_HOME/.zshrc")" = 'meu conteudo' ]
}

@test "[AT] atômico: o mesmo vale com --sim e sem terminal" {
    atomico_sem_zsh
    run run_lib "OSTREE_MARKER='$SANDBOX/ostree-booted'; for_each_plugin() { :; }; main --sim </dev/null"
    [ "$status" -ne 0 ]
    [[ "$output" == *"rpm-ostree install zsh"* ]]
    [ ! -e "$LOG/dnf" ]
}

@test "[AT] atômico: a mensagem lista todos os pacotes que faltam" {
    atomico_sem_zsh
    rm "$TOOLS/cmp"
    run run_lib "OSTREE_MARKER='$SANDBOX/ostree-booted'; for_each_plugin() { :; }; main --sim </dev/null"
    [ "$status" -ne 0 ]
    [[ "$output" == *"rpm-ostree install zsh diffutils"* ]]
}

@test "[AT] atômico: install_packages nunca chama o dnf, mesmo chamado direto" {
    atomico_sem_zsh
    run run_lib "OSTREE_MARKER='$SANDBOX/ostree-booted'; install_packages"
    [ "$status" -ne 0 ]
    [[ "$output" == *"rpm-ostree install zsh"* ]]
    [ ! -e "$LOG/dnf" ]
}

@test "[AT] atômico sem nada faltando segue normal (só mexe no HOME)" {
    : > "$SANDBOX/ostree-booted"
    echo 'meu conteudo' > "$FAKE_HOME/.zshrc"
    stub dnf <<'STUB'
echo "$*" >> "$LOG/dnf"
STUB
    run run_lib "OSTREE_MARKER='$SANDBOX/ostree-booted'; for_each_plugin() { :; }; install_all_custom_plugins() { :; }; main --sim </dev/null"
    echo "$output"
    [ "$status" -eq 0 ]
    [[ "$output" != *"rpm-ostree"* ]]
    [ ! -e "$LOG/dnf" ]
    grep -qF '# >>> zsh-setup >>>' "$FAKE_HOME/.zshrc"
}

@test "[AT] sem o marcador e com o zsh faltando, o dnf é usado normalmente" {
    atomico_sem_zsh
    run run_lib "OSTREE_MARKER='$SANDBOX/nao-existe'; for_each_plugin() { :; }; main --sim </dev/null"
    grep -q 'install -y zsh' "$LOG/dnf"
    [[ "$output" != *"rpm-ostree"* ]]
}

@test "[AT] OSTREE_MARKER vazio não conta como sistema atômico" {
    atomico_sem_zsh
    run run_lib "OSTREE_MARKER=''; for_each_plugin() { :; }; main --sim </dev/null"
    grep -q 'install -y zsh' "$LOG/dnf"
    [[ "$output" != *"rpm-ostree"* ]]
}

@test "[AT] caminho do marcador com espaço e aspas, vindo do ambiente, é só texto (nada é executado)" {
    atomico_sem_zsh
    cd "$SANDBOX"    # se algo fosse executado, o arquivo "injetado" nasceria aqui
    marcador="$SANDBOX/a b'c\$(touch injetado)"
    : > "$marcador"
    run in_sandbox env OSTREE_MARKER="$marcador" dash -c '. "$0"; for_each_plugin() { :; }; main --sim </dev/null' "$LIB"
    [ "$status" -ne 0 ]
    [[ "$output" == *"rpm-ostree install zsh"* ]]
    [ ! -e "$SANDBOX/injetado" ]
    [ ! -e "$LOG/dnf" ]
}

# --- Conta sem permissão de sudo: parar antes da pergunta ------------------------------------
# O sudo existe, mas esta conta não pode usá-lo (ou não há terminal para a senha). O script
# roda `sudo -v` antes de perguntar: se falhar, explica e sai sem alterar nada. Quando passa,
# o sudo guarda a senha por alguns minutos e a instalação não precisa pedir de novo.

# sudo que recusa: `sudo -v` falha, e qualquer outro uso fica registrado em $LOG/sudo-executou
sudo_que_nega() {
    stub sudo <<'STUB'
echo "$*" >> "$LOG/sudo"
if [ "$1" = "-v" ] || [ "$1" = "-n" ]; then
    echo "Sorry, user tester may not run sudo on this host." >&2
    exit 1
fi
echo "$*" >> "$LOG/sudo-executou"
exec "$@"
STUB
}

# Tira o curl do PATH e cria um apt-get que o "instala" (devolve o curl de teste),
# registrando a chamada. Assim o script segue até o fim depois da instalação.
apt_que_instala_curl() {
    mv "$STUBS/curl" "$SANDBOX/curl-guardado"
    stub apt-get <<STUB
echo "\$*" >> "\$LOG/apt"
cp "$SANDBOX/curl-guardado" "$STUBS/curl"
STUB
}

# Faltando o curl, com .zshrc existente (a pergunta apareceria), conta comum
falta_curl_com_zshrc() {
    echo 'meu conteudo' > "$FAKE_HOME/.zshrc"
    id_nao_root
}

@test "[SU] sudo recusa: explica e sai ANTES da pergunta, sem alterar nada" {
    falta_curl_com_zshrc
    apt_que_instala_curl
    sudo_que_nega
    run run_lib 'for_each_plugin() { :; }; is_interactive() { true; }; main' <<< 's'
    [ "$status" -ne 0 ]
    [[ "$output" == *"permissão de sudo"* ]]
    [[ "$output" == *"terminal"* ]]
    [[ "$output" == *"Nada foi alterado"* ]]
    [[ "$output" != *"[s/N]"* ]]
    [ ! -e "$LOG/apt" ]
    [ ! -e "$LOG/sudo-executou" ]
    [ "$(cat "$FAKE_HOME/.zshrc")" = 'meu conteudo' ]
    [ ! -e "$FAKE_HOME/.oh-my-zsh" ]
}

@test "[SU] sudo recusa: o mesmo vale com --sim e sem terminal" {
    falta_curl_com_zshrc
    apt_que_instala_curl
    sudo_que_nega
    run run_lib 'for_each_plugin() { :; }; main --sim </dev/null'
    [ "$status" -ne 0 ]
    [[ "$output" == *"permissão de sudo"* ]]
    [ ! -e "$LOG/apt" ]
    [ "$(cat "$FAKE_HOME/.zshrc")" = 'meu conteudo' ]
}

@test "[SU] sudo recusa em silêncio (só o status de erro): o script também para" {
    falta_curl_com_zshrc
    apt_que_instala_curl
    stub sudo <<'STUB'
exit 1
STUB
    run run_lib 'for_each_plugin() { :; }; main --sim </dev/null'
    [ "$status" -ne 0 ]
    [[ "$output" == *"permissão de sudo"* ]]
    [ ! -e "$LOG/apt" ]
}

@test "[SU] o sudo só diz 'ok' mas sai com erro: vale o status, não o texto" {
    falta_curl_com_zshrc
    apt_que_instala_curl
    stub sudo <<'STUB'
echo "ok, tudo certo"
exit 1
STUB
    run run_lib 'for_each_plugin() { :; }; main --sim </dev/null'
    [ "$status" -ne 0 ]
    [ ! -e "$LOG/apt" ]
}

@test "[SU] sudo liberado: a consulta roda uma única vez, antes da instalação" {
    falta_curl_com_zshrc
    apt_que_instala_curl
    sudo_falso
    run run_lib 'for_each_plugin() { :; }; install_all_custom_plugins() { :; }; main --sim </dev/null'
    echo "$output"
    [ "$status" -eq 0 ]
    [ "$(grep -cE '^(-n true|-v)$' "$LOG/sudo")" -eq 1 ]
    [ "$(head -n 1 "$LOG/sudo")" = "-n true" ]
    grep -q 'install -y curl' "$LOG/apt"
}

@test "[SU] root não chama o sudo -v" {
    stub id <<'STUB'
echo 0
STUB
    apt_que_instala_curl
    sudo_falso
    run run_lib 'for_each_plugin() { :; }; install_all_custom_plugins() { :; }; main --sim </dev/null'
    [ "$status" -eq 0 ]
    [ ! -e "$LOG/sudo" ]
    grep -q 'install -y curl' "$LOG/apt"
}

@test "[SU] sem pacote faltando, o sudo nem é chamado" {
    id_nao_root
    sudo_que_nega
    run run_lib 'for_each_plugin() { :; }; install_all_custom_plugins() { :; }; main --sim </dev/null'
    [ "$status" -eq 0 ]
    [ ! -e "$LOG/sudo" ]
}

@test "[SU] sem sudo nenhum, a mensagem antiga (root ou sudo) continua valendo" {
    falta_curl_com_zshrc
    apt_que_instala_curl
    run run_lib 'for_each_plugin() { :; }; main --sim </dev/null'
    [ "$status" -ne 0 ]
    [[ "$output" == *"root ou sudo"* ]]
}

# O sudo -v é mais exigente que o sudo comum: com a opção verifypw=all, ele pede senha se QUALQUER
# regra do usuário não tiver NOPASSWD. O openSUSE traz "ALL ALL=(ALL) ALL" por padrão e a regra
# NOPASSWD do usuário vem depois: o sudo comum passa (vale a última), o `sudo -v` pede senha.
# Foi o teste em container (openSUSE) que mostrou isso. A consulta sem senha vem primeiro.
@test "[SU] sudo -v exige senha mas o sudo sem senha funciona (openSUSE): o script segue" {
    falta_curl_com_zshrc
    apt_que_instala_curl
    stub sudo <<'STUB'
echo "$*" >> "$LOG/sudo"
if [ "$1" = "-n" ] && [ "$2" = "true" ]; then exit 0; fi
if [ "$1" = "-v" ]; then echo "sudo: a password is required" >&2; exit 1; fi
exec "$@"
STUB
    run run_lib 'for_each_plugin() { :; }; install_all_custom_plugins() { :; }; main --sim </dev/null'
    echo "$output"
    [ "$status" -eq 0 ]
    grep -q 'install -y curl' "$LOG/apt"
}

@test "[SU] sem NOPASSWD, com terminal: o sudo -v pede a senha e o script segue" {
    falta_curl_com_zshrc
    apt_que_instala_curl
    stub sudo <<'STUB'
echo "$*" >> "$LOG/sudo"
if [ "$1" = "-n" ]; then echo "sudo: a password is required" >&2; exit 1; fi
if [ "$1" = "-v" ]; then exit 0; fi
exec "$@"
STUB
    run run_lib 'for_each_plugin() { :; }; install_all_custom_plugins() { :; }; main --sim </dev/null'
    [ "$status" -eq 0 ]
    [ "$(sed -n 1p "$LOG/sudo")" = "-n true" ]
    [ "$(sed -n 2p "$LOG/sudo")" = "-v" ]
    grep -q 'install -y curl' "$LOG/apt"
}

# --- Auditoria da fase 4: ferramenta presente mas com defeito ----------------------------------
# F1: um awk que existe, devolve vazio e sai com status 0 fazia o script trocar o .zshrc do
# usuário por um arquivo de 0 bytes. O resultado é conferido antes de trocar qualquer coisa.

# .zshrc já gerenciado, com uma linha do usuário depois do bloco
zshrc_com_bloco_e_linha_do_usuario() {
    run_lib 'configure_zshrc'
    echo 'minha linha importante' >> "$FAKE_HOME/.zshrc"
    cp "$FAKE_HOME/.zshrc" "$SANDBOX/zshrc-original"
}

@test "[F1] awk que devolve vazio e sai com sucesso: erro claro, .zshrc intacto e sem backup" {
    zshrc_com_bloco_e_linha_do_usuario
    rm "$TOOLS/awk"
    stub awk <<'STUB'
exit 0
STUB
    run run_lib 'for_each_plugin() { :; }; main --sim </dev/null'
    echo "$output"
    [ "$status" -ne 0 ]
    [[ "$output" == *"awk"* ]]
    [[ "$output" == *"Nada foi alterado"* ]]
    cmp -s "$FAKE_HOME/.zshrc" "$SANDBOX/zshrc-original"
    [ "$(ls -A "$FAKE_HOME" | grep -c backup)" -eq 0 ]
}

@test "[F1] awk que perde as linhas do usuário (só imprime o bloco) também é barrado" {
    zshrc_com_bloco_e_linha_do_usuario
    rm "$TOOLS/awk"
    # o awk do script recebe -v block=ARQUIVO; este falso imprime só esse arquivo
    stub awk <<'STUB'
for a in "$@"; do case "$a" in block=*) f="${a#block=}" ;; esac; done
cat "$f"
STUB
    run run_lib 'for_each_plugin() { :; }; main --sim </dev/null'
    [ "$status" -ne 0 ]
    [[ "$output" == *"Nada foi alterado"* ]]
    cmp -s "$FAKE_HOME/.zshrc" "$SANDBOX/zshrc-original"
}

@test "[F1] awk que duplica o arquivo também é barrado" {
    zshrc_com_bloco_e_linha_do_usuario
    rm "$TOOLS/awk"
    # o último argumento do awk do script é o arquivo de entrada; este falso o imprime 2 vezes
    stub awk <<'STUB'
for a in "$@"; do f="$a"; done
cat "$f" "$f"
STUB
    run run_lib 'for_each_plugin() { :; }; main --sim </dev/null'
    [ "$status" -ne 0 ]
    cmp -s "$FAKE_HOME/.zshrc" "$SANDBOX/zshrc-original"
}

@test "[F1] com o awk de verdade, a linha do usuário continua no .zshrc depois da reescrita" {
    zshrc_com_bloco_e_linha_do_usuario
    sed -i 's/^ZSH_THEME=.*/ZSH_THEME="outro"/' "$FAKE_HOME/.zshrc"
    run run_lib 'configure_zshrc'
    [ "$status" -eq 0 ]
    grep -qx 'minha linha importante' "$FAKE_HOME/.zshrc"
    grep -q "ZSH_THEME=\"bira\"" "$FAKE_HOME/.zshrc"
}

# F2: o cmp tem três resultados: 0 = iguais, 1 = diferentes, 2 ou mais = ERRO (arquivo ilegível,
# por exemplo). O script tratava o erro como "diferente" e reescrevia o .zshrc com backup novo
# a cada execução.

@test "[F2] cmp que dá erro (status 2): erro claro, .zshrc intacto e sem backup" {
    run_lib 'configure_zshrc'
    cp "$FAKE_HOME/.zshrc" "$SANDBOX/zshrc-original"
    rm "$TOOLS/cmp"
    stub cmp <<'STUB'
exit 2
STUB
    run run_lib 'for_each_plugin() { :; }; main --sim </dev/null'
    echo "$output"
    [ "$status" -ne 0 ]
    [[ "$output" == *"cmp"*"status 2"* ]]
    [[ "$output" == *"não foi alterado"* ]]
    cmp -s "$FAKE_HOME/.zshrc" "$SANDBOX/zshrc-original"
    [ "$(ls -A "$FAKE_HOME" | grep -c backup)" -eq 0 ]
}

@test "[F2] cmp que dá erro, em várias execuções seguidas: nenhum backup é criado" {
    echo 'meu conteudo' > "$FAKE_HOME/.zshrc"
    rm "$TOOLS/cmp"
    stub cmp <<'STUB'
exit 2
STUB
    for i in 1 2 3; do
        run run_lib 'for_each_plugin() { :; }; install_all_custom_plugins() { :; }; main --sim </dev/null'
    done
    [ "$(ls -A "$FAKE_HOME" | grep -c '^\.zshrc\.backup\.')" -eq 0 ]
    [ "$(cat "$FAKE_HOME/.zshrc")" = 'meu conteudo' ]
}

@test "[F2] cmp que acusa diferença (status 1) continua reescrevendo o bloco" {
    run_lib 'configure_zshrc'
    sed -i 's/^ZSH_THEME=.*/ZSH_THEME="outro"/' "$FAKE_HOME/.zshrc"
    run run_lib 'configure_zshrc'
    [ "$status" -eq 0 ]
    grep -q 'ZSH_THEME="bira"' "$FAKE_HOME/.zshrc"
}

@test "[F2] cmp que acusa igualdade (status 0) continua dizendo que está atualizado" {
    run_lib 'configure_zshrc'
    run run_lib 'configure_zshrc'
    [ "$status" -eq 0 ]
    [[ "$output" == *"já está atualizado"* ]]
}

# --- Sistema atômico COM Homebrew (Bazzite e parecidos) ------------------------------------------
# O Homebrew instala dentro da pasta do usuário, sem root e sem mexer no sistema (que é somente
# leitura). Havendo brew, o script o usa em vez de parar. E, como o brew não usa sudo, o sudo
# também não é consultado nesse caso (vale para o macOS, que tem sudo e brew).

# Atômico sem o zsh, com um brew de mentira que "instala" o zsh e um sudo que recusa tudo
atomico_com_brew() {
    local real_zsh
    real_zsh="$(command -v zsh)"
    atomico_sem_zsh
    sudo_que_nega
    stub brew <<STUB
echo "\$*" >> "\$LOG/brew"
ln -sf "$real_zsh" "$STUBS/zsh"
STUB
}

@test "[AB] atômico com brew: instala com o brew, sem dnf e sem sudo" {
    atomico_com_brew
    run run_lib "OSTREE_MARKER='$SANDBOX/ostree-booted'; for_each_plugin() { :; }; install_all_custom_plugins() { :; }; main --sim </dev/null"
    echo "$output"
    [ "$status" -eq 0 ]
    grep -qx 'install zsh' "$LOG/brew"
    [ ! -e "$LOG/dnf" ]
    [ ! -e "$LOG/sudo" ]
    [[ "$output" != *"rpm-ostree"* ]]
}

@test "[AB] atômico com brew: a pergunta de confirmação aparece, o script não para" {
    atomico_com_brew
    run run_lib "OSTREE_MARKER='$SANDBOX/ostree-booted'; for_each_plugin() { :; }; install_all_custom_plugins() { :; }; is_interactive() { true; }; main" <<< 's'
    [ "$status" -eq 0 ]
    [[ "$output" == *"[s/N]"* ]]
    grep -qx 'install zsh' "$LOG/brew"
}

@test "[AB] atômico com brew: install_packages chamado direto usa o brew e nunca o dnf" {
    atomico_com_brew
    run run_lib "OSTREE_MARKER='$SANDBOX/ostree-booted'; install_packages"
    [ "$status" -eq 0 ]
    grep -qx 'install zsh' "$LOG/brew"
    [ ! -e "$LOG/dnf" ]
}

@test "[AB] atômico sem brew: a mensagem de parada sugere o Homebrew como alternativa" {
    atomico_sem_zsh
    run run_lib "OSTREE_MARKER='$SANDBOX/ostree-booted'; for_each_plugin() { :; }; main --sim </dev/null"
    [ "$status" -ne 0 ]
    [[ "$output" == *"rpm-ostree install zsh"* ]]
    [[ "$output" == *"Homebrew"* ]]
    [ ! -e "$LOG/dnf" ]
}

@test "[AB] fora de sistema atômico, com apt e brew instalados, o apt tem prioridade" {
    falta_curl_com_zshrc
    apt_que_instala_curl
    sudo_falso
    stub brew <<'STUB'
echo "$*" >> "$LOG/brew"
STUB
    run run_lib 'for_each_plugin() { :; }; install_all_custom_plugins() { :; }; main --sim </dev/null'
    [ "$status" -eq 0 ]
    grep -q 'install -y curl' "$LOG/apt"
    [ ! -e "$LOG/brew" ]
}

@test "[AB] gerenciador brew (macOS): não consulta o sudo, mesmo havendo sudo" {
    falta_curl_com_zshrc
    mv "$STUBS/curl" "$SANDBOX/curl-guardado"
    stub brew <<STUB
echo "\$*" >> "\$LOG/brew"
cp "$SANDBOX/curl-guardado" "$STUBS/curl"
STUB
    sudo_que_nega
    run run_lib 'for_each_plugin() { :; }; install_all_custom_plugins() { :; }; main --sim </dev/null'
    echo "$output"
    [ "$status" -eq 0 ]
    grep -qx 'install curl' "$LOG/brew"
    [ ! -e "$LOG/sudo" ]
}
