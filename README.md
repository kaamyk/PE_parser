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
> Read minimal example to understand each file, its role and structure.  
Sources : 
- https://nakryiko.com/posts/libbpf-bootstrap/
- https://github.com/libbpf/libbpf-bootstrap/tree/master/examples/c/minimal.c  
- https://github.com/libbpf/libbpf-bootstrap/tree/master/examples/c/minimal.bpf.c  
- The .skel.h generated [here](#Comp_-_Generate_the_executable_&_run)

### File - The file types
Sources:
- [Skeleton object](https://libbpf.readthedocs.io/en/latest/libbpf_overview.html#bpf-object-skeleton-file)
- [Objects naming convention](https://libbpf.readthedocs.io/en/latest/libbpf_naming_convention.html#objects)
- [Man bpf_helpers](https://man7.org/linux/man-pages/man7/bpf-helpers.7.html)
- [eBPF doc : helper functions](https://docs.ebpf.io/linux/) (See 'Helper functions' section)

#### File - Skeleton file
This is a generated file ([here](#Comp_-_Generate_the_executable)).   
It includes 3 libraries : **errno**, **stdlib** and **libbpf**.  
Multiple functions are declared and defined. Let's take **static void minimal_bpf__destroy()** as example.  
```c
	static void
	minimal_bpf__destroy(struct minimal_bpf *obj) // <object_name>__<libbpf_function>
	{
		if (!obj)
			return;
		if (obj->skeleton)
			bpf_object__destroy_skeleton(obj->skeleton); // function from bpf/libbpf.h
		free(obj);
	}
```
The skeleton generated defines multiple functions for the specified object.  

#### File - C file
 This file is the user space code. It is the program calling the bpf functions from our skeleton.  
 **\*__open()** load the program and let the verifier check it.  
 **\*__attach()** 

#### File - BPF.C file
This file contains the kernel space code. It contains the bpf functions.  
In this file the bph_helpers library is included.  
These function are used to interact with the system.

## 5. File that do something
> Analyse a file that catches syscalls.
Sources:
- https://nakryiko.com/posts/libbpf-bootstrap/
- [ksyscall.c](https://github.com/libbpf/libbpf-bootstrap/tree/master/examples/c/ksyscall.c)
- [ksyscall.bpf.c](https://github.com/libbpf/libbpf-bootstrap/tree/master/examples/c/ksyscall.bpf.c)  
- [SEC macro](https://docs.ebpf.io/ebpf-library/libbpf/ebpf/SEC/)
- [KProbes](https://docs.kernel.org/trace/kprobes.html)
