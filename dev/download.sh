#!/bin/bash
set -euo pipefail
arch=$1
mkdir -p /out/bin /out/nvm
fetch() {
    local hash=$2
    if [[ $arch == arm64 ]]; then hash=$3; fi
    curl -fsSL --retry 4 --retry-all-errors "$1" -o artifact
    echo "$hash  artifact" | sha256sum -c -
}

fetch "https://github.com/cli/cli/releases/download/v2.107.0/gh_2.107.0_linux_$arch.tar.gz" \
    3ff57ee1d323cf8ccb836f8fa4e59b9490aec0ebf596478e90f2ddd796bbb270 \
    2aa49071b5cc4665ae6f3af7d513f874fa9a648daf0aa4107f0630444ffbca1f
tar xzf artifact -C /out/bin --strip-components=2 "gh_2.107.0_linux_$arch/bin/gh"

fetch "https://github.com/git-lfs/git-lfs/releases/download/v3.8.1/git-lfs-linux-$arch-v3.8.1.tar.gz" \
    e72cf723a4a660438862282e8aecf3885fc8123e88bfcad534cf6b941a354b75 \
    67895dd77b63329796bc5efdd47b57f218e1f7b98717ebaf936a8238dbcaec0f
tar xzf artifact -C /out/bin --strip-components=1 git-lfs-3.8.1/git-lfs

fetch "https://dl.k8s.io/release/v1.37.4/bin/linux/$arch/kubectl" \
    dbb78632a3ce9f64c5dbe98bf4200d3063ef67f806745cdf95caf0e1497f4ca8 \
    266da77a984d697e61062c7e37ddfee81b95804913ea7e564a9188a04784d871
install artifact /out/bin/kubectl

fetch "https://get.helm.sh/helm-v4.3.3-linux-$arch.tar.gz" \
    6cdf79e68da335e67f615c89c9ff090ff4733dbfef5ee8fd5f93ffbdd7460656 \
    4df87b2eb63600185b960efb3eb16524e4cc50a0165555943639fae4ca462637
tar xzf artifact -C /out/bin --strip-components=1 linux-$arch/helm

fetch "https://github.com/kubernetes/minikube/releases/download/v1.39.0/minikube-linux-$arch" \
    b738496da01be06bbaf80c688f57ce25acd3849fbb518155f3a88e03ef555aa4 \
    202f331cb677761c5aec81c58472d16d65707358b9f66226210be3fe3275b1c3
install artifact /out/bin/minikube

sha=aa3cfce7e2e7f408da315c25b4558be540b1f7372e3894f342be853a1f7e3b4d
fetch https://codeload.github.com/nvm-sh/nvm/tar.gz/refs/tags/v0.42.0 "$sha" "$sha"
tar xzf artifact -C /out/nvm --strip-components=1
