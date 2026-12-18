# Werfboek – de VM's op Proxmox (test en prod), als code. Draaien met ./scripts/infra.sh plan|apply
# Debian 13 cloud-image + cloud-init (gebruiker, SSH-sleutel, vast IP). Inrichten daarna met bootstrap.sh.
# State staat lokaal in deze map (terraform.tfstate, niet in Git): maak er een back-up van.

terraform {
  required_version = ">= 1.8"
  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "~> 0.126"
    }
  }
}

variable "proxmox_url" {
  description = "bv. https://192.168.1.10:8006/"
  type        = string
}

variable "proxmox_api_token" {
  description = "bv. root@pam!tofu=xxxxxxxx-xxxx-..."
  type        = string
  sensitive   = true
}

variable "node" {
  type    = string
  default = "pve"
}

variable "storage" {
  type    = string
  default = "local-lvm"
}

variable "bridge" {
  type    = string
  default = "vmbr0"
}

variable "gateway" {
  type    = string
  default = "192.168.1.1"
}

variable "ssh_public_key" {
  description = "Pad naar je publieke SSH-sleutel"
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}

variable "vms" {
  type = map(object({ id = number, cpu = number, ram = number, schijf = number, ip = string }))
  default = {
    werfboek-test = { id = 120, cpu = 2, ram = 4096, schijf = 40, ip = "192.168.1.120/24" }
    werfboek-prod = { id = 130, cpu = 4, ram = 8192, schijf = 100, ip = "192.168.1.130/24" }
  }
}

provider "proxmox" {
  endpoint  = var.proxmox_url
  api_token = var.proxmox_api_token
  insecure  = true # zelfondertekend certificaat van Proxmox

  # Schijven importeren gebeurt via SSH naar de host (sleutel uit je ssh-agent)
  ssh {
    agent    = true
    username = "root"
  }
}

resource "proxmox_download_file" "debian" {
  node_name    = var.node
  datastore_id = "local"
  content_type = "iso"
  file_name    = "debian-13-genericcloud-amd64.img"
  url          = "https://cloud.debian.org/images/cloud/trixie/latest/debian-13-genericcloud-amd64.qcow2"
}

resource "proxmox_virtual_environment_vm" "vm" {
  for_each  = var.vms
  name      = each.key
  vm_id     = each.value.id
  node_name = var.node
  tags      = ["werfboek"] # de nachtelijke Proxmox-back-up selecteert op deze tag
  on_boot   = true

  # qemu-guest-agent komt pas met bootstrap.sh; niet 15 minuten wachten bij de eerste apply
  agent {
    enabled = true
    timeout = "1m"
  }

  cpu {
    cores = each.value.cpu
    type  = "host"
  }

  memory {
    dedicated = each.value.ram
  }

  scsi_hardware = "virtio-scsi-single"

  disk {
    datastore_id = var.storage
    file_id      = proxmox_download_file.debian.id
    interface    = "scsi0"
    size         = each.value.schijf
    discard      = "on"
    iothread     = true
    ssd          = true
  }

  network_device {
    bridge = var.bridge
  }

  serial_device {}

  operating_system {
    type = "l26"
  }

  initialization {
    datastore_id = var.storage
    ip_config {
      ipv4 {
        address = each.value.ip
        gateway = var.gateway
      }
    }
    dns {
      servers = ["1.1.1.1"]
    }
    user_account {
      username = "beheer"
      keys     = [trimspace(file(pathexpand(var.ssh_public_key)))]
    }
  }

  lifecycle {
    # Nieuwere cloud-image of andere sleutel mag een draaiende VM niet vervangen
    ignore_changes = [disk[0].file_id, initialization]
  }
}

output "ips" {
  value = { for k, v in var.vms : k => split("/", v.ip)[0] }
}
