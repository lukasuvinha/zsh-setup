# ZSH Setup

Script de instalação e configuração automatizada do **Zsh** + **Oh My Zsh** em sistemas Linux e macOS.

## O que faz

1. **Instala dependências** (`zsh`, `git`, `curl`, e `cmp` e `awk` quando faltam: pacotes `diffutils` e `gawk`) detectando o gerenciador de pacotes (`apt`, `dnf`, `yum`, `pacman`, `zypper`, `apk` ou `brew`).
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

Proteções adicionais:

- **Nada é apagado.** Uma pasta incompleta do Oh My Zsh vira `~/.oh-my-zsh.incompleta.<data>`, e um plugin com repositório git danificado vira `<plugin>.corrompido.<data>`. Depois disso, a instalação é refeita.
- **Uma execução por vez.** A trava `~/.zsh-setup.lock` impede duas execuções simultâneas. Se uma execução foi interrompida à força, a trava abandonada é descartada sozinha.
- **Configuração conferida antes de começar.** `HOME` e os valores da Seção 0 (caminhos, commits, tema) são validados antes de qualquer alteração.
- **Rede com limite de tempo.** Uma conexão que trava não deixa o script esperando para sempre.
- **`sudo` conferido antes da pergunta.** Se faltam pacotes e a conta não pode usar o `sudo` (sem permissão, ou sem terminal para a senha), o script explica e sai sem alterar nada.
- **Sistemas atômicos (Silverblue, Kinoite, Bazzite).** O script nunca usa o `dnf` neles. Se faltam pacotes e o Homebrew (`brew`) está instalado, usa o `brew`, que instala na sua pasta pessoal e dispensa o `sudo`. Sem o `brew`, para antes da pergunta e mostra o `rpm-ostree install <pacotes>`, seguido de reinício e de rodar o script de novo. Se nada falta, segue normal, pois só altera a sua pasta pessoal.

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

Roda `shellcheck`, a checagem de sintaxe em `dash`, `bash` e `zsh`, e os testes com [bats-core](https://github.com/bats-core/bats-core). Exige `git`, `curl`, `zsh` e `dash`, em Linux x86_64. As ferramentas são baixadas em `tests/.deps/`, sem instalar nada no sistema. Os testes usam um `HOME` temporário e comandos falsos, sem tocar na sua configuração.

Instalação de ponta a ponta num container descartável, como usuário comum com `sudo` (exige Docker):

```bash
sh tests/e2e-container.sh ubuntu:24.04
```

O mesmo teste roda em outras distribuições, trocando a imagem: `debian:stable`, `fedora:latest`, `opensuse/tumbleweed`, `opensuse/leap`, `archlinux:latest` e `linuxmintd/mint22.3-amd64`. Atenção ao espaço em disco: a imagem do Mint ocupa gigabytes. Por isso o teste confere o espaço livre antes de baixar e recusa se for pouco (4000 MB para imagem nova, 800 MB para uma que já está no Docker). Para trocar o limite, use `E2E_MIN_FREE_MB=<megabytes> sh tests/e2e-container.sh <imagem>`.

O GitHub Actions (`.github/workflows/ci.yml`) roda os dois em cada pull request: `shellcheck` e `bats`, e a instalação completa em Ubuntu 22.04 e 24.04, Debian, Linux Mint 22.3, Fedora, Arch Linux e openSUSE (Tumbleweed e Leap), com as imagens fixadas pelo digest.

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

Testado em execução real, em containers e como usuário comum com `sudo` (instalação completa, segunda execução sem alterações, `chsh` e ataques de recuperação): Ubuntu 22.04 e 24.04, Debian 13 (`apt-get`), Fedora 45 (`dnf`), openSUSE Tumbleweed e Leap 16.1 (`zypper`). O Arch Linux (`pacman`) passou no CI do GitHub. O Alpine foi testado como root. Fedora e openSUSE não trazem o `cmp` e, no Tumbleweed, nem o `awk`: o script os instala. Os testes automatizados rodam em Ubuntu, com comandos simulados.

Falta testar:

- [ ] Linux Mint 22.3: está na matriz do CI, mas ainda não foi executado
- [ ] CentOS/RHEL (`yum`)
- [ ] Sistemas atômicos de verdade (Silverblue, Kinoite, Bazzite): o aviso do `rpm-ostree` e o uso do `brew` só foram exercitados com um marcador e comandos simulados nos testes bats; nenhum teste em container ou máquina real
- [ ] macOS (`brew`)
- [ ] `sudo` que pede senha e troca do shell com `chsh` pedindo senha (nos containers, a senha foi dispensada)
- [ ] Máquina de uso diário com `~/.zshrc` personalizado de verdade
- [ ] Comandos de uma linha baixando o script do GitHub (só foram testados com um arquivo local)
- [ ] A matriz completa do workflow no GitHub: o job do Linux Mint 22.3 ainda não rodou lá
