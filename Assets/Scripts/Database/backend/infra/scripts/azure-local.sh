#!/usr/bin/env bash
set -euo pipefail

# Runner satu perintah untuk mengelola Azure IaC + demo Multi-VM langsung dari Git Bash (VS Code / laptop).
# Pemakaian:
#   bash azure-local.sh up [--clean]   # Login (jika perlu), siapkan SSH key, terraform apply, tunggu /health siap
#   bash azure-local.sh status          # Cek container VM-1/VM-2 & test /health 6x
#   bash azure-local.sh stop-vm1        # Matikan container VM-1 lalu buktikan trafik pindah ke VM-2
#   bash azure-local.sh start-vm1       # Nyalakan kembali container VM-1
#   bash azure-local.sh down            # Hapus seluruh resource Azure demo (terraform destroy)

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AZURE_DIR="$(cd "$SCRIPT_DIR/../azure" && pwd)"
TFVARS_FILE="$AZURE_DIR/terraform.tfvars"
SSH_KEY="$HOME/.ssh/azure_game_key"
SSH_PUB="$HOME/.ssh/azure_game_key.pub"

ensure_az_login() {
  if ! command -v az >/dev/null 2>&1; then
    echo "ERROR: Azure CLI (az) tidak ditemukan di PATH. Tutup & buka ulang VS Code setelah install az."
    exit 1
  fi
  az config set core.enable_broker_on_windows=false >/dev/null 2>&1 || true
  if ! az account show >/dev/null 2>&1; then
    echo "==> Belum login Azure. Membuka login..."
    if ! az login; then
      echo "Login browser gagal/terhambat. Mencoba device code..."
      az login --use-device-code
    fi
  fi
  echo "==> Subscription aktif:"
  az account show --query "{Name:name, ID:id, State:state}" -o table
}

ensure_ssh_and_tfvars() {
  if [ ! -f "$TFVARS_FILE" ]; then
    cp "$AZURE_DIR/terraform.tfvars.example" "$TFVARS_FILE"
    echo "ERROR: $TFVARS_FILE belum ada (baru dibuat dari template). Isi secret terlebih dahulu!"
    exit 1
  fi

  mkdir -p "$HOME/.ssh"
  chmod 700 "$HOME/.ssh"
  if [ ! -f "$SSH_KEY" ] || [ ! -f "$SSH_PUB" ]; then
    echo "==> Membuat SSH key permanen di $SSH_KEY..."
    ssh-keygen -t ed25519 -f "$SSH_KEY" -N ""
  fi

  local pub_key
  pub_key="$(tr -d '\r\n' < "$SSH_PUB")"
  local current_pub
  current_pub="$(awk -F'"' '/^ssh_public_key[[:space:]]*=/{print $2}' "$TFVARS_FILE" | tr -d '\r' || true)"

  if [ "$current_pub" != "$pub_key" ]; then
    echo "==> Menyelaraskan ssh_public_key di terraform.tfvars dengan $SSH_PUB..."
    local tmp_file
    tmp_file="$(mktemp)"
    awk -v pub="$pub_key" '
      /^ssh_public_key[[:space:]]*=/ { print "ssh_public_key = \"" pub "\""; next }
      { print }
    ' "$TFVARS_FILE" > "$tmp_file"
    mv "$tmp_file" "$TFVARS_FILE"
  fi
}

get_rg_name() {
  local rg
  rg="$(awk -F'"' '/^resource_group_name[[:space:]]*=/{print $2}' "$TFVARS_FILE" | tr -d '\r')"
  echo "${rg:-rg-gamepemadam-cloud}"
}

get_lb_ip() {
  local ip
  ip="$((terraform -chdir="$AZURE_DIR" output -raw load_balancer_public_ip 2>/dev/null || true) | tr -d '\r')"
  if [ -z "$ip" ]; then
    echo "ERROR: IP Load Balancer belum tersedia. Jalankan 'up' terlebih dahulu." >&2
    exit 1
  fi
  echo "$ip"
}

ssh_vm() {
  local port="$1"
  local cmd="$2"
  local lb_ip="$3"
  ssh-keygen -R "[$lb_ip]:$port" >/dev/null 2>&1 || true
  ssh -i "$SSH_KEY" -o StrictHostKeyChecking=accept-new -o ConnectTimeout=10 -p "$port" "azureuser@$lb_ip" "$cmd"
}

cmd_up() {
  local clean_flag="${1:-}"
  ensure_az_login
  ensure_ssh_and_tfvars

  if [ ! -d "$AZURE_DIR/.terraform" ]; then
    echo "==> Menjalankan terraform init..."
    terraform -chdir="$AZURE_DIR" init
  fi

  local rg
  rg="$(get_rg_name)"
  echo "==> Memeriksa state lokal & Resource Group '$rg' di Azure..."
  local state_count="0"
  if [ -f "$AZURE_DIR/terraform.tfstate" ]; then
    state_count="$((terraform -chdir="$AZURE_DIR" state list 2>/dev/null || true) | wc -l | tr -d ' \r')"
  fi
  local rg_exists
  rg_exists="$((az group exists -n "$rg" 2>/dev/null || echo "false") | tr -d '\r')"

  if [ "$state_count" = "0" ] && [ "$rg_exists" = "true" ]; then
    if [ "$clean_flag" = "--clean" ]; then
      echo "==> Menghapus Resource Group lama ($rg) yang tidak tercatat di state lokal..."
      az group delete -n "$rg" --yes
    else
      echo "PERINGATAN: Resource Group '$rg' sudah ada di Azure (kemungkinan sisa Cloud Shell) tapi state lokal kosong."
      read -r -p "Hapus RG '$rg' yang lama agar tidak bentrok sebelum apply? [y/N] " ans
      if [[ "$ans" =~ ^[Yy]$ ]]; then
        az group delete -n "$rg" --yes
      else
        echo "Dibatalkan. Jalankan ulang dengan --clean atau hapus RG manual."
        exit 1
      fi
    fi
  fi

  echo "==> Menerbangkan infrastruktur Azure (terraform apply)..."
  terraform -chdir="$AZURE_DIR" apply -parallelism=2 -auto-approve

  local lb_ip
  lb_ip="$(get_lb_ip)"
  echo ""
  echo "=========================================="
  echo "Portal URL : http://$lb_ip"
  echo "Health URL : http://$lb_ip/health"
  echo "=========================================="
  echo "==> Menunggu container portal-app di VM selesai build (~2-4 menit)..."

  for attempt in $(seq 1 30); do
    if curl -sf --max-time 4 "http://$lb_ip/health" >/dev/null 2>&1; then
      echo ""
      echo "==> SIAP! Server merespons:"
      curl -sI "http://$lb_ip/health" | grep -iE '^(HTTP/|x-handled-by:)' || true
      echo "Buka di browser: http://$lb_ip"
      return 0
    fi
    printf "."
    sleep 10
  done

  echo ""
  echo "CATATAN: VM masih menyelesaikan cloud-init/docker build. Cek log dengan:"
  echo "  bash \"$0\" status"
}

cmd_status() {
  ensure_az_login
  local lb_ip
  lb_ip="$(get_lb_ip)"
  echo "==> LB IP: $lb_ip"
  echo "==> Cek 6x request ke /health:"
  for i in 1 2 3 4 5 6; do
    printf "  #%d -> " "$i"
    curl -sI --max-time 5 "http://$lb_ip/health" | tr -d '\r' | grep -i '^x-handled-by:' || echo "(belum merespons)"
  done
  echo "==> Docker ps di VM-1 (port 2201):"
  ssh_vm 2201 "sudo docker ps --format 'table {{.Names}}\t{{.Status}}'; sudo tail -n 5 /var/log/deploy-portal.log 2>/dev/null || true" "$lb_ip" || true
  echo "==> Docker ps di VM-2 (port 2202):"
  ssh_vm 2202 "sudo docker ps --format 'table {{.Names}}\t{{.Status}}'; sudo tail -n 5 /var/log/deploy-portal.log 2>/dev/null || true" "$lb_ip" || true
}

cmd_stop_vm1() {
  local lb_ip
  lb_ip="$(get_lb_ip)"
  echo "==> Mematikan container portal-app di VM-1..."
  ssh_vm 2201 "sudo docker stop portal-app" "$lb_ip"
  echo "==> Menunggu health probe Load Balancer beralih (12 detik)..."
  sleep 12
  echo "==> Uji 4x request setelah VM-1 ditutup:"
  for i in 1 2 3 4; do
    printf "  #%d -> " "$i"
    curl -sI --max-time 5 "http://$lb_ip/health" | tr -d '\r' | grep -i '^x-handled-by:' || echo "(timeout)"
  done
}

cmd_start_vm1() {
  local lb_ip
  lb_ip="$(get_lb_ip)"
  echo "==> Menyalakan kembali container portal-app di VM-1..."
  ssh_vm 2201 "sudo docker start portal-app" "$lb_ip"
  sleep 10
  echo "==> VM-1 aktif kembali. Cek 4x request:"
  for i in 1 2 3 4; do
    printf "  #%d -> " "$i"
    curl -sI --max-time 5 "http://$lb_ip/health" | tr -d '\r' | grep -i '^x-handled-by:' || echo "(timeout)"
  done
}

cmd_down() {
  ensure_az_login
  echo "==> Menghancurkan resource demo Azure (terraform destroy)..."
  terraform -chdir="$AZURE_DIR" destroy -parallelism=1 -auto-approve
  echo "==> Selesai! Storage gamestorage1 lama & Supabase tetap aman."
}

case "${1:-}" in
  up)        cmd_up "${2:-}" ;;
  status)    cmd_status ;;
  stop-vm1)  cmd_stop_vm1 ;;
  start-vm1) cmd_start_vm1 ;;
  down)      cmd_down ;;
  *)
    echo "Pemakaian: bash $0 {up [--clean]|status|stop-vm1|start-vm1|down}"
    exit 1
    ;;
esac
