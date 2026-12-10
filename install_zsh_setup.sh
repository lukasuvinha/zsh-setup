#!/usr/bin/env bash
# ==============================================================================
# Script de Instalação e Configuração do ZSH + Oh My Zsh
# ==============================================================================
# Compatível com: Bash e Zsh (pode ser executado com `bash`, `zsh` ou `./`)
# O que este script faz:
#   1. Instala dependências básicas (zsh, git, curl)
#   2. Instala o Oh My Zsh (modo não-interativo)
#   3. Instala plugins/extensões customizadas no Oh My Zsh
#   4. Configura o ~/.zshrc com tema, plugins, PATH, NVM e seus aliases
#   5. Define o Zsh como shell padrão (opcional)
# ==============================================================================

set -eu

# Garante comportamento previsível caso seja executado diretamente no Zsh
if [ -n "${ZSH_VERSION:-}" ]; then
    emulate -L sh
fi

# ==============================================================================
# SEÇÃO 0: CONFIGURAÇÕES EDITÁVEIS (EDITE AQUI MANUALMENTE)
# ==============================================================================

# Tema do Oh My Zsh (veja mais em: https://github.com/ohmyzsh/ohmyzsh/wiki/Themes)
ZSH_THEME_NAME="bira"

# Diretório de instalação do Oh My Zsh
OHMYZSH_DIR="${HOME}/.oh-my-zsh"
ZSH_CUSTOM_DIR="${OHMYZSH_DIR}/custom"

# Fazer backup do ~/.zshrc atual antes de sobrescrever? ("true" ou "false")
BACKUP_ZSHRC="true"

# Definir o Zsh como shell padrão do usuário via chsh? ("true" ou "false")
SET_DEFAULT_SHELL="true"

# ==============================================================================
# FUNÇÕES AUXILIARES (LOG E UTILITÁRIOS)
# ==============================================================================

log_info() {
    printf '[INFO] %s\n' "$1"
}

log_ok() {
    printf '[OK]   %s\n' "$1"
}

log_warn() {
    printf '[AVISO] %s\n' "$1"
}

log_err() {
    printf '[ERRO] %s\n' "$1" >&2
}

# ==============================================================================
# SEÇÃO 1: INSTALAÇÃO DE DEPENDÊNCIAS (zsh, git, curl)
# ==============================================================================
# Detecta o gerenciador de pacotes do sistema e instala o que estiver faltando.

install_packages() {
    MISSING_PKGS=""

    for pkg in zsh git curl; do
        if ! command -v "$pkg" >/dev/null 2>&1; then
            MISSING_PKGS="${MISSING_PKGS} ${pkg}"
        fi
    done

    if [ -z "$MISSING_PKGS" ]; then
        log_ok "Dependências (zsh, git, curl) já estão instaladas."
        return 0
    fi

    log_info "Instalando pacotes ausentes:${MISSING_PKGS}"

    SUDO_CMD=""
    if [ "$(id -u)" -ne 0 ] && command -v sudo >/dev/null 2>&1; then
        SUDO_CMD="sudo"
    fi

    if command -v apt-get >/dev/null 2>&1; then
        $SUDO_CMD apt-get update
        # shellcheck disable=SC2086
        $SUDO_CMD env DEBIAN_FRONTEND=noninteractive apt-get install -y $MISSING_PKGS
    elif command -v dnf >/dev/null 2>&1; then
        # shellcheck disable=SC2086
        $SUDO_CMD dnf install -y $MISSING_PKGS
    elif command -v yum >/dev/null 2>&1; then
        # shellcheck disable=SC2086
        $SUDO_CMD yum install -y $MISSING_PKGS
    elif command -v pacman >/dev/null 2>&1; then
        # shellcheck disable=SC2086
        $SUDO_CMD pacman -Sy --noconfirm $MISSING_PKGS
    elif command -v zypper >/dev/null 2>&1; then
        # shellcheck disable=SC2086
        $SUDO_CMD zypper install -y $MISSING_PKGS
    elif command -v apk >/dev/null 2>&1; then
        # shellcheck disable=SC2086
        $SUDO_CMD apk add --no-cache $MISSING_PKGS
    elif command -v brew >/dev/null 2>&1; then
        # shellcheck disable=SC2086
        brew install $MISSING_PKGS
    else
        log_err "Gerenciador de pacotes não reconhecido. Instale manualmente:${MISSING_PKGS}"
        exit 1
    fi

    log_ok "Dependências instaladas com sucesso."
}

# ==============================================================================
# SEÇÃO 2: INSTALAÇÃO DO OH MY ZSH
# ==============================================================================
# Instala o Oh My Zsh sem abrir o Zsh automaticamente (RUNZSH=no) e sem
# rodar chsh dentro do instalador (CHSH=no).

install_oh_my_zsh() {
    if [ -d "$OHMYZSH_DIR" ]; then
        log_ok "Oh My Zsh já está instalado em ${OHMYZSH_DIR}."
        return 0
    fi

    log_info "Instalando Oh My Zsh em ${OHMYZSH_DIR}..."
    ZSH="$OHMYZSH_DIR" RUNZSH=no CHSH=no KEEP_ZSHRC=yes sh -c \
        "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)"
    log_ok "Oh My Zsh instalado."
}

# ==============================================================================
# SEÇÃO 3: INSTALAÇÃO DE EXTENSÕES / PLUGINS CUSTOMIZADOS
# ==============================================================================
# Para adicionar um novo plugin externo, basta adicionar uma nova chamada:
#   install_custom_plugin "nome-do-plugin" "https://url-do-repositorio.git"
# E depois incluí-lo na lista `plugins=(...)` na Seção 4.

install_custom_plugin() {
    PLUGIN_NAME="$1"
    PLUGIN_REPO="$2"
    PLUGIN_DEST="${ZSH_CUSTOM_DIR}/plugins/${PLUGIN_NAME}"

    if [ -d "$PLUGIN_DEST" ]; then
        log_info "Atualizando plugin ${PLUGIN_NAME}..."
        git -C "$PLUGIN_DEST" pull --ff-only >/dev/null 2>&1 || \
            log_warn "Não foi possível atualizar ${PLUGIN_NAME} (mantendo versão atual)."
    else
        log_info "Clonando plugin ${PLUGIN_NAME}..."
        git clone --depth=1 "$PLUGIN_REPO" "$PLUGIN_DEST"
    fi
}

install_all_custom_plugins() {
    mkdir -p "${ZSH_CUSTOM_DIR}/plugins"

    # Sugestões automáticas baseadas no histórico
    install_custom_plugin "zsh-autosuggestions" "https://github.com/zsh-users/zsh-autosuggestions.git"

    # Autocompletar adicional para dezenas de ferramentas
    install_custom_plugin "zsh-completions" "https://github.com/zsh-users/zsh-completions.git"

    # Realce de sintaxe em tempo real no terminal
    install_custom_plugin "zsh-syntax-highlighting" "https://github.com/zsh-users/zsh-syntax-highlighting.git"

    log_ok "Plugins customizados instalados/atualizados."
}

# ==============================================================================
# SEÇÃO 4: CONFIGURAÇÃO DO ~/.zshrc (TEMA, PLUGINS, PATH, NVM E ALIASES)
# ==============================================================================
# Edite o bloco abaixo para adicionar ou remover plugins padrão, variáveis de
# ambiente ou aliases pessoais.

configure_zshrc() {
    ZSHRC_FILE="${HOME}/.zshrc"

    if [ -f "$ZSHRC_FILE" ] && [ "$BACKUP_ZSHRC" = "true" ]; then
        BACKUP_FILE="${ZSHRC_FILE}.backup.$(date +%Y%m%d_%H%M%S)"
        cp "$ZSHRC_FILE" "$BACKUP_FILE"
        log_info "Backup do .zshrc antigo salvo em: ${BACKUP_FILE}"
    fi

    log_info "Gerando novo ${ZSHRC_FILE}..."

    cat > "$ZSHRC_FILE" <<EOF
# ==============================================================================
# Configuração do ZSH + Oh My Zsh
# Gerado por: install_zsh_setup.sh
# ==============================================================================

# Caminho da instalação do Oh My Zsh
export ZSH="${OHMYZSH_DIR}"

# ------------------------------------------------------------------------------
# TEMA
# ------------------------------------------------------------------------------
ZSH_THEME="${ZSH_THEME_NAME}"

# ------------------------------------------------------------------------------
# PLUGINS (EXTENSÕES)
# ------------------------------------------------------------------------------
# Plugins padrão ficam em \$ZSH/plugins/
# Plugins customizados ficam em \$ZSH_CUSTOM/plugins/
plugins=(
    git
    sudo
    colored-man-pages
    command-not-found
    zsh-autosuggestions
    zsh-completions
    zsh-syntax-highlighting
)

# Carrega o Oh My Zsh
source "\$ZSH/oh-my-zsh.sh"

# ------------------------------------------------------------------------------
# VARIÁVEIS DE AMBIENTE E PATH
# ------------------------------------------------------------------------------
export PATH="\$HOME/.local/bin:\$PATH"

# NVM (Node Version Manager) - carrega se estiver instalado
export NVM_DIR="\$HOME/.nvm"
[ -s "\$NVM_DIR/nvm.sh" ] && \\. "\$NVM_DIR/nvm.sh"
[ -s "\$NVM_DIR/bash_completion" ] && \\. "\$NVM_DIR/bash_completion"

# ------------------------------------------------------------------------------
# ALIASES PESSOAIS
# ------------------------------------------------------------------------------
# Adicione, remova ou edite seus aliases abaixo:

alias zshconfig="mate ~/.zshrc"
alias ohmyzsh="mate ~/.oh-my-zsh"
alias prowlarr-custom-indexer="cd /mnt/hd2tb/media-server/prowlarr/config/Definitions/Custom"
alias screensaver="cmatrix && exit"
alias astrotest="npm install; npm run dev; npm test; npm run build; npm run preview"
EOF

    log_ok "${ZSHRC_FILE} configurado com sucesso."
}

# ==============================================================================
# SEÇÃO 5: DEFINIR ZSH COMO SHELL PADRÃO
# ==============================================================================

set_default_shell() {
    if [ "$SET_DEFAULT_SHELL" != "true" ]; then
        log_info "Alteração do shell padrão desativada (SET_DEFAULT_SHELL=${SET_DEFAULT_SHELL})."
        return 0
    fi

    ZSH_BIN="$(command -v zsh)"
    CURRENT_SHELL="${SHELL:-}"
    if command -v getent >/dev/null 2>&1; then
        CURRENT_SHELL="$(getent passwd "$(id -un)" | cut -d: -f7)"
    fi

    if [ "$CURRENT_SHELL" = "$ZSH_BIN" ]; then
        log_ok "Zsh já é o seu shell padrão (${ZSH_BIN})."
        return 0
    fi

    if command -v chsh >/dev/null 2>&1; then
        log_info "Alterando shell padrão para ${ZSH_BIN} (pode solicitar sua senha)..."
        if chsh -s "$ZSH_BIN"; then
            log_ok "Shell padrão alterado para ${ZSH_BIN}."
        else
            log_warn "Não foi possível alterar o shell padrão automaticamente. Rode: chsh -s ${ZSH_BIN}"
        fi
    else
        log_warn "Comando 'chsh' não encontrado. Defina manualmente seu shell padrão para ${ZSH_BIN}."
    fi
}

# ==============================================================================
# EXECUÇÃO PRINCIPAL
# ==============================================================================

main() {
    log_info "Iniciando configuração do ZSH..."
    install_packages
    install_oh_my_zsh
    install_all_custom_plugins
    configure_zshrc
    set_default_shell
    printf '\n'
    log_ok "Tudo pronto! Reinicie o terminal ou execute: exec zsh"
}

main "$@"
