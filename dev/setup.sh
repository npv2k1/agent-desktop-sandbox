#!/bin/bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
curl -fsSL --retry 4 https://pkgs.tailscale.com/stable/debian/trixie.noarmor.gpg \
    -o /usr/share/keyrings/tailscale.gpg
echo 'deb [signed-by=/usr/share/keyrings/tailscale.gpg] https://pkgs.tailscale.com/stable/debian trixie main' > /etc/apt/sources.list.d/tailscale.list
apt-get update
apt-get install -y --no-install-recommends \
    build-essential pkg-config cmake libssl-dev libcurl4t64 libexpat1 perl \
    curl wget jq zip unzip xz-utils less nano ripgrep rsync tmux procps htop \
    iproute2 iputils-ping dnsutils netcat-openbsd bash-completion locales \
    openssh-client openssh-server fish neovim rustup tailscale
rm -rf /var/lib/apt/lists/* /etc/ssh/ssh_host_*
mkdir -p /run/sshd
install -d -m 0700 -o agent -g agent /run/user/1000
git lfs install --system --skip-repo
install -d -o agent -g agent /opt/python /opt/venv /opt/rustup
mkdir -p "$NVM_DIR/versions/node" "$NVM_DIR/alias"
ln -s /usr/local "$NVM_DIR/versions/node/$(node --version)"
node --version > "$NVM_DIR/alias/default"
echo 'if [ -n "$BASH_VERSION" ]; then . /opt/nvm/nvm.sh --no-use; fi' >> /etc/bash.bashrc
echo 'export PATH="/opt/venv/bin:/usr/local/go/bin:$HOME/.cargo/bin:$HOME/.local/bin:$PATH"' > /etc/profile.d/development.sh
