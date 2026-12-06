#!/usr/bin/env bash
set -euo pipefail

# Skrip standalone untuk clone HANYA folder backend dari branch GitHub tertentu
# (tidak perlu merge ke main), lalu build & jalankan container Docker portal-app.
#
# Pemakaian manual di Azure VM:
#   sudo SERVER_INSTANCE=VM-1 bash deploy-vm.sh
#   sudo SERVER_INSTANCE=VM-2 bash deploy-vm.sh

REPO_URL="${REPO_URL:-https://github.com/Cahya815/GameDevUnityProject.git}"
GIT_BRANCH="${GIT_BRANCH:-cloud/azure-ha-demo}"
APP_SUBDIR="${APP_SUBDIR:-Assets/Scripts/Database/backend}"
REPO_DIR="${REPO_DIR:-/opt/repo}"
ENV_FILE="${ENV_FILE:-/opt/game-portal.env}"
SERVER_INSTANCE="${SERVER_INSTANCE:-VM-1}"
FORCE_CONNECTION_CLOSE="${FORCE_CONNECTION_CLOSE:-true}"
CONTAINER_NAME="${CONTAINER_NAME:-portal-app}"
IMAGE_NAME="${IMAGE_NAME:-game-portal}"
HOST_PORT="${HOST_PORT:-80}"

echo "==> [1/4] Clone HANYA '$APP_SUBDIR' dari branch '$GIT_BRANCH'..."
sudo rm -rf "$REPO_DIR"
if ! sudo git clone --depth 1 --single-branch --branch "$GIT_BRANCH" --filter=blob:none --sparse "$REPO_URL" "$REPO_DIR"; then
  echo "    Fallback: clone branch tanpa blob filter..."
  sudo rm -rf "$REPO_DIR"
  sudo git clone --depth 1 --single-branch --branch "$GIT_BRANCH" "$REPO_URL" "$REPO_DIR"
else
  sudo git -C "$REPO_DIR" sparse-checkout set --cone "$APP_SUBDIR"
fi

APP_PATH="$REPO_DIR/$APP_SUBDIR"
if [ ! -f "$APP_PATH/Dockerfile" ]; then
  echo "ERROR: Dockerfile tidak ditemukan di $APP_PATH"
  exit 1
fi

echo "==> [2/4] Pastikan konfigurasi .env tersedia di $ENV_FILE..."
if [ ! -f "$ENV_FILE" ]; then
  if [ -f "$APP_PATH/.env" ]; then
    sudo cp "$APP_PATH/.env" "$ENV_FILE"
    echo "    Menyalin $APP_PATH/.env -> $ENV_FILE"
  elif [ -f "$APP_PATH/.env.example" ]; then
    sudo cp "$APP_PATH/.env.example" "$ENV_FILE"
    echo "PERINGATAN: $ENV_FILE dibuat dari .env.example. Isi kredensial asli lalu jalankan ulang!"
    exit 1
  else
    echo "ERROR: File $ENV_FILE dan .env tidak ditemukan!"
    exit 1
  fi
fi
sudo chmod 600 "$ENV_FILE"

echo "==> [3/4] Build Docker image '$IMAGE_NAME'..."
sudo docker build --target production -t "$IMAGE_NAME" "$APP_PATH"

echo "==> [4/4] Jalankan container '$CONTAINER_NAME' sebagai $SERVER_INSTANCE di port $HOST_PORT..."
sudo docker rm -f "$CONTAINER_NAME" >/dev/null 2>&1 || true
sudo docker run -d \
  --restart always \
  --name "$CONTAINER_NAME" \
  -p "${HOST_PORT}:3000" \
  --env-file "$ENV_FILE" \
  -e "NODE_ENV=production" \
  -e "PORT=3000" \
  -e "SERVER_INSTANCE=$SERVER_INSTANCE" \
  -e "FORCE_CONNECTION_CLOSE=$FORCE_CONNECTION_CLOSE" \
  "$IMAGE_NAME"

echo "==> Selesai! Cek health lokal:"
sleep 2
curl -i "http://127.0.0.1:${HOST_PORT}/health" || true
