# ZSH Setup

Script de instalação e configuração automatizada do **Zsh** + **Oh My Zsh** em sistemas Linux e macOS.

## O que faz

1. **Instala dependências** (`zsh`, `git`, `curl`) detectando o gerenciador de pacotes (`apt`, `dnf`, `yum`, `pacman`, `zypper`, `apk` ou `brew`).
2. **Instala o Oh My Zsh** em `~/.oh-my-zsh` de forma não-interativa.
3. **Instala/atualiza plugins customizados**:
   - `zsh-autosuggestions`
   - `zsh-completions`
   - `zsh-syntax-highlighting`
4. **Gera o `~/.zshrc`** (fazendo backup do anterior) com tema `bira`, plugins padrão (`git`, `sudo`, `colored-man-pages`, `command-not-found`), suporte a `~/.local/bin`, NVM e aliases pessoais.
5. **Define o Zsh como shell padrão** via `chsh`.

## Como usar

### Instalação rápida (sem clonar o repositório)

*(Pré-requisito: `curl` instalado)*

Copie e cole no terminal:

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/lukasuvinha/zsh-setup/main/install_zsh_setup.sh)"
```

### Execução local (clonando ou após editar)

```bash
git clone https://github.com/lukasuvinha/zsh-setup.git
cd zsh-setup
./install_zsh_setup.sh
```

Ao final, reinicie o terminal ou execute `exec zsh`.

## O que modificar

Para personalizar antes de rodar (em uma cópia local ou fork), edite o arquivo `install_zsh_setup.sh`:

- **Seção 0 (`CONFIGURAÇÕES EDITÁVEIS`)**:
  - `ZSH_THEME_NAME`: tema do Oh My Zsh (padrão: `"bira"`).
  - `OHMYZSH_DIR` / `ZSH_CUSTOM_DIR`: diretórios de instalação do Oh My Zsh e plugins customizados.
  - `BACKUP_ZSHRC`: `"true"` para salvar backup do `~/.zshrc` atual antes de sobrescrever.
  - `SET_DEFAULT_SHELL`: `"true"` para rodar `chsh` automaticamente.
- **Seção 3 (`install_all_custom_plugins`)**: adicione novos plugins externos com `install_custom_plugin "nome" "url-do-repo.git"`.
- **Seção 4 (`configure_zshrc`)**: ajuste a lista `plugins=(...)`, variáveis de ambiente/PATH e os `alias` pessoais no final do arquivo.

## Como testar no Docker para validação

Para testar o script em um ambiente limpo sem alterar sua máquina, execute dentro da pasta do repositório (`zsh-setup`) usando um container Ubuntu descartável com a flag `--rm` (ele apaga tudo automaticamente ao sair com `exit`, garantindo que cada execução comece do zero) e montagem somente leitura (`:ro`):

```bash
docker run --rm -it -v "$PWD":/setup:ro ubuntu:latest bash -c "/setup/install_zsh_setup.sh && exec zsh"
```

*(Opcional: para remover também a imagem base do Ubuntu depois dos testes, rode `docker rmi ubuntu:latest`.)*

