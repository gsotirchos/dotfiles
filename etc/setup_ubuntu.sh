#!/usr/bin/env bash
# shellcheck disable=SC1091
set -euo pipefail

dotfiles="$(
    builtin cd "$(
        realpath "$(dirname "$(realpath "${BASH_SOURCE[0]}")")/.."
    )" > /dev/null && pwd
)"
bright='\033[1m'
reset='\033[0m'

header() { echo -e "\n${bright}- ${1}${reset}"; }
prompt_yn() {
    local _ans=""
    echo -en "\n${bright}${1} [y/N]${reset} "
    read -r _ans || true
    [[ "${_ans}" =~ ^[Yy]$ ]]
}

# --- validate -------------------------------------------------------
if ! command -v lsb_release &> /dev/null || [[ "$(lsb_release -si)" != "Ubuntu" ]]; then
    echo -e "${bright}Error: This script is intended for Ubuntu.${reset}" >&2
    exit 1
fi

# --- system update --------------------------------------------------
header "Updating system packages"
sudo apt update
sudo apt upgrade -y

# --- core prerequisites ---------------------------------------------
header "Installing core prerequisites"
sudo apt install -y \
    git \
    stow \
    curl \
    wget \
    software-properties-common

# --- general system packages ----------------------------------------
header "Installing general system packages"
sudo apt install -y \
    util-linux-extra \
    ubuntu-restricted-extras \
    build-essential \
    cmake \
    ninja-build \
    gdb \
    vcstool \
    git-lfs \
    doxygen \
    cppcheck \
    htop \
    tree \
    jq \
    ripgrep \
    fd-find \
    lsof \
    pv \
    aspell \
    libsecret-1-0 \
    libsecret-1-dev \
    wl-clipboard \
    xclip \
    pipx \
    python3-pip \
    python3-bashate \
    nodejs \
    libfile-homedir-perl \
    light \
    gnome-tweaks \
    dconf-editor \
    chrome-gnome-shell \
    fonts-ubuntu

# --- backlight permissions (for light utility) ----------------------
header "Configuring backlight permissions"
sudo usermod -aG video "${USER}"
sudo udevadm trigger --action=add --subsystem-match=backlight
echo "  Note: log out and back in for the video group to take effect."

# --- LG UltraFine brightness access (hidraw, no sudo) ---------------
header "Configuring LG UltraFine brightness access"
rules_src="${dotfiles}/etc/udev/90-lg-ultrafine.rules"
sudo cp "${rules_src}" /etc/udev/rules.d/
sudo udevadm control --reload
sudo udevadm trigger --subsystem-match=hidraw
echo "  Note: replug the LG display (or re-login) for access to take effect."

# --- keyd (for remapping modifiers) ---------------------------------
# Debian and Ubuntu package the binary as keyd.rvaiya.
if command -v keyd keyd.rvaiya &> /dev/null; then
    header "keyd already installed - skipping."
elif prompt_yn "Install keyd to remap modifiers (Alt/Super swap, Caps Lock as Ctrl; required by xremap)?"; then
    header "Installing keyd"
    # keyd is in the main archive from Ubuntu 25.04 on; fall back to the PPA
    # only when the archive lacks it (e.g. 24.04). The PPA has no Release file
    # for newer releases, so adding it unconditionally breaks `apt update`.
    if ! apt-cache show keyd &> /dev/null; then
        sudo add-apt-repository -y ppa:keyd-team/ppa
        sudo apt update
    fi
    sudo apt install -y keyd
    sudo systemctl enable --now keyd
fi

# --- macOS-style Super shortcuts (via xremap, app-aware) ------------
# Layers on top of keyd: keyd swaps Alt/Meta at the evdev level, xremap
# then rewrites Super+C etc. to Ctrl+C in GTK apps while leaving Emacs
# and the terminal untouched (see packages/xremap/.config/xremap).
if ! command -v xremap &> /dev/null \
    && prompt_yn "Install xremap for macOS-style Super shortcuts?"; then
    header "Installing xremap"
    xr_zip="xremap-linux-x86_64-gnome.zip"
    curl -L -O \
        "https://github.com/xremap/xremap/releases/latest/download/${xr_zip}"
    sudo unzip -o "${xr_zip}" -d /usr/local/bin/
    sudo chmod +x /usr/local/bin/xremap
    rm -f "${xr_zip}"
fi

# Grant input access whenever xremap is present — decoupled from the
# install prompt above so a pre-existing binary still gets set up. All
# steps are idempotent, so this is safe to re-run.
if command -v xremap &> /dev/null; then
    # Run xremap as the user (not root): needs read on /dev/input and
    # write on /dev/uinput.
    header "Configuring xremap input access"
    sudo usermod -aG input "${USER}"
    echo uinput | sudo tee /etc/modules-load.d/uinput.conf > /dev/null
    sudo modprobe uinput
    sudo cp "${dotfiles}/etc/udev/99-uinput.rules" /etc/udev/rules.d/
    sudo udevadm control --reload
    sudo udevadm trigger
    # Apply group/mode to the current /dev/uinput node immediately;
    # udev's static_node option only re-applies on module (re)load.
    sudo chgrp input /dev/uinput && sudo chmod 660 /dev/uinput

    echo "  Next steps:"
    echo "    1. Install the GNOME extension 'Xremap' from"
    echo "       https://extensions.gnome.org/extension/5060/xremap/"
    echo "       (required for per-application rules on Wayland)."
    echo "    2. Log out and back in for the 'input' group to take effect."
    echo "    3. Run setup_dotfiles.sh to stow the config and start the service."
fi

# --- miniforge (conda/mamba) ----------------------------------------
conda_dir="/opt/miniforge"
if [[ -d "${conda_dir}" ]]; then
    header "Miniforge already present at ${conda_dir} — skipping."
elif prompt_yn "Install Miniforge (conda/mamba)?"; then
    header "Installing Miniforge → ${conda_dir}"
    miniforge_script="Miniforge3-$(uname)-$(uname -m).sh"
    curl -L -O \
        "https://github.com/conda-forge/miniforge/releases/latest/download/${miniforge_script}"
    sudo bash "${miniforge_script}" -b -p "${conda_dir}"
    sudo chown -R "${USER}:${USER}" "${conda_dir}"
    rm "${miniforge_script}"
    export MAMBA_NO_BANNER=1
    export MAMBA_ROOT_PREFIX="${conda_dir}"
    # shellcheck disable=SC1091
    source "${conda_dir}/etc/profile.d/conda.sh"
    source "${conda_dir}/etc/profile.d/mamba.sh"
    mamba update --name base conda -y
    mamba update --name base --all -y
    mamba clean --all -y
fi

# --- llvm/clang 18 --------------------------------------------------
if command -v clangd &> /dev/null; then
    header "Clangd already in PATH — skipping."
elif prompt_yn "Install LLVM/Clang 18?"; then
    header "Installing LLVM/Clang 18"
    clang_ver="18"
    llvm_sh="$(mktemp)"
    if curl -fsSL "https://apt.llvm.org/llvm.sh" -o "${llvm_sh}"; then
        chmod +x "${llvm_sh}"
        if ! sudo bash "${llvm_sh}" "${clang_ver}" all; then
            echo "  LLVM APT installer failed (Ubuntu 26.04 may not be listed yet)."
            echo "  Falling back to main Ubuntu repos."
            sudo apt install -y clang clangd clang-format clang-tidy
        fi
    else
        echo "  Could not download llvm.sh — falling back to main repos."
        sudo apt install -y clang clangd clang-format clang-tidy
    fi
    rm -f "${llvm_sh}"
    for tool in clang clangd clang-format clang-tidy; do
        if [[ ! -e "/usr/bin/${tool}" ]] \
            && command -v "${tool}-${clang_ver}" &> /dev/null; then
            echo -n "  Adding symlink: "
            sudo ln -sv "/usr/bin/${tool}-${clang_ver}" "/usr/bin/${tool}"
        fi
    done
fi

# --- shell linters / formatters -------------------------------------
header "Installing shell linters and formatters"
sudo apt install -y shellcheck libxml2-utils
if command -v snap &> /dev/null; then
    sudo snap install shfmt
    sudo snap install universal-ctags --classic
    sudo snap install bash-language-server --classic
    sudo snap install yaml-language-server
else
    echo "  snap not found — falling back for universal-ctags."
    sudo apt install -y universal-ctags
fi
pipx install vim-vint
pipx install pre-commit

# --- python linters / tools -----------------------------------------
if prompt_yn "Install Python linters and tools (pylint, lsp, proselint, vint…)?"; then
    header "Installing Python linters and tools"
    # No ruff: bin/ruff runs it through pipx at the version a repo pins
    for pkg in pyright pylint proselint mypy cmakelang; do
        pipx install "${pkg}"
    done
    pipx inject cmakelang pyyaml
    # pyright downloads its own node on first run; get that out of the
    # way here rather than on the first LSP start inside Emacs.
    pyright --version > /dev/null
fi

# --- node (nvm) + global npm tools ---------------------------------
if prompt_yn "Install nvm, Node LTS and npm tools (markdownlint-cli, devcontainer, mermaid-cli)?"; then
    export NVM_DIR="${HOME}/.nvm"
    if [[ -s "${NVM_DIR}/nvm.sh" ]]; then
        header "nvm already installed — skipping."
    else
        header "Installing nvm"
        nvm_tag="$(curl -fsSL https://api.github.com/repos/nvm-sh/nvm/releases/latest \
            | jq -r .tag_name)"
        # PROFILE=/dev/null: the stowed .bashrc already loads nvm
        curl -fsSL "https://raw.githubusercontent.com/nvm-sh/nvm/${nvm_tag}/install.sh" \
            | PROFILE=/dev/null bash
    fi

    header "Installing Node LTS, markdownlint-cli, the Dev Containers CLI and mermaid-cli"
    set +eu  # nvm.sh is not `set -eu`-safe
    source "${NVM_DIR}/nvm.sh"
    nvm install --lts
    set -eu
    # extra_paths/common/PATH puts current/bin on $PATH, sparing every shell
    # the ~0.5 s of `nvm use`
    ln -sfn "${NVM_DIR}/versions/node/$(nvm current)" "${NVM_DIR}/current"
    # nvm does not carry global packages over to a new LTS; re-run to reinstall
    npm install -g markdownlint-cli @devcontainers/cli @mermaid-js/mermaid-cli
    # mmdc renders through the Chrome that Puppeteer keeps in ~/.cache/puppeteer
    sudo cp "${dotfiles}/etc/apparmor/puppeteer-chrome" /etc/apparmor.d/
    sudo apparmor_parser -r /etc/apparmor.d/puppeteer-chrome
fi

# --- ghostty terminal -----------------------------------------------
if command -v ghostty &> /dev/null; then
    header "Ghostty already installed — skipping."
elif prompt_yn "Install Ghostty terminal?"; then
    header "Installing Ghostty"
    bash -c "$(curl -fsSL https://raw.githubusercontent.com/mkasberg/ghostty-ubuntu/HEAD/install.sh)"
fi

# --- vim (latest with clipboard support) ---------------------------
header "Installing Vim"
sudo apt install -y vim-gtk3 \
    || sudo apt install -y vim-gtk \
    || sudo apt install -y vim

# --- emacs (graphical) ---------------------------------------------
if command -v emacs &> /dev/null; then
    header "Emacs already installed — skipping."
elif prompt_yn "Install Emacs (GTK graphical)?"; then
    header "Installing Emacs (GTK graphical)"
    sudo snap install emacs --channel=pgtk/stable --classic
fi

# --- OpenSysML (SysML v2 CLI and language server) ------------------
if command -v sysml &> /dev/null && command -v sysml-lsp &> /dev/null; then
    header "OpenSysML already installed — skipping."
elif prompt_yn "Install OpenSysML (sysml CLI + sysml-lsp)?"; then
    header "Installing sysml and sysml-lsp → ~/.local/bin"
    sysml_name="opensysml-linux-$(dpkg --print-architecture)"
    sysml_url="https://github.com/Open-MBEE/OpenSysML/releases/latest/download"
    sysml_dir="$(mktemp -d)"
    curl -fsSL -o "${sysml_dir}/${sysml_name}.tar.gz" "${sysml_url}/${sysml_name}.tar.gz"
    curl -fsSL -o "${sysml_dir}/SHA256SUMS.txt" "${sysml_url}/SHA256SUMS.txt"
    (builtin cd "${sysml_dir}" && sha256sum --check --ignore-missing --quiet SHA256SUMS.txt)
    tar -xzf "${sysml_dir}/${sysml_name}.tar.gz" -C "${sysml_dir}"
    install -D -m 755 -t "${HOME}/.local/bin" "${sysml_dir}/sysml" "${sysml_dir}/sysml-lsp"
    rm -rf "${sysml_dir}"
fi

# --- 1password (desktop app + cli) ---------------------------------
if command -v op &> /dev/null && command -v 1password &> /dev/null; then
    header "1Password already installed — skipping."
elif prompt_yn "Install 1Password (desktop app + CLI)?"; then
    header "Installing 1Password (desktop app + CLI)"
    arch="$(dpkg --print-architecture)"
    curl -sS https://downloads.1password.com/linux/keys/1password.asc \
        | sudo gpg --dearmor \
            --output /usr/share/keyrings/1password-archive-keyring.gpg
    echo "deb [arch=${arch} signed-by=/usr/share/keyrings/1password-archive-keyring.gpg] \
https://downloads.1password.com/linux/debian/${arch} stable main" \
        | sudo tee /etc/apt/sources.list.d/1password.list > /dev/null
    sudo mkdir -p /etc/debsig/policies/AC2D62742012EA22/
    curl -sS https://downloads.1password.com/linux/debian/debsig/1password.pol \
        | sudo tee /etc/debsig/policies/AC2D62742012EA22/1password.pol > /dev/null
    sudo mkdir -p /usr/share/debsig/keyrings/AC2D62742012EA22
    curl -sS https://downloads.1password.com/linux/keys/1password.asc \
        | sudo gpg --dearmor \
            --output /usr/share/debsig/keyrings/AC2D62742012EA22/debsig.gpg
    sudo apt update
    sudo apt install -y 1password 1password-cli
fi

# --- starship prompt -----------------------------------------------
if command -v starship &> /dev/null; then
    header "Starship already installed — skipping."
elif prompt_yn "Install Starship prompt?"; then
    header "Installing Starship"
    curl -sS https://starship.rs/install.sh | sh -s -- --yes
fi

# --- deskflow (share keyboard/mouse over LAN, Wayland-capable) ------
if command -v flatpak &> /dev/null \
    && flatpak info org.deskflow.deskflow &> /dev/null; then
    header "Deskflow already installed — skipping."
elif prompt_yn "Install Deskflow (share keyboard/mouse over LAN)?"; then
    header "Installing Deskflow (via Flatpak)"
    sudo apt install -y flatpak
    flatpak remote-add --user --if-not-exists flathub \
        https://flathub.org/repo/flathub.flatpakrepo
    flatpak install -y --user flathub org.deskflow.deskflow
fi

# --- claude code ---------------------------------------------------
if command -v claude &> /dev/null; then
    header "Claude Code already installed — skipping."
elif prompt_yn "Install Claude Code?"; then
    header "Installing Claude Code"
    curl -fsSL https://claude.ai/install.sh | bash
fi

# --- done --------------------------------------------------------------
echo ""
echo -e "${bright}Setup complete. Run next:${reset}"
echo "  bash ~/.dotfiles/etc/setup_dotfiles.sh"
