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

## Cloud Agent 環境（自動セットアップ）

Cursor Cloud Agent 用に、上記の手順を自動化した設定を `.cursor/` に用意しています。

- `.cursor/environment.json` … 環境定義（`install` と `start` を宣言）
- `.cursor/install.sh` … Docker Engine・kind・kubectl の冪等インストールと Go モジュールの準備
- `.cursor/start.sh` … 起動ごとの初期化（Docker デーモン起動、inotify 上限の引き上げ など）
- `scripts/kind-up.sh` / `scripts/kind-down.sh` … 学習用クラスタの作成・削除

クラスタを立ち上げて動作確認するには次を実行します。

```bash
scripts/kind-up.sh --demo     # learn クラスタを作り、nginx を Deployment/Service で公開
kubectl port-forward svc/web 8080:80
curl http://localhost:8080/   # "Welcome to nginx!" が返れば成功
scripts/kind-down.sh          # 後片付け
```

### ネスト環境ならではの注意点

Cloud Agent の VM はコンテナの中で動くため、素直に `kind create cluster` すると失敗します。`.cursor/start.sh` は次の 2 点を吸収しています。

- **ストレージ**: VM の `/` は overlayfs なので、Docker の `overlay2` も kind ノード内の containerd も overlay を重ねられず `invalid argument` で落ちます。ext4 のループバックイメージ（`/var/lib/kind-docker-data.img`）を `/mnt/docker-data` にマウントし、そこを Docker の `data-root` にすることで解決します。
- **ネットワーク**: この VM のホスト側ファイアウォールはデフォルトの Docker ブリッジ（`172.17.0.0/16`）だけを NAT します。kind が作る専用ネットワークは egress が遮断され、イメージ pull がタイムアウトします。そのため `KIND_EXPERIMENTAL_DOCKER_NETWORK=bridge` を既定にし、kind をデフォルトブリッジ上で動かしています（単一ノード構成向け）。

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

### 2026-08-29: Cloud Agent 環境の自動化

- `.cursor/environment.json` と `install.sh` / `start.sh`、`scripts/kind-up.sh` を追加し、Docker・kind・kubectl の導入とクラスタ作成を自動化した
- ネスト環境では overlay を重ねられず、ext4 ループバックを Docker の `data-root` にする必要があると分かった
- kind 専用ネットワークは egress が遮断され、デフォルトブリッジ（`KIND_EXPERIMENTAL_DOCKER_NETWORK=bridge`）に載せると解決した
- `kind create cluster` → nginx を Deployment/Service で公開し、`Welcome to nginx!` を `curl` で確認した
