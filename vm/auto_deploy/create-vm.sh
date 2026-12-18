#!/bin/bash
# Create and launch the Fedora eBPF VM. No root needed.
# - QEMU/KVM through libvirt in user mode (qemu:///session)
# - Fedora Cloud image + cloud-init: no installer, no screen
# - Network through passt: SSH on 127.0.0.1:$SSH_PORT
# Run it again later: it just starts the existing VM.
#
# Every setting can be changed from the command line, e.g.:
#   VMNAME=test SSH_PORT=2223 ./create-vm.sh
set -euo pipefail

# ---- Settings ----
VMNAME=${VMNAME:-fedora-ebpf}            # libvirt name of the VM
VM_USER=${VM_USER:-$USER}                # user created in the VM
VMDIR=${VMDIR:-/goinfre/$USER/ebpf}      # where the VM files live
SSH_PORT=${SSH_PORT:-2222}               # 127.0.0.1:SSH_PORT -> VM port 22
MEMORY=${MEMORY:-4096}                   # MiB
VCPUS=${VCPUS:-4}
DISK_SIZE=${DISK_SIZE:-30G}              # grows on demand, not allocated

FEDORA_VER=44
FEDORA_REL=1.7
BASE=Fedora-Cloud-Base-Generic-$FEDORA_VER-$FEDORA_REL.x86_64.qcow2
SUMS=Fedora-Cloud-$FEDORA_VER-$FEDORA_REL-x86_64-CHECKSUM
URL=https://download.fedoraproject.org/pub/fedora/linux/releases/$FEDORA_VER/Cloud/x86_64/images

export LIBVIRT_DEFAULT_URI=qemu:///session   # user mode: no root, no ACL
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
KEY=$VMDIR/id_ed25519
DISK=$VMDIR/$VMNAME.qcow2
SSH=(ssh -i "$KEY" -p "$SSH_PORT" -o ConnectTimeout=5 -o BatchMode=yes
     -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile="$VMDIR/known_hosts"
     "$VM_USER@127.0.0.1")
GH_KEY=${GH_KEY:-$HOME/.ssh/vm_ebpf}     # key registered on GitHub (skipped if missing)
GH_REPO=https://github.com/<USERNAME>/<REPONAME>



log() { echo -e "\e[1;34m==>\e[0m $*"; }
die() { echo -e "\e[1;31mError:\e[0m $*" >&2; exit 1; }

print_access() {
    log "VM '$VMNAME' is running. Connect with:"
    echo "    ssh -i $KEY -p $SSH_PORT -o UserKnownHostsFile=$VMDIR/known_hosts $VM_USER@127.0.0.1"
    echo "    virsh -c qemu:///session console $VMNAME      # serial console, exit: Ctrl+]"
}

wait_ssh() {   # wait up to 10 min for the VM to answer on SSH
    for _ in $(seq 120); do
        # virt-install treats the first boot as an install: a reboot stops the VM
        if [ "$(virsh domstate "$VMNAME")" = "shut off" ]; then
            virsh start "$VMNAME" >/dev/null
        fi
        "${SSH[@]}" true 2>/dev/null && return 0
        sleep 5
    done
    die "no SSH answer from $VMNAME. Check: virsh console $VMNAME"
}

# ---- Checks ----
for cmd in virsh virt-install qemu-img passt curl ssh ssh-keygen sha256sum; do
    command -v "$cmd" >/dev/null || die "'$cmd' not found: install it (or ask an admin)"
done
[ -r /dev/kvm ] && [ -w /dev/kvm ] \
    || die "/dev/kvm not usable by $USER: KVM needs the 'kvm' group or an admin"
[ -f "$SCRIPT_DIR/fedorasetup.sh" ] || die "fedorasetup.sh must be next to this script"

# ---- Defined, but its disk is gone (/goinfre flushed): forget it ----
# libvirt keeps the VM definition in ~/.config/libvirt, which survives the flush
if virsh dominfo "$VMNAME" &>/dev/null; then
    OLD_DISK=$(virsh domblklist "$VMNAME" --inactive | awk '$1 == "vda" {print $2}')
    if [ ! -f "$OLD_DISK" ]; then
        log "Disk of '$VMNAME' is gone ($OLD_DISK): removing the old definition"
        virsh destroy "$VMNAME" &>/dev/null || true      # only if still running
        virsh undefine "$VMNAME" --snapshots-metadata >/dev/null
    fi
fi

# ---- Already created: just start it ----
if virsh dominfo "$VMNAME" &>/dev/null; then
    if [ "$(virsh domstate "$VMNAME")" != "running" ]; then
        log "Starting existing VM '$VMNAME'"
        virsh start "$VMNAME"
    fi
    wait_ssh
    print_access
    exit 0
fi

# ---- Create ----
mkdir -p "$VMDIR"
rm -f "$VMDIR/known_hosts"          # old host key from a previous VM

log "SSH key"
[ -f "$KEY" ] || ssh-keygen -q -t ed25519 -N "" -C "$VMNAME" -f "$KEY"

log "Fedora $FEDORA_VER cloud image (downloaded once)"
if [ ! -f "$VMDIR/$BASE" ]; then
    curl -fL --progress-bar -o "$VMDIR/$BASE.part" "$URL/$BASE"
    curl -fsSL -o "$VMDIR/$SUMS" "$URL/$SUMS"
    (cd "$VMDIR" && mv "$BASE.part" "$BASE" && sha256sum -c --ignore-missing "$SUMS") \
        || { rm -f "$VMDIR/$BASE"; die "checksum failed: image deleted"; }
fi

log "VM disk ($DISK_SIZE max, on top of the cloud image)"
rm -f "$DISK"
qemu-img create -q -f qcow2 -F qcow2 -b "$VMDIR/$BASE" "$DISK" "$DISK_SIZE"

log "cloud-init: user '$VM_USER' with the SSH key and passwordless sudo"
cat > "$VMDIR/user-data" <<EOC
#cloud-config
users:
  - name: $VM_USER
    groups: wheel
    sudo: ALL=(ALL) NOPASSWD:ALL
    ssh_authorized_keys:
      - $(cat "$KEY.pub")
EOC

log "Creating VM '$VMNAME'"
virt-install --name "$VMNAME" --memory "$MEMORY" --vcpus "$VCPUS" \
    --cpu host-passthrough \
    --disk path="$DISK" --import \
    --cloud-init user-data="$VMDIR/user-data" \
    --os-variant fedora-unknown \
    --network passt,portForward=127.0.0.1:$SSH_PORT:22 \
    --graphics none --noautoconsole

log "Waiting for first boot"
wait_ssh
"${SSH[@]}" 'sudo cloud-init status --wait' >/dev/null || true

log "Upgrading Fedora (several minutes)"
"${SSH[@]}" 'sudo dnf upgrade --refresh -y'

log "Rebooting on the new kernel"
"${SSH[@]}" 'sudo systemctl reboot' || true   # SSH is cut by the reboot
sleep 15
wait_ssh

log "Installing the eBPF toolchain"
"${SSH[@]}" 'sudo bash -s' < "$SCRIPT_DIR/fedorasetup.sh"

if [ -f "$GH_KEY" ]; then
    log "GitHub key: $(basename "$GH_KEY")"
    scp -i "$KEY" -P "$SSH_PORT" -o BatchMode=yes \
        -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile="$VMDIR/known_hosts" \
        "$GH_KEY" "$GH_KEY.pub" "$VM_USER@127.0.0.1:.ssh/"
    "${SSH[@]}" "chmod 600 ~/.ssh/$(basename "$GH_KEY")
        printf 'Host github.com\n    IdentityFile ~/.ssh/%s\n' $(basename "$GH_KEY") >> ~/.ssh/config
        chmod 600 ~/.ssh/config
        ssh-keyscan -t ed25519 github.com >> ~/.ssh/known_hosts 2>/dev/null"
    "${SSH[@]}" 'ssh -T git@github.com' || true   # prints "Hi <user>!": exits 1 even on success
fi

log "Snapshot 'base-updated' (shutdown, snapshot, start)"
virsh shutdown "$VMNAME" >/dev/null
for _ in $(seq 60); do
    [ "$(virsh domstate "$VMNAME")" = "shut off" ] && break
    sleep 2
done
virsh snapshot-create-as "$VMNAME" --name base-updated
virsh start "$VMNAME" >/dev/null
wait_ssh


virsh domifaddr $VMNAME

print_access
