# PE_parser

> Home-made mini EDR eBPF project.  

## 1. The virtual machine
> Create / setup our project's host  
Source:
*I used AI to guide me trough this part*

### Tools and vocabulary :
**QEMU** (https://www.qemu.org/) as emulator :  
It is a generic and open source machine emulator and virtualizer.
It works with Kernel-based Virtual Machine (KVM) it can run instruction directly in the virtual machine's CPU.  
  
**Fedora** (https://fedoraproject.org) as VM's OS :  
Fedora is a Linux distribution focused on the the latest open-source technologies while being stable.  
It has a BPF Type Format (BTF) by default.  

**BTF** : 
BTF describes the the data types, functions and eBPF's and kernel's structures.

**ACL** :
*Definition to do*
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

## 2. The development environment
> Prepare our vm to run our project.

### Dev Env - Install the packages
In this project we choose to go for *libbpf*.  
It is recognized as "one of the most famous, if not the most famous" framework.  
Unlike *eunomia* it do not abstract the user space.  
(Source : https://repositorium.uminho.pt/server/api/core/bitstreams/db771b25-8f30-465a-8dda-707e6c2dde01/content#section.3.1)  
```sh
# Required
sudo dnf install -y clang llvm libbpf-devel bpftool kernel-devel-$(uname -r) \
elfutils-libelf-devel zlib-devel \
gcc make git pkgconf-pkg-config \
clang-tools-extra
# Optional 
sudo dnf install -y strace jq tmux nmap-ncat perf


# Verify the installation
# must match the output of uname -r
rpm -q kernel-devel
# must exist: it is the BTF info CO-RE relies on
ls -l /sys/kernel/btf/vmlinux
clang --version
# expected: bpf, bpfel, bpfeb
clang --print-targets | grep -i bpf
# should mention libbpf and the features
bpftool version
# libbpf version
pkg-config --modversion libbpf
```

### Dev Env - Generate vmlinux header file
> source : https://libbpf.readthedocs.io/en/latest/libbpf_overview.html#bpf-co-re-compile-once-run-everywhere  
```sh
bpftool btf dump file /sys/kernel/btf/vmlinux format c > vmlinux.h
```

## 3. The Compilation
> Steps to compile and run a minimal program.  
Source:
- https://kernel-internals.org/bpf/libbpf/#generate-the-skeleton

### Comp - Create the Skeleton 
Sources : 
- https://libbpf.readthedocs.io/en/latest/libbpf_overview.html#bpf-object-skeleton-file
- https://kernel-internals.org/bpf/libbpf/
### Comp - Get a minimal program
Source : https://github.com/libbpf/libbpf-bootstrap/tree/master/examples/c/minimal.c  
This example is well commented, it gives the logic and the function associated to each action.

### Comp - Generate the skeleton
Sources:
```sh
clang -target bpf -O2 -g -I/user/include/bpf -c minimal.bpf.c -o minimal.bpf.o
bpftool gen skeleton minimal.bpf.o > minimal.skel.h
```
### Comp - Generate the executable & run
```sh
gcc -o minimal minimal.c -lbpf -lelf -lz
# Run the program
sudo ./minimal
# In another terminal: traces bpf triggers
sudo cat /sys/kernel/debug/tracing/trace_pipe
```

## 4. Basic file structure and roles
> Read minimal example to understand each file and its role.  
Sources : 
- https://nakryiko.com/posts/libbpf-bootstrap/
- https://github.com/libbpf/libbpf-bootstrap/tree/master/examples/c/minimal.c  
- https://github.com/libbpf/libbpf-bootstrap/tree/master/examples/c/minimal.bpf.c  
- The .skel.h generated [here](#Comp_-_Generate_the_executable_&_run)

### The file types
Both files are C type. The ".bpf.c" file is a C restricted code, it defines the kernel space code.
