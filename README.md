# ZSH Setup

Script de instalação e configuração automatizada do **Zsh** + **Oh My Zsh** em sistemas Linux e macOS.

## O que faz

1. **Instala dependências** (`zsh`, `git`, `curl`) detectando o gerenciador de pacotes (`apt`, `dnf`, `yum`, `pacman`, `zypper`, `apk` ou `brew`).
2. **Instala o Oh My Zsh** em `~/.oh-my-zsh` de forma não-interativa. Se o download falhar, o script para com erro.
3. **Instala os plugins** `zsh-autosuggestions`, `zsh-completions` e `zsh-syntax-highlighting`, em versões fixadas por commit.
4. **Configura o `~/.zshrc`** com tema `bira`, plugins, `~/.local/bin` e NVM.
5. **Copia seus aliases** de `aliases.local.zsh` para `~/.zshrc.local`, se o arquivo existir ao lado do script.
6. **Define o Zsh como shell padrão** via `chsh`.

Rode como seu usuário, sem `sudo`: a senha é pedida só se faltar algum pacote.

## Antes de alterar, ele pergunta

O script primeiro verifica o que já está instalado e configurado, sem mudar nada.

| Situação | O que acontece |
|---|---|
| Máquina sem `~/.zshrc` e sem Oh My Zsh | Instala direto |
| Já há configuração e algo mudaria | Lista as alterações e pergunta `[s/N]`. Só `s` ou `sim` autoriza |
| Já está tudo instalado e configurado | Avisa e não faz nada |
| Não há terminal para perguntar | Não altera nada |

Para autorizar sem pergunta, use `--sim`:

```bash
./install_zsh_setup.sh --sim
```

## Como usar

### Instalação rápida (sem clonar o repositório)

Pré-requisito: `curl` instalado.

O comando baixa o script para uma pasta temporária e só o executa se o download deu certo. Assim, uma falha de rede para tudo com erro, em vez de não fazer nada em silêncio.

```bash
(d="$(mktemp -d)" && curl -fsSL -o "$d/install_zsh_setup.sh" https://raw.githubusercontent.com/lukasuvinha/zsh-setup/main/install_zsh_setup.sh && sh "$d/install_zsh_setup.sh")
```

### Execução local (clonando ou após editar)

```bash
git clone https://github.com/lukasuvinha/zsh-setup.git
cd zsh-setup
./install_zsh_setup.sh
```

Ao final, reinicie o terminal ou execute `exec zsh`.

## Como atualizar

Se você clonou o repositório:

```bash
cd zsh-setup
git pull
./install_zsh_setup.sh
```

Sem clonar, rode o comando abaixo. Ele busca a versão mais recente do script, mostra o que mudaria e pergunta antes de alterar:

```bash
(d="$(mktemp -d)" && curl -fsSL -o "$d/install_zsh_setup.sh" https://raw.githubusercontent.com/lukasuvinha/zsh-setup/main/install_zsh_setup.sh && sh "$d/install_zsh_setup.sh")
```

Para atualizar sem pergunta, o mesmo comando com `--sim` no final:

```bash
(d="$(mktemp -d)" && curl -fsSL -o "$d/install_zsh_setup.sh" https://raw.githubusercontent.com/lukasuvinha/zsh-setup/main/install_zsh_setup.sh && sh "$d/install_zsh_setup.sh" --sim)
```

Isso atualiza os plugins e o trecho do `~/.zshrc` controlado pelo script. O Oh My Zsh se atualiza à parte, com `omz update`.

## Seu `~/.zshrc`

O script controla apenas o trecho entre `# >>> zsh-setup >>>` e `# <<< zsh-setup <<<`. O que estiver fora dele é preservado nas próximas execuções.

Na primeira execução, um `~/.zshrc` que já exista é substituído (depois da sua autorização) e salvo em `~/.zshrc.backup.<data>`. Copie de lá o que quiser manter.

## Aliases pessoais

Não ficam no script. Há duas opções:

- criar ou editar `~/.zshrc.local`, que o script nunca sobrescreve;
- antes de instalar, copiar `aliases.example.zsh` para `aliases.local.zsh` (ignorado pelo git) e editar. Vale só para a execução local.

## O que modificar

Para personalizar antes de rodar (em uma cópia local ou fork), edite o arquivo `install_zsh_setup.sh`:

- **Seção 0 (`CONFIGURAÇÕES EDITÁVEIS`)**:
  - `ZSH_THEME_NAME`: tema do Oh My Zsh (padrão: `"bira"`).
  - `OHMYZSH_DIR` / `ZSH_CUSTOM_DIR`: diretórios de instalação do Oh My Zsh e plugins customizados.
  - `BACKUP_ZSHRC`: `"true"` para salvar backup do `~/.zshrc` antes de alterar.
  - `SET_DEFAULT_SHELL`: `"true"` para rodar `chsh` automaticamente.
  - `REF_*`: commit fixado do instalador do Oh My Zsh e de cada plugin. Para atualizar, pegue o novo com `git ls-remote <url> HEAD`, troque o valor e rode o script.
- **Seção 3 (`install_all_custom_plugins`)**: adicione plugins externos incluindo em `for_each_plugin` uma linha `"$1" "nome" "url-do-repo.git" "sha-do-commit"`.
- **Seção 4 (`render_zshrc_block`)**: ajuste a lista `plugins=(...)` e as variáveis de ambiente.

## Testes

```bash
sh tests/run.sh
```

Roda `shellcheck`, a checagem de sintaxe e os testes com [bats-core](https://github.com/bats-core/bats-core). Exige `git`, `curl`, `zsh` e `dash`, em Linux x86_64. As ferramentas são baixadas em `tests/.deps/`, sem instalar nada no sistema. Os testes usam um `HOME` temporário e comandos falsos, sem tocar na sua configuração.

## Como testar no Docker

Execute dentro da pasta do repositório. O container é descartado ao sair (`--rm`) e o projeto é montado somente leitura (`:ro`):

```bash
docker run --rm -it -v "$PWD":/setup:ro ubuntu:latest bash -c "/setup/install_zsh_setup.sh && exec zsh"
```

No Alpine, que não tem `bash`:

```bash
docker run --rm -it -v "$PWD":/setup:ro alpine:latest sh -c "/setup/install_zsh_setup.sh && exec zsh"
```

## Ainda não testado

Testado até agora: instalação completa em Alpine (como root) e testes automatizados em Ubuntu com comandos simulados.

Falta testar em execução real:

- [ ] Ubuntu e Debian (`apt-get`)
- [ ] Fedora (`dnf`) e CentOS/RHEL (`yum`)
- [ ] Arch (`pacman`)
- [ ] openSUSE (`zypper`)
- [ ] macOS (`brew`)
- [ ] Usuário comum instalando pacotes com `sudo`
- [ ] Troca do shell padrão com `chsh`, com senha
- [ ] Máquina de uso diário com `~/.zshrc` já personalizado
- [ ] Comandos de uma linha baixando o script do GitHub
