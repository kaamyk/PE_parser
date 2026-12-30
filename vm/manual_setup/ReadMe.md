## 1. The virtual machine
> Create / setup our project's host  
Source:
*I used AI to guide me trough this part*

### The packages
```sh
# Is virtualization supported by CPU
egrep -c '(vmx|svm)' /proc/cpuinfo

# Install packages
sudo apt update
sudo apt install qemu-system-x86 libvirt-daemon-system \
libvirt-clients virt-manager virtinst cpu-checker virt-viewer

# Add the user to groups
sudo adduser "$USER" libvirt
sudo adduser "$USER" kvm

# Then delog / relog to the user session

# Check installation
kvm-ok                  # expected : KVM acceleration can be used
virsh list --all        # expected : empty, no error
sudo virsh net-list --all    # expected : default network active. sudo needed for network

# If network inactive
sudo virsh net-start default
sudo virsh net-autostart default
```

### Create the VM
#### VM - Create the storage pool (optional)
```sh
# Make sure virsh command talks to the right libvrt instance
# Export value we will need later
export LIBVIRT_DEFAULT_URI=qemu:///system
# Define location to put the futur images directory
export IMAGEDIRLOC=/path/location
export POOLNAME=thepoolname
virsh pool-define-as $POOLNAME dir --target "$LOCATION/libvirt-images"
# Create the directory
sudo virsh pool-build $POOLNAME
sudo virsh pool-start $POOLNAME
sudo virsh pool-autostart $POOLNAME
# Check the available space
# The size shown is not allocated, it is just usable for futur machines
virsh pool-info $POOLNAME
```
#### VM - Network
Check if network started:
```sh
sudo virsh -c qemu:///system net-list --all
```
Start the network:
```sh
sudo virsh -c qemu:///system net-start default
```
Set autostart:
```sh
sudo virsh -c qemu:///system net-autostart default
```
Now check again.  

#### VM - Permissions
Check if the kernel handles ACL:
```sh
grep ACL /boot/config-$(uname -r)
```
If ACL specified the 'ls -l' output has a '+':
```sh
ls -l file
```
Check the rights of each node in the path:
```sh
# Each dir needs 'x' bit for "others"
namei -l "$IMAGEDIRLOC/libvirt-images"
# getacl prints the permisions:
getfacl $IMAGEDIRLOC
```

Give the ACL permissions:
```sh
# Host Debian / Ubuntu
sudo setfacl -m u:libvirt-qemu:x $IMAGEDIRLOC
# Host Fedora
sudo setfacl -m u:qemu:x $IMAGEDIRLOC
```

#### VM - Console view
> Opens the GUI of the VM.  
```sh
sudo apt install virt-viewer
```

### OS Installation
> Install Fedora in the VM  

#### OS - Fedora installation
Get the latest stable Fedora.  
At this date, this is **Fedora Workstation 44**.  
```sh
# Define your vm disk location
export VMLOC=$IMAGEDIRLOC/libvirt-images/
# Define you VM name
VMNAME=defaultname
# Define where to download iso file (Tips: download in the pool dir so the hyervisor as rights)
ISOLOC=/your/download/location
# Download Fedora 44 iso
wget -P $ISOLOC https://download.fedoraproject.org/pub/fedora/linux/releases/44/Workstation/x86_64/iso/Fedora-Workstation-Live-44-1.7.x86_64.iso
cd $VMLOC
# Insert the virtual cdrom
sudo virt-install --connect qemu:///system --name $VMNAME \
  --memory 6144 --vcpus 4 --disk pool=$POOLNAME,size=40,format=qcow2 \
  --cdrom $ISOLOC/Fedora-Workstation-Live-44-1.7.x86_64.iso \
  --os-variant fedora-unknown --network network=default
```
In the launched VM, follow the instruction to fully install the OS on the virtual disk.  

#### OS - Check the installation
Stop the VM:
```sh
virsh -c qemu:///system shutdown fedora-ebf
```
Check that the ISO is no longer attached:
```sh
# from host
virsh -c qemu :///system domblklist fedora-ebpf
# if not
virsh -c qemu:///system change-media fedora-ebpf sda --eject --config

# Start the VM
virsh -c qemu:///system start fedora-ebf
# in VM
# Update & update SSH
sudo dnf upgrade --refresh -y
sudo reboot
```
After the reboot:
```sh 
uname -r                  # Note the kernel version
sudo systemctl enable --now sshd
systemctl is-active sshd  # expected: active
ip -4 addr show           # Note the IP address
```

#### OS - Connect trough ssh
From the host:
```sh
virsh -c qemu:///system domifaddr fedora-ebpf
ssh <vm_user>@<IP_ADDR>
```

### Save the setup.
The VM is setup, let's save it in case of further crash.
```sh
virsh -c qemu:///system snapshot-create-as fedora-ebpf --name base-updated
virsh -c qemu:///system snapshot-list fedora-ebpf
virsh -c qemu:///system start fedora-ebpf
```