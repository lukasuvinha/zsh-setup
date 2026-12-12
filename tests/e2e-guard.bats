# Testes da guarda de espaço em disco do tests/e2e-container.sh.
# O `docker` e o `df` aqui são falsos: nada é baixado nem executado de verdade.
# Por que existe: ao baixar uma imagem de distribuição completa (3,4 GB) num servidor com o disco a
# 99%, o espaço livre chegou a 0 MB e derrubou serviços que rodavam na mesma máquina.

E2E="${E2E_UNDER_TEST:-${BATS_TEST_DIRNAME}/e2e-container.sh}"

setup() {
    STUBS="${BATS_TEST_TMPDIR}/stubs"
    LOG="${BATS_TEST_TMPDIR}/log"
    mkdir -p "$STUBS" "$LOG" "${BATS_TEST_TMPDIR}/dockerroot"
    cat > "${STUBS}/docker" <<STUB
#!/bin/sh
case "\$1" in
    info) echo "${BATS_TEST_TMPDIR}/dockerroot" ;;
    image) exit "\${FAKE_IMAGEM_LOCAL:-1}" ;;
    run) echo "run \$*" >> "${LOG}/docker-run" ;;
esac
STUB
    cat > "${STUBS}/df" <<'STUB'
#!/bin/sh
echo "Filesystem 1024-blocks Used Available Capacity Mounted"
echo "/dev/x 100000000 90000000 ${FAKE_LIVRE_KB:-} 99% /"
STUB
    chmod +x "${STUBS}/docker" "${STUBS}/df"
    export PATH="${STUBS}:${PATH}"
}

# 1000 MB livres = 1024000 KB
@test "[F4] imagem ainda não baixada e pouco espaço livre: recusa sem rodar o docker run" {
    FAKE_LIVRE_KB=1024000 run sh "$E2E" ubuntu:24.04
    [ "$status" -ne 0 ]
    [[ "$output" == *"espaço"* ]]
    [[ "$output" == *"E2E_MIN_FREE_MB"* ]]
    [ ! -e "$LOG/docker-run" ]
}

@test "[F4] imagem ainda não baixada e bastante espaço livre: roda" {
    FAKE_LIVRE_KB=6144000 run sh "$E2E" ubuntu:24.04
    [ "$status" -eq 0 ]
    [ -e "$LOG/docker-run" ]
}

@test "[F4] imagem que já está no Docker precisa de menos espaço: 1000 MB bastam" {
    FAKE_IMAGEM_LOCAL=0 FAKE_LIVRE_KB=1024000 run sh "$E2E" ubuntu:24.04
    [ "$status" -eq 0 ]
    [ -e "$LOG/docker-run" ]
}

@test "[F4] imagem que já está no Docker, mas com muito pouco espaço: recusa" {
    FAKE_IMAGEM_LOCAL=0 FAKE_LIVRE_KB=512000 run sh "$E2E" ubuntu:24.04
    [ "$status" -ne 0 ]
    [ ! -e "$LOG/docker-run" ]
}

@test "[F4] E2E_MIN_FREE_MB permite escolher o limite, conscientemente" {
    E2E_MIN_FREE_MB=500 FAKE_LIVRE_KB=1024000 run sh "$E2E" ubuntu:24.04
    [ "$status" -eq 0 ]
    [ -e "$LOG/docker-run" ]
}

@test "[F4] se não der para medir o espaço, recusa (na dúvida, não baixa)" {
    FAKE_LIVRE_KB="" run sh "$E2E" ubuntu:24.04
    [ "$status" -ne 0 ]
    [[ "$output" == *"espaço"* ]]
    [ ! -e "$LOG/docker-run" ]
}

@test "[F4] E2E_MIN_FREE_MB com lixo (não numérico) é recusado com mensagem clara" {
    E2E_MIN_FREE_MB='1; touch pwned' FAKE_LIVRE_KB=6144000 run sh "$E2E" ubuntu:24.04
    [ "$status" -ne 0 ]
    [[ "$output" == *"E2E_MIN_FREE_MB"* ]]
    [ ! -e "$LOG/docker-run" ]
    [ ! -e pwned ]
}

# F3: o argumento da imagem vai direto para o `docker run`. Um valor que começa com "-" seria
# lido pelo Docker como OPÇÃO (por exemplo --privileged), não como nome de imagem.

@test "[F3] imagem que começa com '-' é recusada, e o docker nem é chamado" {
    FAKE_LIVRE_KB=6144000 run sh "$E2E" --privileged
    [ "$status" -ne 0 ]
    [[ "$output" == *"imagem"* ]]
    [ ! -e "$LOG/docker-run" ]
}

@test "[F3] a recusa vale também para um traço simples e para opções com valor" {
    for arg in "-v" "--rm" "-e=X"; do
        FAKE_LIVRE_KB=6144000 run sh "$E2E" "$arg"
        [ "$status" -ne 0 ]
        [ ! -e "$LOG/docker-run" ]
    done
}

@test "[F3] nome de imagem normal, com ponto, barra, dois-pontos e digest, continua aceito" {
    for img in "ubuntu:24.04" "opensuse/leap" "debian:stable@sha256:$(printf 'a%.0s' $(seq 1 64))"; do
        rm -f "$LOG/docker-run"
        FAKE_LIVRE_KB=6144000 run sh "$E2E" "$img"
        [ "$status" -eq 0 ]
        [ -e "$LOG/docker-run" ]
    done
}
