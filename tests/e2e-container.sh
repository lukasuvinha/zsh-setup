#!/bin/sh
# Instalação de ponta a ponta num container descartável, como usuário comum com sudo.
# Uso: sh tests/e2e-container.sh ubuntu:24.04
#
# O container é criado com --rm (some ao terminar) e o projeto entra somente leitura.
# Nada é instalado na sua máquina; só a imagem fica no Docker.
set -eu

IMAGE="${1:?uso: sh tests/e2e-container.sh <imagem, ex.: ubuntu:24.04>}"
# O nome da imagem vai direto para o `docker`. Se começasse com "-", o Docker o leria como uma
# OPÇÃO (por exemplo --privileged) e não como nome de imagem. Nome de imagem nunca começa com "-".
case "$IMAGE" in
    -*)
        echo "Nome de imagem inválido: '${IMAGE}' (não pode começar com '-')." >&2
        exit 1
        ;;
esac

# ZSH_SETUP_DIR permite apontar para outra cópia do projeto (por exemplo, a versão antiga)
ROOT_DIR="${ZSH_SETUP_DIR:-$(dirname "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)")}"

# ---- Guarda de espaço em disco ----------------------------------------------------------
# Baixar uma imagem grande com o disco quase cheio pode derrubar outros serviços da mesma
# máquina (a do Linux Mint ocupa gigabytes). Por isso o teste confere o espaço ANTES de baixar.
# Imagem que ainda não está no Docker exige 4000 MB livres; uma que já está, 800 MB (o que o
# container consome ao instalar os pacotes). E2E_MIN_FREE_MB troca os dois limites, para
# quem sabe o que está fazendo.
if [ -n "${E2E_MIN_FREE_MB:-}" ]; then
    case "$E2E_MIN_FREE_MB" in
        *[!0-9]*)
            echo "E2E_MIN_FREE_MB precisa ser um número de megabytes (valor atual: '${E2E_MIN_FREE_MB}')." >&2
            exit 1
            ;;
    esac
    NEED_MB="$E2E_MIN_FREE_MB"
elif docker image inspect "$IMAGE" >/dev/null 2>&1; then
    NEED_MB=800
else
    NEED_MB=4000
fi

# O espaço que importa é o da pasta onde o Docker guarda as imagens
free_kb() {
    df -Pk "$1" 2>/dev/null | tail -n 1 | tr -s ' ' | cut -d' ' -f4
}
DOCKER_ROOT="$(docker info --format '{{.DockerRootDir}}' 2>/dev/null || true)"
FREE_KB="$(free_kb "${DOCKER_ROOT:-/}")"
case "$FREE_KB" in
    "" | *[!0-9]*) FREE_KB="$(free_kb /)" ;;
esac
case "$FREE_KB" in
    "" | *[!0-9]*)
        echo "Não consegui medir o espaço livre em disco; por segurança, não vou baixar nada." >&2
        echo "Para seguir mesmo assim, defina E2E_MIN_FREE_MB=0 (por sua conta e risco)." >&2
        exit 1
        ;;
esac
FREE_MB=$((FREE_KB / 1024))
if [ "$FREE_MB" -lt "$NEED_MB" ]; then
    echo "Pouco espaço em disco: ${FREE_MB} MB livres, e este teste pede pelo menos ${NEED_MB} MB." >&2
    echo "Libere espaço ou, sabendo o risco, defina E2E_MIN_FREE_MB com outro limite (em MB)." >&2
    exit 1
fi

echo "== integração em ${IMAGE} =="
docker run --rm -v "${ROOT_DIR}:/setup:ro" "$IMAGE" bash /setup/tests/e2e-container-inner.sh
