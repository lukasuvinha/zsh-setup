#!/bin/sh
# ==============================================================================
# Script de Instalação e Configuração do ZSH + Oh My Zsh
# ==============================================================================
# Escrito em sh (POSIX) para rodar também onde não há bash, como no Alpine.
# Funciona com `sh`, `bash`, `zsh` ou `./`.
# Se já houver configuração, mostra o que mudaria e pergunta antes de alterar.
# Use --sim para autorizar sem pergunta.
# O que este script faz:
#   1. Instala dependências básicas (zsh, git, curl, cmp, awk)
#   2. Instala o Oh My Zsh (modo não-interativo)
#   3. Instala plugins/extensões customizadas no Oh My Zsh
#   4. Escreve no ~/.zshrc um bloco gerenciado (tema, plugins, PATH, NVM)
#   5. Copia aliases.local.zsh para ~/.zshrc.local (se existir ao lado do script)
#   6. Define o Zsh como shell padrão (opcional)
# ==============================================================================

set -eu

# Garante comportamento previsível caso seja executado diretamente no Zsh
if [ -n "${ZSH_VERSION:-}" ]; then
    emulate -L sh
fi

# Guardado aqui porque, dentro de funções, alguns shells mudam o valor de $0
SCRIPT_PATH="$0"

# Quebra de linha, para usar em comparações (sh não tem '\n' dentro de aspas)
NL='
'

# ==============================================================================
# MENSAGENS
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
# VERIFICAÇÃO DO HOME
# ==============================================================================
# Todos os caminhos abaixo nascem de $HOME. Vazio, relativo ou "/" faria o script
# gravar em lugares inesperados (como /.zshrc, quando rodado como root).
case "${HOME:-}" in
    "" | "/" | [!/]* | *"$NL"*)
        log_err "HOME precisa ser o caminho absoluto de uma pasta pessoal (valor atual: '${HOME:-}')."
        exit 1
        ;;
esac
if [ ! -d "$HOME" ]; then
    log_err "A pasta HOME ('${HOME}') não existe."
    exit 1
fi

# ==============================================================================
# SEÇÃO 0: CONFIGURAÇÕES EDITÁVEIS (EDITE AQUI MANUALMENTE)
# ==============================================================================

# Tema do Oh My Zsh (veja mais em: https://github.com/ohmyzsh/ohmyzsh/wiki/Themes)
ZSH_THEME_NAME="bira"

# Diretório de instalação do Oh My Zsh
OHMYZSH_DIR="${HOME}/.oh-my-zsh"
ZSH_CUSTOM_DIR="${OHMYZSH_DIR}/custom"

# Fazer backup do ~/.zshrc atual antes de alterar? ("true" ou "false")
BACKUP_ZSHRC="true"

# Definir o Zsh como shell padrão do usuário via chsh? ("true" ou "false")
SET_DEFAULT_SHELL="true"

# Marcador que os sistemas atômicos (Silverblue, Kinoite, Bazzite) criam ao iniciar.
# O ambiente pode trocar o caminho: é assim que os testes simulam esse tipo de sistema.
# Só é lido com `[ -e ]`, entre aspas; nunca vira comando.
OSTREE_MARKER="${OSTREE_MARKER:-/run/ostree-booted}"

# Versões fixadas (commit completo) do código de terceiros que este script baixa.
# Por quê: o que roda na sua máquina é o que foi revisado, e não o que estiver na
# branch principal no dia. Para atualizar, pegue o SHA novo com:
#   git ls-remote <url-do-repositorio> HEAD
REF_OHMYZSH_INSTALLER="ee24ce51c7b898718ec5a250ce48f5a88ed01568"
REF_AUTOSUGGESTIONS="85919cd1ffa7d2d5412f6d3fe437ebdbeeec4fc5"
REF_COMPLETIONS="cd09686037aaaaf5fa13f820d69461f98fa7b6fe"
REF_SYNTAX_HIGHLIGHTING="71cc62871d79f0e68bfd6ccecbc624bb1a0ebbc2"

# Limites de rede: sem eles, uma conexão que "pendura" deixa o script esperando para
# sempre. Exportadas para valer também para o git que o instalador do Oh My Zsh usa.
#   GIT_TERMINAL_PROMPT=0   nunca fica esperando usuário e senha digitados
#   LOW_SPEED_*             desiste se a velocidade ficar abaixo de 1000 B/s por 30 s
export GIT_TERMINAL_PROMPT=0
export GIT_HTTP_LOW_SPEED_LIMIT=1000
export GIT_HTTP_LOW_SPEED_TIME=30

# Marcadores do trecho do ~/.zshrc que o script controla
BLOCK_BEGIN="# >>> zsh-setup >>>"
BLOCK_END="# <<< zsh-setup <<<"

# Trava que impede duas execuções ao mesmo tempo. É um link simbólico cujo "destino" é
# o PID de quem a tem: criar link é atômico e já nasce com a informação, sem o
# instante em que a trava existiria sem dono (como aconteceria com mkdir + arquivo).
LOCK_LINK="${HOME}/.zsh-setup.lock"
HAS_LOCK="false"

# Arquivo temporário do novo .zshrc; apagado em qualquer saída (veja cleanup)
NEW_TMP=""

# ==============================================================================
# FUNÇÕES AUXILIARES (LOG E UTILITÁRIOS)
# ==============================================================================

# Confere os valores da Seção 0 ANTES de qualquer alteração. Valor vazio, fora do
# formato ou com aspas/$ iria quebrar o ~/.zshrc gerado ou instalar versão errada.
check_safe_path() {
    case "$2" in
        /*) ;;
        *)
            log_err "$1 precisa ser um caminho absoluto (valor atual: '$2')."
            exit 1
            ;;
    esac
    # O que será gravado no .zshrc: a parte dentro do HOME vira $HOME literal
    SAFE_REST="$(portable_path "$2")"
    # shellcheck disable=SC2016 # o texto literal "$HOME" é o que queremos remover
    SAFE_REST="${SAFE_REST#'$HOME'/}"
    case "$SAFE_REST" in
        *'"'* | *'$'* | *'`'* | *\\* | *"$NL"*)
            log_err "$1 tem aspas, \$, crase, barra invertida ou quebra de linha, que quebrariam o ~/.zshrc: '$2'"
            exit 1
            ;;
    esac
}

# Um commit do git tem exatamente 40 caracteres hexadecimais
check_ref() {
    case "$2" in
        *[!0-9a-f]* | "")
            log_err "$1 precisa ser um commit completo (40 caracteres 0-9 a-f); valor atual: '$2'"
            exit 1
            ;;
    esac
    if [ "${#2}" -ne 40 ]; then
        log_err "$1 precisa ter 40 caracteres; tem ${#2}."
        exit 1
    fi
}

check_bool() {
    if [ "$2" != "true" ] && [ "$2" != "false" ]; then
        log_err "$1 deve ser \"true\" ou \"false\" (valor atual: '$2')."
        exit 1
    fi
}

validate_config() {
    check_safe_path OHMYZSH_DIR "$OHMYZSH_DIR"
    check_safe_path ZSH_CUSTOM_DIR "$ZSH_CUSTOM_DIR"
    check_ref REF_OHMYZSH_INSTALLER "$REF_OHMYZSH_INSTALLER"
    check_ref REF_AUTOSUGGESTIONS "$REF_AUTOSUGGESTIONS"
    check_ref REF_COMPLETIONS "$REF_COMPLETIONS"
    check_ref REF_SYNTAX_HIGHLIGHTING "$REF_SYNTAX_HIGHLIGHTING"
    check_bool BACKUP_ZSHRC "$BACKUP_ZSHRC"
    check_bool SET_DEFAULT_SHELL "$SET_DEFAULT_SHELL"
    case "$ZSH_THEME_NAME" in
        *[!A-Za-z0-9._-]*)
            log_err "ZSH_THEME_NAME só aceita letras, números, ponto, hífen e sublinhado (valor atual: '$ZSH_THEME_NAME')."
            exit 1
            ;;
    esac
}

# Roda sempre que o script termina: no fim normal, em erro (set -e), com Ctrl+C ou
# kill. Sem isso, uma interrupção deixaria a trava e arquivos temporários para trás.
cleanup() {
    if [ -n "$NEW_TMP" ]; then
        rm -f "$NEW_TMP"
    fi
    if [ "$HAS_LOCK" = "true" ]; then
        rm -f "$LOCK_LINK"
    fi
}

# INT/TERM/HUP viram `exit`, e o `exit` dispara o trap EXIT (que chama cleanup).
# Fica fora de função de propósito: no zsh, trap dentro de função vale só até ela acabar.
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

# Só uma execução por vez: duas ao mesmo tempo disputam os mesmos arquivos e o git
# falha com "shallow.lock".
acquire_lock() {
    # `ln -s` com destino que já é uma pasta cria o link DENTRO dela e "dá certo"
    if [ -e "$LOCK_LINK" ] && [ ! -L "$LOCK_LINK" ]; then
        log_err "Existe ${LOCK_LINK}, mas não foi criado por este script. Se não houver outra execução em andamento, remova e rode de novo: rm -r '${LOCK_LINK}'"
        exit 1
    fi

    # -n: se o destino for um link, trata como arquivo comum em vez de seguir o link
    if ln -sn "$$" "$LOCK_LINK" 2>/dev/null; then
        HAS_LOCK="true"
        return 0
    fi

    LOCK_PID="$(readlink "$LOCK_LINK" 2>/dev/null || true)"
    case "$LOCK_PID" in
        "" | *[!0-9]*)
            # Não é uma trava nossa; não apagamos às cegas
            log_err "Existe ${LOCK_LINK}, mas não foi criado por este script. Se não houver outra execução em andamento, remova e rode de novo: rm -r '${LOCK_LINK}'"
            exit 1
            ;;
    esac
    # kill -0 não mata ninguém: só pergunta se o processo existe
    if kill -0 "$LOCK_PID" 2>/dev/null; then
        log_err "Já existe outra execução do zsh-setup em andamento (PID ${LOCK_PID}). Aguarde ela terminar."
        exit 1
    fi

    log_warn "Descartando trava abandonada da execução ${LOCK_PID}, que não existe mais."
    rm -f "$LOCK_LINK"
    if ! ln -sn "$$" "$LOCK_LINK" 2>/dev/null; then
        log_err "Outra execução assumiu a trava neste instante. Tente de novo."
        exit 1
    fi
    HAS_LOCK="true"
}

# `sudo ./script` faria a configuração para o usuário errado ou deixaria arquivos
# do root na sua pasta. SUDO_USER só existe quando se chegou ao root pelo sudo.
check_privileges() {
    if [ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ] && [ "${SUDO_USER}" != "root" ]; then
        log_err "Rode sem sudo, como ${SUDO_USER}. A senha é pedida só se for preciso instalar pacotes."
        exit 1
    fi
}

# ==============================================================================
# SEÇÃO 1: INSTALAÇÃO DE DEPENDÊNCIAS (zsh, git, curl, cmp, awk)
# ==============================================================================
# Detecta o gerenciador de pacotes do sistema e instala o que estiver faltando.

# Comandos que o script usa e que podem faltar em imagens enxutas (Fedora, Arch,
# openSUSE). O cmp compara o .zshrc novo com o atual; o awk reescreve o bloco dele.
# Sem checar, o cmp ausente fazia o script achar que o .zshrc sempre mudou (um
# backup novo a cada execução) e o awk ausente derrubava tudo no meio.
REQUIRED_COMMANDS="zsh git curl cmp awk"

# Ferramentas básicas que o script NÃO instala: vêm com qualquer sistema. Se faltarem,
# melhor um erro claro do que "mktemp: not found" no meio de uma alteração.
BASE_COMMANDS="id date mktemp cat cp mv rm ln mkdir chmod ls dirname readlink grep cut"

# Nome do pacote que traz cada comando. Quase sempre é o mesmo nome; as exceções:
package_for() {
    case "$1" in
        cmp) printf '%s\n' "diffutils" ;;
        awk) printf '%s\n' "gawk" ;;
        *) printf '%s\n' "$1" ;;
    esac
}

# Preenche MISSING_CMDS (comandos que faltam) e MISSING_PKGS (pacotes que os trazem)
find_missing() {
    MISSING_CMDS=""
    MISSING_PKGS=""
    for cmd in $REQUIRED_COMMANDS; do
        if ! command -v "$cmd" >/dev/null 2>&1; then
            MISSING_CMDS="${MISSING_CMDS} ${cmd}"
            MISSING_PKGS="${MISSING_PKGS} $(package_for "$cmd")"
        fi
    done
}

check_base_tools() {
    MISSING_BASE=""
    for cmd in $BASE_COMMANDS; do
        command -v "$cmd" >/dev/null 2>&1 || MISSING_BASE="${MISSING_BASE} ${cmd}"
    done
    if [ -n "$MISSING_BASE" ]; then
        log_err "Faltam ferramentas básicas do sistema, que este script não instala:${MISSING_BASE}"
        log_err "Instale o pacote coreutils (ou o equivalente da sua distribuição) e rode de novo."
        exit 1
    fi
}

# Define SUDO_CMD ("sudo" ou vazio) ou encerra com erro claro. Roda também ANTES da
# pergunta de confirmação (veja main), para o usuário não autorizar algo que já se
# sabe que não vai funcionar. $1 = pacotes que faltam (só para a mensagem).
resolve_sudo() {
    SUDO_CMD=""
    if [ "$(id -u)" -ne 0 ]; then
        if command -v sudo >/dev/null 2>&1; then
            SUDO_CMD="sudo"
        elif ! command -v brew >/dev/null 2>&1; then
            # O brew é a exceção: ele instala sem root, na pasta do próprio usuário
            log_err "É preciso root ou sudo para instalar:${1}"
            exit 1
        fi
    fi
}

# Sistema atômico (Silverblue, Kinoite, Bazzite)? O marcador é criado ao iniciar o sistema.
is_atomic_system() {
    [ -n "$OSTREE_MARKER" ] && [ -e "$OSTREE_MARKER" ]
}

# Escolhe como instalar pacotes e guarda em PKG_MANAGER (vazio se não reconhecer nenhum).
# Em sistema atômico com Homebrew, o brew vem ANTES do dnf: o dnf não instala nada ali, e o
# Homebrew instala dentro da pasta do usuário, sem tocar no sistema somente leitura. Fora
# disso, vale a ordem de sempre.
detect_package_manager() {
    PKG_MANAGER=""
    if is_atomic_system && command -v brew >/dev/null 2>&1; then
        PKG_MANAGER="brew"
        return 0
    fi
    for pm in apt-get dnf yum pacman zypper apk brew; do
        if command -v "$pm" >/dev/null 2>&1; then
            PKG_MANAGER="$pm"
            return 0
        fi
    done
}

# Sistema atômico SEM Homebrew: o sistema é somente leitura e pacote novo entra por
# `rpm-ostree install` seguido de reinício. O dnf não serve ali, então o script para (de
# preferência ANTES da pergunta, veja main) e explica o caminho certo.
# $1 = pacotes que faltam. Se nada falta, o script só mexe no HOME e segue normal.
check_atomic_system() {
    if ! is_atomic_system || [ -z "${1:-}" ] || command -v brew >/dev/null 2>&1; then
        return 0
    fi
    log_err "Este é um sistema atômico (Silverblue, Kinoite, Bazzite ou parecido): o dnf não instala pacotes aqui."
    log_err "Faltam:${1}"
    log_err "Instale com:  rpm-ostree install${1}"
    log_err "Depois reinicie o computador (systemctl reboot) e rode este script de novo."
    log_err "Alternativa sem reiniciar: instale o Homebrew (https://brew.sh) e rode este script de novo; ele usa o brew nestes sistemas."
    log_err "Nada foi alterado."
    exit 1
}

# Roda ANTES da pergunta: confirma que o sudo vai deixar instalar pacotes. Sem isso a
# pessoa responderia "sim" e só então veria o sudo recusar (ou travar sem terminal para
# a senha). O sudo guarda a senha por alguns minutos, então a instalação não pede de novo.
#
# São duas consultas, nesta ordem:
#   1. `sudo -n true`  -n = "não pergunte nada": passa se o sudo comum passaria sem
#      senha (regra NOPASSWD ou senha ainda guardada). Vale também sem terminal.
#   2. `sudo -v`       valida a senha, pedindo no terminal se for preciso.
# Só o `sudo -v` não basta: ele é mais exigente que o sudo comum e pede senha se QUALQUER
# regra do usuário não tiver NOPASSWD. O openSUSE traz "ALL ALL=(ALL) ALL" por padrão, com
# a regra NOPASSWD do usuário depois dela: o sudo comum passa, mas o `sudo -v` não. Foi o
# teste em container que mostrou isso. Vale o status de saída, nunca o texto impresso.
# $1 = pacotes que faltam (só para a mensagem).
check_sudo_access() {
    [ "$SUDO_CMD" = "sudo" ] || return 0
    if sudo -n true 2>/dev/null; then
        return 0
    fi
    if ! sudo -v; then
        log_err "O sudo não liberou a instalação dos pacotes:${1}"
        log_err "Isso acontece quando esta conta não tem permissão de sudo ou quando não há um terminal para digitar a senha."
        log_err "Nada foi alterado. Peça a um administrador, rode como root ou instale esses pacotes manualmente e rode o script de novo."
        exit 1
    fi
}

install_packages() {
    find_missing

    if [ -z "$MISSING_PKGS" ]; then
        log_ok "Dependências (${REQUIRED_COMMANDS}) já estão instaladas."
        return 0
    fi

    # Segunda barreira: mesmo se alguém chamar esta função direto, o dnf nunca roda
    check_atomic_system "$MISSING_PKGS"

    log_info "Instalando pacotes ausentes:${MISSING_PKGS}"

    resolve_sudo "$MISSING_PKGS"

    detect_package_manager
    case "$PKG_MANAGER" in
        apt-get)
            $SUDO_CMD apt-get update
            # shellcheck disable=SC2086
            $SUDO_CMD env DEBIAN_FRONTEND=noninteractive apt-get install -y $MISSING_PKGS
            ;;
        dnf)
            # shellcheck disable=SC2086
            $SUDO_CMD dnf install -y $MISSING_PKGS
            ;;
        yum)
            # shellcheck disable=SC2086
            $SUDO_CMD yum install -y $MISSING_PKGS
            ;;
        pacman)
            # Sem -y: sincronizar a lista sem atualizar o sistema (atualização parcial)
            # não é suportado pelo Arch e pode quebrar programas já instalados.
            # shellcheck disable=SC2086
            if ! $SUDO_CMD pacman -S --needed --noconfirm $MISSING_PKGS; then
                log_err "O pacman falhou. Atualize o sistema (sudo pacman -Syu) e rode o script de novo."
                exit 1
            fi
            ;;
        zypper)
            # shellcheck disable=SC2086
            $SUDO_CMD zypper install -y $MISSING_PKGS
            ;;
        apk)
            # shellcheck disable=SC2086
            $SUDO_CMD apk add --no-cache $MISSING_PKGS
            ;;
        brew)
            # O brew instala na pasta do usuário: sem sudo, nunca
            # shellcheck disable=SC2086
            brew install $MISSING_PKGS
            ;;
        *)
            log_err "Gerenciador de pacotes não reconhecido. Instale manualmente:${MISSING_PKGS}"
            exit 1
            ;;
    esac

    # Confere o resultado: instalar "com sucesso" um pacote que não trouxe o comando
    # (nome diferente na distribuição, por exemplo) só empurraria o erro para depois.
    PKGS_REQUESTED="$MISSING_PKGS"
    find_missing
    if [ -n "$MISSING_CMDS" ]; then
        log_err "Os pacotes${PKGS_REQUESTED} foram instalados, mas ainda faltam os comandos:${MISSING_CMDS}"
        log_err "Instale-os manualmente e rode o script de novo."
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
    # Testa o arquivo principal, não só a pasta: pasta pela metade não é instalação
    if [ -f "${OHMYZSH_DIR}/oh-my-zsh.sh" ]; then
        log_ok "Oh My Zsh já está instalado em ${OHMYZSH_DIR}."
        return 0
    fi

    # O instalador oficial recusa pasta existente. Em vez de apagar, renomeamos: o
    # que estava lá continua disponível e a instalação nova começa limpa. (-L pega
    # também um link simbólico quebrado, que -e não enxerga.)
    if [ -e "$OHMYZSH_DIR" ] || [ -L "$OHMYZSH_DIR" ]; then
        OMZ_ASIDE="${OHMYZSH_DIR}.incompleta.$(date +%Y%m%d_%H%M%S)_$$"
        mv "$OHMYZSH_DIR" "$OMZ_ASIDE"
        log_warn "A pasta ${OHMYZSH_DIR} estava incompleta (sem oh-my-zsh.sh). Foi movida para ${OMZ_ASIDE}; nada foi apagado."
    fi

    log_info "Instalando Oh My Zsh em ${OHMYZSH_DIR}..."
    INSTALLER_URL="https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/${REF_OHMYZSH_INSTALLER}/tools/install.sh"

    # O download fica em variável porque em `sh -c "$(curl ...)"` o erro do curl
    # se perde: o sh recebe texto vazio e termina com sucesso.
    if ! INSTALLER="$(curl -fsSL --connect-timeout 15 --max-time 120 --retry 2 "$INSTALLER_URL")" || [ -z "$INSTALLER" ]; then
        log_err "Falha ao baixar o instalador do Oh My Zsh. Verifique a rede e rode de novo."
        exit 1
    fi

    # Sem .zshrc, o instalador gravaria o modelo dele, que a Seção 4 substituiria
    # com um aviso enganoso. Um arquivo vazio evita isso (KEEP_ZSHRC o mantém).
    [ -e "${HOME}/.zshrc" ] || : >"${HOME}/.zshrc"

    # `if !` evita que o set -e encerre o script antes de a nossa mensagem aparecer
    if ! ZSH="$OHMYZSH_DIR" RUNZSH=no CHSH=no KEEP_ZSHRC=yes sh -c "$INSTALLER"; then
        log_err "O instalador do Oh My Zsh falhou (rede fora do ar, página de login do Wi-Fi no lugar do script ou erro dele)."
        log_err "Se ele deixou ${OHMYZSH_DIR} pela metade, a próxima execução a move e tenta de novo."
        exit 1
    fi

    if [ ! -f "${OHMYZSH_DIR}/oh-my-zsh.sh" ]; then
        log_err "O instalador terminou, mas ${OHMYZSH_DIR}/oh-my-zsh.sh não existe."
        exit 1
    fi
    log_ok "Oh My Zsh instalado."
}

# ==============================================================================
# SEÇÃO 3: INSTALAÇÃO DE EXTENSÕES / PLUGINS CUSTOMIZADOS
# ==============================================================================
# Para adicionar um novo plugin externo, inclua uma linha em for_each_plugin:
#   "$1" "nome-do-plugin" "https://url-do-repositorio.git" "sha-do-commit"
# E depois incluí-lo na lista `plugins=(...)` na Seção 4.

# Diz em que pé está a pasta de um plugin. $1 = pasta, $2 = commit fixado.
#   ausente       não existe (ou está vazia): é só clonar
#   alheio        tem arquivos, mas não é um repositório git: é do usuário, não mexemos
#   corrompido    tem .git, mas o git não o reconhece como repositório
#   atual         já está no commit fixado
#   desatualizado é um repositório válido em outro commit (ou sem nenhum commit ainda)
plugin_state() {
    if [ ! -e "$1" ] || [ -z "$(ls -A "$1")" ]; then
        echo ausente
        return 0
    fi
    if [ ! -d "$1/.git" ]; then
        echo alheio
        return 0
    fi
    # --git-dir explícito: o git NÃO sobe para as pastas de cima procurando um
    # repositório. Sem isso, um .git danificado faria o git trabalhar no repositório
    # do Oh My Zsh (que é pai desta pasta) e sobrescrever os arquivos dele.
    if ! git --git-dir="$1/.git" rev-parse --git-dir >/dev/null 2>&1; then
        echo corrompido
        return 0
    fi
    STATE_HEAD="$(git --git-dir="$1/.git" rev-parse --verify -q HEAD 2>/dev/null || true)"
    if [ "$STATE_HEAD" = "$2" ]; then
        echo atual
    else
        echo desatualizado
    fi
}

# git sempre preso à pasta do plugin (mesma razão do --git-dir acima)
plugin_git() {
    git --git-dir="${PLUGIN_DEST}/.git" --work-tree="${PLUGIN_DEST}" "$@"
}

install_custom_plugin() {
    PLUGIN_NAME="$1"
    PLUGIN_REPO="$2"
    PLUGIN_REF="$3"
    PLUGIN_DEST="${ZSH_CUSTOM_DIR}/plugins/${PLUGIN_NAME}"

    PLUGIN_STATE="$(plugin_state "$PLUGIN_DEST" "$PLUGIN_REF")"
    case "$PLUGIN_STATE" in
        alheio)
            log_warn "${PLUGIN_DEST} não é um repositório git; não vou mexer nela."
            return 0
            ;;
        atual)
            log_ok "Plugin ${PLUGIN_NAME} já está na versão fixada."
            return 0
            ;;
        corrompido)
            # Renomeia em vez de apagar: o que havia lá continua disponível
            PLUGIN_ASIDE="${PLUGIN_DEST}.corrompido.$(date +%Y%m%d_%H%M%S)_$$"
            mv "$PLUGIN_DEST" "$PLUGIN_ASIDE"
            log_warn "O repositório git de ${PLUGIN_NAME} estava danificado. A pasta foi movida para ${PLUGIN_ASIDE}; nada foi apagado."
            PLUGIN_STATE="ausente"
            ;;
    esac

    if [ "$PLUGIN_STATE" = "ausente" ]; then
        git init -q "$PLUGIN_DEST"
    fi

    # Vazio quando o repositório acabou de ser criado ou um download foi interrompido
    CURRENT_REF="$(plugin_git rev-parse --verify -q HEAD || true)"

    log_info "Baixando plugin ${PLUGIN_NAME}..."
    if plugin_git fetch -q --depth=1 "$PLUGIN_REPO" "$PLUGIN_REF" &&
        plugin_git -c advice.detachedHead=false checkout -q "$PLUGIN_REF"; then
        log_ok "Plugin ${PLUGIN_NAME} instalado."
    elif [ -n "$CURRENT_REF" ]; then
        log_warn "Não foi possível atualizar ${PLUGIN_NAME} (mantendo versão atual)."
    else
        log_err "Não foi possível baixar o plugin ${PLUGIN_NAME}."
        exit 1
    fi
}

# Lista única de plugins: chama a função recebida uma vez para cada um, com
# nome, repositório e versão. A checagem e a instalação usam esta mesma lista.
for_each_plugin() {
    # Sugestões automáticas baseadas no histórico
    "$1" "zsh-autosuggestions" "https://github.com/zsh-users/zsh-autosuggestions.git" "$REF_AUTOSUGGESTIONS"

    # Autocompletar adicional para dezenas de ferramentas
    "$1" "zsh-completions" "https://github.com/zsh-users/zsh-completions.git" "$REF_COMPLETIONS"

    # Realce de sintaxe em tempo real no terminal
    "$1" "zsh-syntax-highlighting" "https://github.com/zsh-users/zsh-syntax-highlighting.git" "$REF_SYNTAX_HIGHLIGHTING"
}

install_all_custom_plugins() {
    mkdir -p "${ZSH_CUSTOM_DIR}/plugins"
    for_each_plugin install_custom_plugin
}

# ==============================================================================
# SEÇÃO 4: CONFIGURAÇÃO DO ~/.zshrc (TEMA, PLUGINS, PATH E NVM)
# ==============================================================================
# O script só reescreve o que está entre os marcadores. Tudo que estiver fora
# deles (seu ou de outros instaladores) é preservado.
# Aliases pessoais vão em ~/.zshrc.local, não aqui.

# Troca o começo "/home/voce" por $HOME, para o .zshrc servir a qualquer usuário
portable_path() {
    # As aspas simples são de propósito: queremos o texto "$HOME", sem expandir
    # shellcheck disable=SC2016
    case "$1" in
        "$HOME"/*) printf '$HOME/%s' "${1#"$HOME"/}" ;;
        *) printf '%s' "$1" ;;
    esac
}

render_zshrc_block() {
    ZSH_PATH="$(portable_path "$OHMYZSH_DIR")"
    ZSH_CUSTOM_PATH="$(portable_path "$ZSH_CUSTOM_DIR")"

    printf '%s\n' "$BLOCK_BEGIN"
    cat <<EOF
# Gerado por install_zsh_setup.sh. Não edite aqui dentro: será sobrescrito.

# Caminho da instalação do Oh My Zsh e dos plugins customizados
export ZSH="${ZSH_PATH}"
export ZSH_CUSTOM="${ZSH_CUSTOM_PATH}"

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
    zsh-syntax-highlighting
)

# zsh-completions não vai em plugins=(): precisa estar no fpath (lista de pastas
# de autocompletar) antes do compinit, que o Oh My Zsh roda ao ser carregado.
fpath+=("\$ZSH_CUSTOM/plugins/zsh-completions/src")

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

# Aliases e ajustes pessoais (arquivo que o script nunca sobrescreve)
if [ -f "\$HOME/.zshrc.local" ]; then
    . "\$HOME/.zshrc.local"
fi
EOF
    printf '%s\n' "$BLOCK_END"
}

# Descobre onde gravar e se já existe um bloco. Para com erro, sem alterar nada,
# se o arquivo não puder ser editado com segurança.
inspect_zshrc() {
    ZSHRC_FILE="${HOME}/.zshrc"

    # Se o .zshrc for um link (dotfiles), escreve no arquivo apontado e mantém o link
    TARGET_FILE="$ZSHRC_FILE"
    if [ -L "$ZSHRC_FILE" ]; then
        if ! TARGET_FILE="$(readlink -f "$ZSHRC_FILE")"; then
            log_err "${ZSHRC_FILE} é um link quebrado. Corrija ou remova o link e rode de novo."
            exit 1
        fi
    fi

    if [ -d "$TARGET_FILE" ]; then
        log_err "${ZSHRC_FILE} é uma pasta, não um arquivo. Nada foi alterado."
        exit 1
    fi
    if [ -e "$TARGET_FILE" ] && [ ! -r "$TARGET_FILE" ]; then
        log_err "${ZSHRC_FILE} está sem permissão de leitura. Nada foi alterado."
        exit 1
    fi

    # Somente leitura é um pedido de "não mexa"
    if [ -e "$TARGET_FILE" ] && [ ! -w "$TARGET_FILE" ]; then
        log_err "${ZSHRC_FILE} está somente leitura. Nada foi alterado."
        exit 1
    fi

    BEGIN_LINE=""
    END_LINE=""
    if [ -f "$TARGET_FILE" ]; then
        BEGIN_LINE="$(grep -nxF "$BLOCK_BEGIN" "$TARGET_FILE" | cut -d: -f1)"
        END_LINE="$(grep -nxF "$BLOCK_END" "$TARGET_FILE" | cut -d: -f1)"
    fi

    # Só aceita: nenhum marcador, ou exatamente um par na ordem certa. Qualquer
    # outra coisa poderia fazer o script apagar linhas suas, então ele para.
    # Linhas que citam o marcador, mesmo alterado (CRLF, espaço sobrando)
    MENTIONS=0
    if [ -f "$TARGET_FILE" ]; then
        MENTIONS="$(grep -cF -e "$BLOCK_BEGIN" -e "$BLOCK_END" "$TARGET_FILE" || true)"
    fi

    HAS_BLOCK="false"
    if [ "$MENTIONS" -gt 0 ]; then
        case "${BEGIN_LINE}:${END_LINE}" in
            *[!0-9:]* | :* | *:) MARKERS_OK="false" ;;
            *) if [ "$BEGIN_LINE" -lt "$END_LINE" ]; then MARKERS_OK="true"; else MARKERS_OK="false"; fi ;;
        esac
        if [ "$MENTIONS" -ne 2 ]; then MARKERS_OK="false"; fi
        if [ "$MARKERS_OK" != "true" ]; then
            log_err "Marcadores do zsh-setup quebrados em ${ZSHRC_FILE}. Nada foi alterado."
            log_err "Deixe um único par '${BLOCK_BEGIN}' / '${BLOCK_END}' ou remova os dois."
            exit 1
        fi
        HAS_BLOCK="true"
    fi
}

# Compara dois arquivos com o cmp. Retorna 0 se são DIFERENTES e 1 se são iguais.
# O cmp tem três resultados: 0 = iguais, 1 = diferentes e 2 ou mais = erro (arquivo
# ilegível, por exemplo). Tratar o erro como "diferente" reescreveria o .zshrc, com
# backup novo, a cada execução; então o erro para o script.
files_differ() {
    CMP_STATUS=0
    cmp -s "$1" "$2" || CMP_STATUS=$?
    case "$CMP_STATUS" in
        0) return 1 ;;
        1) return 0 ;;
        *)
            log_err "O cmp falhou (status ${CMP_STATUS}) ao comparar o novo conteúdo com ${2}. O ${ZSHRC_FILE} não foi alterado."
            exit 1
            ;;
    esac
}

# Conta as linhas de um arquivo (0 para arquivo vazio). `grep -c ""` sai com status 1 quando
# o resultado é zero, e isso derrubaria o script por causa do `set -e`; daí o `|| true`.
count_lines() {
    grep -c '' "$1" || true
}

# Monta no arquivo $1 o conteúdo que o .zshrc deveria ter (não altera o .zshrc)
build_zshrc() {
    BLOCK_TMP="$(mktemp)"
    render_zshrc_block >"$BLOCK_TMP"
    if [ "$HAS_BLOCK" = "true" ]; then
        awk -v begin="$BLOCK_BEGIN" -v end="$BLOCK_END" -v block="$BLOCK_TMP" '
            $0 == begin { while ((getline line < block) > 0) print line; skip = 1; next }
            $0 == end   { skip = 0; next }
            !skip
        ' "$TARGET_FILE" >"$1"

        # Confere o resultado do awk antes de qualquer troca. Um awk com defeito pode sair
        # com status 0 e entregar um arquivo vazio, cortado ou duplicado, e o status sozinho
        # não avisa. A conta é exata: linhas do arquivo atual, menos as do bloco antigo,
        # mais as do bloco novo. Se não bater, para sem tocar no .zshrc.
        EXPECTED_LINES=$(($(count_lines "$TARGET_FILE") - (END_LINE - BEGIN_LINE + 1) + $(count_lines "$BLOCK_TMP")))
        GOT_LINES="$(count_lines "$1")"
        if [ "$GOT_LINES" -ne "$EXPECTED_LINES" ]; then
            rm -f "$BLOCK_TMP"
            log_err "O awk gerou um ${ZSHRC_FILE} com ${GOT_LINES} linhas, mas eram esperadas ${EXPECTED_LINES}. O awk deste sistema não está se comportando como deveria."
            log_err "Nada foi alterado."
            exit 1
        fi
    else
        {
            cat "$BLOCK_TMP"
            printf '\n# Suas configurações vão abaixo desta linha: o script não mexe nelas.\n'
        } >"$1"
    fi
    rm -f "$BLOCK_TMP"
}

configure_zshrc() {
    inspect_zshrc

    # Temporário na mesma pasta do destino: assim o `mv` final é atômico e uma
    # interrupção nunca deixa o .zshrc pela metade
    NEW_TMP="$(mktemp "${TARGET_FILE}.XXXXXX")"

    if [ -f "$TARGET_FILE" ]; then
        cp -p "$TARGET_FILE" "$NEW_TMP" # herda as permissões do original
    else
        chmod 644 "$NEW_TMP"
    fi
    build_zshrc "$NEW_TMP"

    if [ -f "$TARGET_FILE" ] && ! files_differ "$NEW_TMP" "$TARGET_FILE"; then
        rm -f "$NEW_TMP"
        log_ok "${ZSHRC_FILE} já está atualizado."
        return 0
    fi

    # Arquivo vazio não tem o que salvar
    if [ -s "$TARGET_FILE" ] && [ "$BACKUP_ZSHRC" = "true" ]; then
        # O PID ($$) evita que duas execuções no mesmo segundo se sobrescrevam
        BACKUP_FILE="${ZSHRC_FILE}.backup.$(date +%Y%m%d_%H%M%S)_$$"
        cp -p "$TARGET_FILE" "$BACKUP_FILE"
        log_info "Backup do .zshrc antigo salvo em: ${BACKUP_FILE}"
        if [ "$HAS_BLOCK" = "false" ]; then
            log_warn "Seu .zshrc anterior foi substituído. Copie do backup o que quiser manter."
        fi
    fi

    mv "$NEW_TMP" "$TARGET_FILE"

    log_ok "${ZSHRC_FILE} configurado com sucesso."
}

# ==============================================================================
# SEÇÃO 5: ALIASES PESSOAIS
# ==============================================================================

# Há um aliases.local.zsh que pode ser copiado? Define ALIASES_SRC e ALIASES_DEST.
find_local_aliases() {
    # Só quando o script foi executado a partir do próprio arquivo. Via
    # `sh -c "$(curl ...)"`, a "pasta do script" seria a pasta atual, e um arquivo
    # plantado nela (em Downloads, por exemplo) viraria comando no seu shell.
    case "$SCRIPT_PATH" in
        install_zsh_setup.sh | */install_zsh_setup.sh) ;;
        *) return 1 ;;
    esac
    [ -f "$SCRIPT_PATH" ] || return 1

    ALIASES_SRC="$(dirname "$SCRIPT_PATH")/aliases.local.zsh"
    ALIASES_DEST="${HOME}/.zshrc.local"
    [ -f "$ALIASES_SRC" ]
}

install_local_aliases() {
    find_local_aliases || return 0

    if [ -e "$ALIASES_DEST" ]; then
        log_info "${ALIASES_DEST} já existe; mantido como está."
        return 0
    fi

    # umask 077: só o seu usuário lê (aliases costumam revelar caminhos e hosts)
    (umask 077 && cp "$ALIASES_SRC" "$ALIASES_DEST")
    log_ok "Aliases pessoais copiados para ${ALIASES_DEST}."
}

# ==============================================================================
# SEÇÃO 6: DEFINIR ZSH COMO SHELL PADRÃO
# ==============================================================================

# O shell registrado no sistema vale mais que $SHELL, que só muda no próximo login
current_shell() {
    if command -v getent >/dev/null 2>&1; then
        getent passwd "$(id -un)" | cut -d: -f7
    elif command -v dscl >/dev/null 2>&1; then # macOS
        dscl . -read "/Users/$(id -un)" UserShell | awk '{print $2}'
    else
        printf '%s\n' "${SHELL:-}"
    fi
}

set_default_shell() {
    if [ "$SET_DEFAULT_SHELL" != "true" ]; then
        log_info "Alteração do shell padrão desativada (SET_DEFAULT_SHELL=${SET_DEFAULT_SHELL})."
        return 0
    fi

    ZSH_BIN="$(command -v zsh)"
    CURRENT_SHELL="$(current_shell)"

    # Compara só o nome: /bin/zsh e /usr/bin/zsh já são zsh
    case "$CURRENT_SHELL" in
        zsh | */zsh)
            log_ok "Zsh já é o seu shell padrão (${CURRENT_SHELL})."
            return 0
            ;;
    esac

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
# SEÇÃO 7: VERIFICAR O QUE MUDARIA E PEDIR AUTORIZAÇÃO
# ==============================================================================
# Roda antes de qualquer alteração. Nada aqui modifica o sistema.

add_change() {
    CHANGES="${CHANGES}  - $1
"
}

check_plugin() {
    CHECK_DEST="${ZSH_CUSTOM_DIR}/plugins/$1"
    case "$(plugin_state "$CHECK_DEST" "$3")" in
        ausente) add_change "instalar o plugin $1" ;;
        desatualizado) add_change "atualizar o plugin $1 para a versão fixada" ;;
        corrompido) add_change "refazer o plugin $1: o repositório git dele está danificado e a pasta antiga vai para ${CHECK_DEST}.corrompido.<data>" ;;
    esac
}

plan_changes() {
    CHANGES=""

    find_missing
    PLAN_PKGS="$MISSING_PKGS"
    [ -z "$PLAN_PKGS" ] || add_change "instalar os pacotes:${PLAN_PKGS}"

    if [ ! -f "${OHMYZSH_DIR}/oh-my-zsh.sh" ]; then
        if [ -e "$OHMYZSH_DIR" ] || [ -L "$OHMYZSH_DIR" ]; then
            add_change "mover a pasta incompleta ${OHMYZSH_DIR} (sem oh-my-zsh.sh) para ${OHMYZSH_DIR}.incompleta.<data> e reinstalar o Oh My Zsh; nada é apagado"
        else
            add_change "instalar o Oh My Zsh em ${OHMYZSH_DIR}"
        fi
    fi

    for_each_plugin check_plugin

    inspect_zshrc
    if [ ! -s "$TARGET_FILE" ]; then
        add_change "criar o ${ZSHRC_FILE}"
    elif [ "$HAS_BLOCK" != "true" ]; then
        # Sem o bloco do script, o arquivo é sempre diferente do que seria gerado:
        # a substituição é certa e não precisa de cmp nem de awk para saber disso.
        add_change "substituir o seu ${ZSHRC_FILE} (não foi gerado por este script)"
    elif ! command -v cmp >/dev/null 2>&1 || ! command -v awk >/dev/null 2>&1; then
        # Comparar exige cmp e awk, que serão instalados logo adiante. Em vez de
        # quebrar (ou chutar), o plano diz o que vai acontecer.
        add_change "conferir o bloco do zsh-setup no ${ZSHRC_FILE} e reescrevê-lo se estiver diferente (a comparação precisa de cmp e awk, que serão instalados antes)"
    else
        PLAN_TMP="$(mktemp)"
        build_zshrc "$PLAN_TMP"
        if files_differ "$PLAN_TMP" "$TARGET_FILE"; then
            add_change "reescrever o bloco do zsh-setup no ${ZSHRC_FILE}, que está diferente do que seria gerado (edição manual ou outra versão do script)"
        fi
        rm -f "$PLAN_TMP"
    fi

    if find_local_aliases && [ ! -e "$ALIASES_DEST" ]; then
        add_change "criar o ${ALIASES_DEST} com os seus aliases"
    fi

    # Sem chsh não há como mudar, então não é uma alteração pendente
    if [ "$SET_DEFAULT_SHELL" = "true" ] && command -v chsh >/dev/null 2>&1; then
        case "$(current_shell)" in
            zsh | */zsh) ;;
            *) add_change "mudar o seu shell padrão para o zsh" ;;
        esac
    fi
}

# Há algo seu que poderia ser quebrado? Máquina limpa não tem nenhum dos dois.
has_existing_setup() {
    [ -s "${HOME}/.zshrc" ] || [ -e "$OHMYZSH_DIR" ] || [ -L "$OHMYZSH_DIR" ]
}

is_interactive() {
    [ -t 0 ]
}

confirm_changes() {
    if ! has_existing_setup || [ "$ASSUME_YES" = "true" ]; then
        return 0
    fi

    log_warn "Já existe uma configuração de Zsh nesta conta. Seriam feitas estas alterações:"
    printf '%s' "$CHANGES"

    if ! is_interactive; then
        log_err "Sem terminal para perguntar. Nada foi alterado. Para autorizar, use --sim."
        exit 1
    fi

    printf 'Posso fazer essas alterações? [s/N] '
    ANSWER=""
    read -r ANSWER || ANSWER=""
    # Só um "sim" explícito autoriza; Enter ou qualquer outra coisa cancela
    case "$ANSWER" in
        s | S | sim | Sim | SIM) ;;
        *)
            printf '\n'
            log_info "Nada foi alterado."
            exit 0
            ;;
    esac
}

parse_args() {
    ASSUME_YES="false"
    for arg in "$@"; do
        case "$arg" in
            --sim) ASSUME_YES="true" ;;
            *)
                log_err "Argumento desconhecido: ${arg} (o único aceito é --sim)"
                exit 1
                ;;
        esac
    done
}

# ==============================================================================
# EXECUÇÃO PRINCIPAL
# ==============================================================================

main() {
    parse_args "$@"
    check_base_tools
    check_privileges
    validate_config
    acquire_lock
    # Pastas do Oh My Zsh graváveis pelo grupo fazem o Zsh recusar os completions
    # ("Insecure completion-dependent directories"). O instalador oficial faz o mesmo.
    umask g-w,o-w
    log_info "Iniciando configuração do ZSH..."

    plan_changes
    if [ -z "$CHANGES" ]; then
        log_ok "Nada a alterar: tudo já está instalado e configurado."
        return 0
    fi
    # Sem como instalar o que falta, melhor saber antes de a pessoa responder "sim"
    if [ -n "$PLAN_PKGS" ]; then
        check_atomic_system "$PLAN_PKGS"
        detect_package_manager
        # O brew instala na pasta do próprio usuário: não precisa (nem consulta) o sudo
        if [ "$PKG_MANAGER" != "brew" ]; then
            resolve_sudo "$PLAN_PKGS"
            check_sudo_access "$PLAN_PKGS"
        fi
    fi
    confirm_changes

    install_packages
    install_oh_my_zsh
    install_all_custom_plugins
    configure_zshrc
    install_local_aliases
    set_default_shell
    printf '\n'
    log_ok "Tudo pronto! Reinicie o terminal ou execute: exec zsh"
}

main "$@"
