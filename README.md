# learn-k8s-in-go

Kubernetes を実際に操作しながら、基礎から学ぶためのリポジトリです。

最終的には自作の Go Web API を kind 上で動かし、運用と障害調査まで経験します。

リポジトリ: <https://github.com/melank/learn-k8s-in-go>

## 学習の進め方

- 概念を暗記する前に、クラスタ上の挙動を観察する
- 実習の区切りごとにコミットする
- 問題が起きたら、すぐ直さず `kubectl get` / `describe` / `logs` で調べる

## 必要なツール

| ツール | この環境でのバージョン | 役割 |
| --- | --- | --- |
| git | 2.43.0 | 学習内容の記録 |
| gh | 2.91.0 | GitHub リポジトリ操作 |
| go | 1.22.2 | 学習用 Web API |
| docker | 29.1.3 | kind の実行基盤 |
| kind | v0.33.0 | ローカル Kubernetes クラスタ |
| kubectl | v1.37.0 | クラスタ操作（kind デフォルトの Kubernetes 1.37 に合わせる） |

手元が macOS なら Docker Desktop と Homebrew（`brew install kind kubectl`）でも同じ実習ができます。このリポジトリの手順は **kind + kubectl** であれば共通です。

## リポジトリの取得

```bash
git clone https://github.com/melank/learn-k8s-in-go.git
cd learn-k8s-in-go
```

Go モジュールは初期化済みです。

```bash
cat go.mod
# module github.com/melank/learn-k8s-in-go
# go 1.22.2
```

## 環境構築（Ubuntu 24.04 で実施した手順）

### 1. 既存ツールの確認

```bash
git --version
gh --version
go version
docker version
kind version
kubectl version --client
```

`docker version` は Client（コマンド）と Server（デーモン）の両方を見ます。Client だけ出て Server がエラーなら、Docker は入っているがデーモンが動いていません。

### 2. Docker（未導入だった場合）

この環境は systemd で起動していないため、`systemctl start docker` は使えません。

```bash
sudo apt-get update
sudo apt-get install -y docker.io
sudo nohup dockerd >/tmp/dockerd.log 2>&1 &
tail -n 40 /tmp/dockerd.log
sudo usermod -aG docker "$USER"
newgrp docker
docker version
```

確認のポイント:

- ログに `API listen on /var/run/docker.sock` が出ればデーモンは起動している
- ソケットは `root:docker` なので、ユーザーが `docker` グループに入っていないと `permission denied` になる
- `usermod -aG docker` しただけでは今のシェルには反映されない。`newgrp docker` か再ログインが必要
- セッションを開き直したあとデーモンが落ちていれば、`dockerd` の起動からやり直す

### 3. kind

```bash
curl -Lo /tmp/kind https://kind.sigs.k8s.io/dl/v0.33.0/kind-linux-amd64
chmod +x /tmp/kind
sudo mv /tmp/kind /usr/local/bin/kind
kind version
```

### 4. kubectl

kind v0.33.0 のデフォルトノードイメージは Kubernetes v1.37.0 です。クライアントのバージョンが大きくずれると、一部の操作が拒否されることがあります。

```bash
curl -Lo /tmp/kubectl https://dl.k8s.io/release/v1.37.0/bin/linux/amd64/kubectl
chmod +x /tmp/kubectl
sudo mv /tmp/kubectl /usr/local/bin/kubectl
kubectl version --client
```

## Cloud Agent / 自動セットアップ

Cursor Cloud Agent（および Ubuntu 24.04 のクリーンな環境）では、上記の手動手順を
スクリプト化してある。`.cursor/environment.json` が以下を自動で実行する。

| フェーズ | コマンド | 内容 |
| --- | --- | --- |
| install | `bash scripts/setup-env.sh` | docker.io / fuse-overlayfs / kind v0.33.0 / kubectl v1.37.0 をインストール（冪等） |
| start | `bash scripts/start-env.sh` | dockerd の起動と nested container 向けのカーネル / iptables 調整（毎起動、冪等） |

クラスタの作成とサンプルの適用は学習の一部なので手動で行う。

```bash
# 1. Kubernetes クラスタ (kind) を作る
bash k8s/create-cluster.sh

# 2. サンプルの nginx を Deployment + Service で動かす
kubectl apply -f k8s/nginx.yaml
kubectl rollout status deployment/nginx

# 3. ブラウザ / curl で確認する
kubectl port-forward svc/nginx 8080:80
curl http://127.0.0.1:8080   # → Welcome to nginx!
```

### nested container（overlay 上の overlay）での注意点

Cloud Agent の VM は「コンテナの中で Docker を動かす」構成で、ルートが overlay
ファイルシステムのため、素の設定では詰まる箇所がある。スクリプトはこれらを吸収している。

- **Docker のストレージドライバ**: 既定の overlay2 は overlay 上でマウントできず
  `invalid argument` になる。`fuse-overlayfs` に切り替える（`/etc/docker/daemon.json`）。
- **kind ノード内の containerd**: 同じ理由で overlay スナップショッタが失敗するので、
  `KIND_EXPERIMENTAL_CONTAINERD_SNAPSHOTTER=fuse-overlayfs` を渡す（`create-cluster.sh` が設定）。
- **kind ノードの外向き通信**: ホストに nf_tables と legacy の 2 系統の iptables があり、
  legacy 側の `FORWARD` が `DROP` のままだと image pull が i/o timeout になる。
  `iptables-legacy -P FORWARD ACCEPT` で通す（`start-env.sh` が設定）。
- **kube-proxy**: ホストカーネル (nf_tables) と node 内 iptables-nft の非互換で
  iptables モードの `iptables-restore` が失敗し、ClusterIP / DNS が通らない。
  kube-proxy を **nftables モード** にする（`k8s/kind-config.yaml`）。

## これからやること

1. kind でクラスタを作り、kubectl で Cluster / Node を観察する
2. nginx を Pod として起動し、状態・ログ・詳細を見る
3. Pod を削除して挙動を確認する
4. nginx を Deployment として起動し、Pod との違いを実験から理解する
5. nginx を自作 Go Web API に置き換える

## 学習ログ

### 2026-08-29: 環境構築と Go モジュール初期化

- git / gh / go は利用可能だった
- Docker・kind・kubectl は未導入だったので上記手順で入れた
- Public リポジトリ `melank/learn-k8s-in-go` を作成した
- `go.mod` でモジュール `github.com/melank/learn-k8s-in-go`（Go 1.22.2）を宣言した
- Docker はパッケージ導入後もデーモン未起動・権限不足で一度失敗し、ログと `ls` / `id` で切り分けた

### 2026-08-29: Cloud Agent 環境の自動化と nested container 対応

- `.cursor/environment.json` と `scripts/setup-env.sh` / `scripts/start-env.sh` で環境構築を自動化した
- overlay 上の overlay で Docker が `invalid argument` になったため `fuse-overlayfs` に切り替えた
- kind ノード内の containerd も同様に `KIND_EXPERIMENTAL_CONTAINERD_SNAPSHOTTER=fuse-overlayfs` で回避した
- legacy iptables の `FORWARD DROP` で image pull が timeout していたので `FORWARD ACCEPT` にした
- kube-proxy の iptables モードがカーネル非互換で失敗し ClusterIP / DNS が不通だったため nftables モードに変更した
- `kind create cluster` → `kubectl apply -f k8s/nginx.yaml` → `port-forward` で `Welcome to nginx!` を確認した
