#!/bin/bash
# Roda DENTRO do container (veja e2e-container.sh). Começa como root só para criar
# dois usuários comuns com sudo; a instalação em si roda como esses usuários.
#
#   novo    máquina limpa, sem .zshrc
#   diario  máquina de uso diário, com um .zshrc que já tem conteúdo
set -u

export DEBIAN_FRONTEND=noninteractive
apt-get update -qq >/dev/null
apt-get install -y -qq sudo >/dev/null

# Só neste container descartável: deixa o chsh trocar o shell sem pedir senha, para
# exercitar o chsh de verdade sem precisar de um terminal (a senha em si não é testada)
sed -i '1i auth sufficient pam_permit.so' /etc/pam.d/chsh

for usuario in novo diario; do
    useradd -m -s /bin/bash "$usuario"
    echo "$usuario ALL=(ALL) NOPASSWD:ALL" >"/etc/sudoers.d/$usuario"
    chmod 440 "/etc/sudoers.d/$usuario"
done
echo 'alias antigo="echo do-zshrc-antigo"' >/home/diario/.zshrc
chown diario:diario /home/diario/.zshrc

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

echo "---- novo: máquina limpa ----"
como novo 'sh /setup/install_zsh_setup.sh'
echo "$SAIDA" | tail -n 4
verifica "1ª execução termina bem" cod_e 0
verifica "1ª execução sem erro" saida_nao_tem "[ERRO]"
verifica "máquina limpa não pergunta nada" saida_nao_tem "[s/N]"
verifica "oh-my-zsh.sh existe" test -f /home/novo/.oh-my-zsh/oh-my-zsh.sh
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
chown -h novo:novo /home/novo/.zsh-setup.lock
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
