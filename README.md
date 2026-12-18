# PE_parser

> Home-made mini EDR eBPF project.  

## 1. Tools and vocabulary :
**QEMU** (https://www.qemu.org/) as emulator :  
It is a generic and open Source(s) machine emulator and virtualizer.
It works with Kernel-based Virtual Machine (KVM) it can run instruction directly in the virtual machine's CPU.  
  
**Fedora** (https://fedoraproject.org) as VM's OS :  
Fedora is a Linux distribution focused on the the latest open-Source(s) technologies while being stable.  
It has a BPF Type Format (BTF) by default.  

**BTF** : 
BTF describes the the data types, functions and eBPF's and kernel's structures.

**ACL** :
*Definition to do*

## 2. The virtual machine
Two deployment possible for this.  
### VM - Auto deployment
All details are in the dedicated [ReadMe.md](./vm/auto_deploy/ReadMe.md) file.
### VM - Manual deployment
The commands and details are in dedicated [ReadMe.md](./vm/manual_setup/ReadMe.md) file.

## 3. The development environment
> Prepare our vm to run our project.

### Dev Env - Install the packages
In this project we choose to go for *libbpf*.  
It is recognized as "one of the most famous, if not the most famous" framework.  
Unlike *eunomia* it do not abstract the user space.  
(Source(s): https://repositorium.uminho.pt/server/api/core/bitstreams/db771b25-8f30-465a-8dda-707e6c2dde01/content#section.3.1)  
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

### DevEnv - Generate vmlinux header file
Source(s):
- https://libbpf.readthedocs.io/en/latest/libbpf_overview.html#bpf-co-re-compile-once-run-everywhere  
```sh
bpftool btf dump file /sys/kernel/btf/vmlinux format c > vmlinux.h
```

## 3. The Compilation
> Steps to compile and run a minimal program.  
Source(s):
- https://kernel-internals.org/bpf/libbpf/#generate-the-skeleton

### Comp - Create the Skeleton 
Source(s): 
- https://libbpf.readthedocs.io/en/latest/libbpf_overview.html#bpf-object-skeleton-file
- https://kernel-internals.org/bpf/libbpf/
### Comp - Get a minimal program
Source(s): https://github.com/libbpf/libbpf-bootstrap/tree/master/examples/c/minimal.c  
This example is well commented, it gives the logic and the function associated to each action.

### Comp - Generate the skeleton
```sh
# If your are not running Fedora 44
# Get you CPU architecture
uname -m 
# Get the corresponding value to put in the -D option of the next command
grep -o 'defined(__TARGET_ARCH_[a-z0-9_]*)' /usr/include/bpf/bpf_tracing.h | sort -u
clang -target bpf -O2 -g -D__TARGET_ARCH_x86 -c [filename].bpf.c -o [filename].bpf.o
bpftool gen skeleton [filename].bpf.o > [filename].skel.h
```
### Comp - Generate the executable & run
```sh
gcc -o [elfname] [filename].c -lbpf -lelf -lz
# Run the program
sudo ./[elfname]
# In another terminal: traces bpf triggers
sudo cat /sys/kernel/debug/tracing/trace_pipe
```

## 4. Basic file structure and roles
> Read minimal example to understand each file and its role.  
Source(s): 
- https://nakryiko.com/posts/libbpf-bootstrap/
- https://github.com/libbpf/libbpf-bootstrap/tree/master/examples/c/minimal.c  
- https://github.com/libbpf/libbpf-bootstrap/tree/master/examples/c/minimal.bpf.c  
- The .skel.h generated [here](#Comp_-_Generate_the_executable_&_run)

### The file types
Both files are C type. The ".bpf.c" file is a C restricted code, it defines the kernel space code.
