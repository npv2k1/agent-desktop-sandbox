#!/bin/bash
set -euo pipefail
test "$(id -u)" = 1000
for tool in curl wget jq fish nvim gh git gcc g++ make cmake ssh tailscale docker node npm go rustc cargo rustup helm kubectl minikube install-vscode-server; do
    command -v "$tool"
done
test -x /usr/sbin/sshd
test -x /usr/sbin/tailscaled
git --version
git lfs version
gh version
tailscale version
docker --version
docker compose version
docker buildx version
kubectl version --client
helm version
minikube version
python3 -c 'import sys; assert sys.version_info[:2] == (3, 10)'
pip --version
node -e 'if (!process.release.lts) process.exit(1)'
npm --version
bash -c '. "$NVM_DIR/nvm.sh" --no-use && nvm --version'
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
echo 'fn main() { println!("rust"); }' > hello.rs
rustc hello.rs
./hello
echo 'package main; func main() { println("go") }' > hello.go
go run hello.go
