#!/bin/sh
# Instalação de ponta a ponta num container descartável, como usuário comum com sudo.
# Uso: sh tests/e2e-container.sh ubuntu:24.04
#
# O container é criado com --rm (some ao terminar) e o projeto entra somente leitura.
# Nada é instalado na sua máquina; só a imagem fica no Docker.
set -eu

IMAGE="${1:?uso: sh tests/e2e-container.sh <imagem, ex.: ubuntu:24.04>}"
# ZSH_SETUP_DIR permite apontar para outra cópia do projeto (por exemplo, a versão antiga)
ROOT_DIR="${ZSH_SETUP_DIR:-$(dirname "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)")}"

echo "== integração em ${IMAGE} =="
docker run --rm -v "${ROOT_DIR}:/setup:ro" "$IMAGE" bash /setup/tests/e2e-container-inner.sh
