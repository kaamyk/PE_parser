#!/bin/bash
# Runs as root inside the Fedora VM (sent by vmsetup.sh over SSH)
set -e

uname -r                  # Note the kernel version

# Required
dnf install -y clang llvm libbpf-devel bpftool kernel-devel-$(uname -r) \
elfutils-libelf-devel zlib-devel \
gcc make git pkgconf-pkg-config \
clang-tools-extra
# Optional
dnf install -y strace jq tmux nmap-ncat perf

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

# Generate the 
bpftool btf dump file /sys/kernel/btf/vmlinux format c > vmlinux.h
