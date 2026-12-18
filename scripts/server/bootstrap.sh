#!/usr/bin/env bash
# Richt een verse Debian 13-VM in voor Werfboek. Eén keer draaien, als root, op de VM.
#
#   sudo ./bootstrap.sh --rol test
#   sudo ./bootstrap.sh --rol prod --thuisnet 192.168.1.0/24
#
# Wat het doet: updates, Docker, firewall, automatische beveiligingsupdates, fail2ban,
# gebruiker 'deploy', mappen in /opt/werfboek, Docker-logrotatie en Tailscale.

source "$(dirname "$0")/../lib/common.sh"

ROL=""; THUISNET="192.168.1.0/24"; TAILSCALE=1

while [[ $# -gt 0 ]]; do
  case "$1" in
    --rol) ROL="$2"; shift 2 ;;
    --thuisnet) THUISNET="$2"; shift 2 ;;
    --zonder-tailscale) TAILSCALE=0; shift ;;
    *) die "Onbekende optie: $1" ;;
  esac
done

als_root
[[ "$ROL" =~ ^(test|prod)$ ]] || die "Gebruik --rol test|prod"

titel "Systeem bijwerken"
export DEBIAN_FRONTEND=noninteractive
apt-get update -q
apt-get upgrade -yq
apt-get install -yq ca-certificates curl gnupg ufw fail2ban unattended-upgrades \
  qemu-guest-agent jq git htop postgresql-client
systemctl enable --now qemu-guest-agent
ok "Basispakketten geïnstalleerd"

titel "Automatische beveiligingsupdates"
cat > /etc/apt/apt.conf.d/20auto-upgrades <<'EOF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
EOF
ok "unattended-upgrades staat aan"

titel "Docker installeren"
if ! command -v docker >/dev/null; then
  install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
  chmod a+r /etc/apt/keyrings/docker.asc
  # shellcheck disable=SC1091
  codename="$(. /etc/os-release && echo "$VERSION_CODENAME")"
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/debian ${codename} stable" \
    > /etc/apt/sources.list.d/docker.list
  apt-get update -q
  apt-get install -yq docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
fi

echo '{ "log-driver": "json-file", "log-opts": { "max-size": "20m", "max-file": "5" }, "live-restore": true }' | jq . > /etc/docker/daemon.json
systemctl enable docker
systemctl restart docker
ok "Docker $(docker --version | cut -d' ' -f3 | tr -d ,) draait"

titel "Gebruiker 'deploy' en mappen"
id deploy >/dev/null 2>&1 || useradd --create-home --shell /bin/bash deploy
usermod -aG docker deploy
install -d -o deploy -g deploy -m 750 /opt/werfboek /opt/werfboek/releases /opt/werfboek/backups /opt/werfboek/state
ok "/opt/werfboek klaar (eigenaar: deploy)"

titel "Firewall"
ufw --force reset >/dev/null
ufw default deny incoming
ufw default allow outgoing
ufw allow from "$THUISNET" to any port 22 proto tcp comment 'SSH thuisnetwerk'
ufw allow in on tailscale0 comment 'Tailscale' >/dev/null 2>&1 || true
ufw --force enable
warn "Let op: Docker kan poorten openen buiten ufw om. Publiceer in compose daarom alleen op 127.0.0.1 of op het interne netwerk."
ok "ufw actief"

titel "Nachtelijke back-up (cron)"
echo "15 2 * * * /opt/werfboek/scripts/backup.sh --offsite >> /opt/werfboek/backups/backup.log 2>&1" | crontab -u deploy -
ok "Elke nacht om 02:15 een back-up (na de eerste uitrol staan de scripts in /opt/werfboek/scripts)"

titel "fail2ban"
systemctl enable --now fail2ban
ok "fail2ban beschermt SSH"

if [[ "$TAILSCALE" == "1" ]] && ! command -v tailscale >/dev/null; then
  titel "Tailscale (beheer van buitenaf en uitrol vanuit GitHub Actions)"
  curl -fsSL https://tailscale.com/install.sh | sh
  warn "Voer nog uit: sudo tailscale up --ssh --advertise-tags=tag:werfboek   (en log in via de link)"
fi

titel "Klaar"
ok "VM ingericht als '$ROL'."
echo "Volgende stap: /opt/werfboek/.env invullen (zie deploy/env/server.env.example)"
