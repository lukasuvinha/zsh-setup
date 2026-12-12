#!/bin/bash
# Roda DENTRO do container (veja e2e-container.sh), em Debian/Ubuntu/Mint (apt),
# Fedora (dnf), Arch (pacman) e openSUSE (zypper). Começa como root só para criar
# usuários comuns; a instalação em si roda como esses usuários.
#
#   semsudo conta comum sem permissão de sudo: o script deve recusar antes de alterar algo
#   novo    máquina limpa, com sudo, sem .zshrc
#   diario  máquina de uso diário, com sudo e um .zshrc que já tem conteúdo
set -u

# ---- preparo: o que as imagens enxutas não trazem (sudo, su, chsh, find) ----
# Cada família de distribuição instala de um jeito; o script em teste é que deve
# instalar o resto (zsh, git, curl e, quando faltarem, cmp e awk).
prepara() {
    log="$(mktemp)"
    if ! "$@" >"$log" 2>&1; then
        echo "FALHOU o preparo: $*"
        cat "$log"
        exit 2
    fi
    rm -f "$log"
}

if command -v apt-get >/dev/null 2>&1; then
    GERENCIADOR=apt
    export DEBIAN_FRONTEND=noninteractive
    prepara apt-get update -qq
    prepara apt-get install -y -qq sudo
elif command -v dnf >/dev/null 2>&1; then
    GERENCIADOR=dnf
    prepara dnf install -y -q sudo util-linux findutils shadow-utils
    # No Fedora o chsh pode vir num pacote à parte
    command -v chsh >/dev/null 2>&1 || prepara dnf install -y -q util-linux-user
elif command -v pacman >/dev/null 2>&1; then
    GERENCIADOR=pacman
    # Arch não suporta atualização parcial: atualiza tudo antes, como num sistema em dia
    prepara pacman -Syu --noconfirm
    prepara pacman -S --needed --noconfirm sudo
elif command -v zypper >/dev/null 2>&1; then
    GERENCIADOR=zypper
    prepara zypper --non-interactive install sudo util-linux shadow findutils
else
    echo "Gerenciador de pacotes não suportado por este teste"
    exit 2
fi

# shellcheck disable=SC1091 # /etc/os-release é do sistema do container, não do projeto
echo "---- sistema: $(. /etc/os-release && echo "$PRETTY_NAME") ($GERENCIADOR) ----"
for cmd in zsh git curl cmp awk chsh su; do
    printf '  %-5s %s\n' "$cmd" "$(command -v "$cmd" || echo AUSENTE)"
done

# Só neste container descartável: deixa o chsh trocar o shell sem pedir senha, para
# exercitar o chsh de verdade sem precisar de um terminal (a senha em si não é testada)
if [ -f /etc/pam.d/chsh ]; then
    sed -i '1i auth sufficient pam_permit.so' /etc/pam.d/chsh
else
    printf 'auth sufficient pam_permit.so\naccount sufficient pam_permit.so\n' >/etc/pam.d/chsh
fi

# semsudo: conta comum SEM permissão de sudo (veja o cenário no fim)
for usuario in novo diario semsudo; do
    useradd -m -s /bin/bash "$usuario"
done
for usuario in novo diario; do
    echo "$usuario ALL=(ALL) NOPASSWD:ALL" >"/etc/sudoers.d/$usuario"
    chmod 440 "/etc/sudoers.d/$usuario"
done
echo 'alias antigo="echo do-zshrc-antigo"' >/home/diario/.zshrc
# "usuario:" (sem grupo) usa o grupo principal dele; no openSUSE ele não se chama como o usuário
chown diario: /home/diario/.zshrc

falhas=0
ok() { printf 'ok     %s\n' "$1"; }
falha() { printf 'FALHOU %s\n' "$1"; falhas=$((falhas + 1)); }
verifica() {
    descricao="$1"
    shift
    if "$@"; then ok "$descricao"; else falha "$descricao"; fi
}

# Roda um comando como o usuário $1, num shell bash de login (HOME e PATH corretos),
# mesmo depois de o chsh trocar o shell dele para zsh. Saída em $SAIDA, status em $COD.
como() {
    COD=0
    SAIDA="$(su -s /bin/bash -l "$1" -c "$2" 2>&1 </dev/null)" || COD=$?
}
saida_tem() { printf '%s' "$SAIDA" | grep -qF -- "$1"; }
saida_nao_tem() { ! printf '%s' "$SAIDA" | grep -qF -- "$1"; }
cod_e() { [ "$COD" -eq "$1" ]; }
conta_backups() { find "/home/$1" -maxdepth 1 -name '.zshrc.backup.*' | wc -l; }
sha() { sha256sum "/home/$1/.zshrc" | cut -d' ' -f1; }

echo "---- semsudo: conta sem permissão de sudo (o sudo de verdade recusa) ----"
como semsudo 'sh /setup/install_zsh_setup.sh --sim'
echo "$SAIDA" | tail -n 4
verifica "sem permissão de sudo: o script recusa" cod_e 1
verifica "a recusa explica a falta de permissão de sudo" saida_tem "permissão de sudo"
verifica "a recusa diz que nada foi alterado" saida_tem "Nada foi alterado"
verifica "nada foi criado na conta" bash -c '[ ! -e /home/semsudo/.oh-my-zsh ] && [ ! -e /home/semsudo/.zshrc ] && [ ! -e /home/semsudo/.zsh-setup.lock ]'

echo "---- novo: máquina limpa ----"
como novo 'sh /setup/install_zsh_setup.sh'
echo "$SAIDA" | tail -n 4
verifica "1ª execução termina bem" cod_e 0
verifica "1ª execução sem erro" saida_nao_tem "[ERRO]"
verifica "máquina limpa não pergunta nada" saida_nao_tem "[s/N]"
verifica "oh-my-zsh.sh existe" test -f /home/novo/.oh-my-zsh/oh-my-zsh.sh
como novo 'command -v cmp && command -v awk'
verifica "cmp e awk existem depois da 1ª execução" cod_e 0
verifica "shell padrão virou zsh (chsh real)" bash -c 'getent passwd novo | cut -d: -f7 | grep -q "/zsh$"'

antes="$(sha novo)"
como novo 'sh /setup/install_zsh_setup.sh'
verifica "2ª execução termina bem" cod_e 0
verifica "2ª execução diz que não há o que alterar" saida_tem "Nada a alterar"
verifica "2ª execução não altera o .zshrc" test "$(sha novo)" = "$antes"
verifica "máquina limpa: nenhum backup" test "$(conta_backups novo)" -eq 0

# shellcheck disable=SC2016 # as aspas simples são de propósito: expande lá dentro, como o usuário faria
como novo '(d="$(mktemp -d)" && curl -fsSL -o "$d/install_zsh_setup.sh" file:///setup/install_zsh_setup.sh && sh "$d/install_zsh_setup.sh")'
verifica "comando de uma linha do README funciona" cod_e 0
verifica "comando de uma linha reconhece que está tudo feito" saida_tem "Nada a alterar"

# shellcheck disable=SC2016 # idem: o $ é do zsh dentro do container
como novo 'DISABLE_AUTO_UPDATE=true zsh -i -c "
  print COMPLETIONS=\${#_comps}
  (( \$+functions[_zsh_highlight] )) && print HIGHLIGHT=ok
  (( \$+functions[_zsh_autosuggest_start] )) && print AUTOSUGGEST=ok
  [[ -n \${_comps[docker-compose]} || -n \${_comps[ansible]} ]] && print EXTRA_COMPLETIONS=ok
"'
verifica "zsh abre sem erro" saida_nao_tem "not found"
verifica "realce de sintaxe carregado" saida_tem "HIGHLIGHT=ok"
verifica "sugestões automáticas carregadas" saida_tem "AUTOSUGGEST=ok"
verifica "completions extras carregados" saida_tem "EXTRA_COMPLETIONS=ok"

echo "---- novo: ataques com o ambiente já instalado ----"
rm /home/novo/.oh-my-zsh/custom/plugins/zsh-completions/.git/HEAD
como novo 'sh /setup/install_zsh_setup.sh --sim'
verifica "plugin com .git sem HEAD é refeito" cod_e 0
verifica "o Oh My Zsh de cima não foi tocado" test -f /home/novo/.oh-my-zsh/oh-my-zsh.sh
verifica "a pasta danificada ficou guardada" bash -c 'ls -d /home/novo/.oh-my-zsh/custom/plugins/zsh-completions.corrompido.* >/dev/null'

rm /home/novo/.oh-my-zsh/oh-my-zsh.sh
como novo 'sh /setup/install_zsh_setup.sh --sim'
verifica "Oh My Zsh sem oh-my-zsh.sh é reinstalado" test -f /home/novo/.oh-my-zsh/oh-my-zsh.sh
verifica "a pasta incompleta ficou guardada" bash -c 'ls -d /home/novo/.oh-my-zsh.incompleta.* >/dev/null'

ln -s 999999 /home/novo/.zsh-setup.lock
chown -h novo: /home/novo/.zsh-setup.lock
como novo 'sh /setup/install_zsh_setup.sh --sim'
verifica "trava de processo morto é descartada" cod_e 0
verifica "trava é removida ao final" test ! -e /home/novo/.zsh-setup.lock

echo "---- diario: .zshrc que já tem conteúdo ----"
antes="$(sha diario)"
como diario 'sh /setup/install_zsh_setup.sh'
echo "$SAIDA" | tail -n 6
verifica "sem terminal e sem --sim: recusa" cod_e 1
verifica "recusa explica o --sim" saida_tem "--sim"
verifica "recusa não altera o .zshrc" test "$(sha diario)" = "$antes"
verifica "recusa não instala nada" test ! -e /home/diario/.oh-my-zsh

como diario 'sh /setup/install_zsh_setup.sh --sim'
verifica "com --sim instala" cod_e 0
verifica "gera exatamente 1 backup" test "$(conta_backups diario)" -eq 1
verifica "o backup tem o conteúdo antigo" grep -rqF 'do-zshrc-antigo' /home/diario --include='.zshrc.backup.*'

como diario 'sh /setup/install_zsh_setup.sh'
verifica "2ª execução (sem --sim) termina bem" cod_e 0
verifica "2ª execução diz que não há o que alterar" saida_tem "Nada a alterar"
verifica "continua com 1 backup só" test "$(conta_backups diario)" -eq 1

echo
if [ "$falhas" -eq 0 ]; then
    echo "TUDO OK"
else
    echo "${falhas} verificação(ões) falharam"
    exit 1
fi
