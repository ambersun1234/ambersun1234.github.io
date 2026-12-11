---
title: 虛擬化技術 - 你的第一個虛擬機肯定是要用 KVM 的吧
date: 2026-12-11
categories: [virtualization]
description: 本文先解析 Type 1/Type 2 Hypervisor 與 Linux KVM 運作原理，透過 perf 觀察運算型與 I/O 型負載的 VM Exit 行為，並完整示範以 QEMU 搭配 cloud-localds 啟動 Ubuntu Cloud Image
tags: [vm, virtual machine, virtual box, container, hypervisor, virtual machine monitor, vmm, type 1 hypervisor, type 2 hypervisor, kvm, kernel-based virtual machine, linux process, character device, ioctl, libvirt, qemu, perf, cpu bound, io bound, ]
math: true
---

# Virtual Machine
講到虛擬機，一般開發者已經使用過類似的東西了，比如說 [VirtualBox](https://www.virtualbox.org/)\
沒用過的也應該用過更輕量，但不屬於虛擬機的東西 如 Container

## Hypervisor
虛擬機通常是需要更高層級的硬體隔離，獨立的 OS, CPU, Memory 以及 I/O 等等\
所以你需要一個軟體去負責建立、控制與管理這些不同的虛擬機

`Hypervisor` 這項底層技術是實現虛擬化，或者說硬體與軟體背後的分離技術\
而 Hypervisor 通常分為兩種類型 [Type 1](#type-1) 與 [Type 2](#type-2)

> 分離技術是啥意思？ 比如說你要把 CPU 切出來給不同 Guest OS 用

### Type of Hypervisor

![](https://miro.medium.com/v2/resize:fit:1400/0*r7b1FbiZM3bdTZDf.png)
>ref: [Understanding Hypervisors: Exploring Type-1 vs Type-2 and Full vs Para Virtualization](https://medium.com/@ravipatel.it/understanding-hypervisors-exploring-type-1-vs-type-2-and-full-vs-para-virtualization-71b4dad9abd9)

以效能來說 [Type 1](#type-1) 會比較好，因為 [Hypervisor](#hypervisor) 可以直接存取硬體，而不需要經過 Host OS，[Hypervisor](#hypervisor) 本身就是輕量級 OS\
[Type 2](#type-2) 因為需要將存取硬體的請求轉給 Host OS 再往下傳，所以效能稍微比較低

#### Type 1
`Type 1` 指的是 [Hypervisor](#hypervisor) 直接跑在 **實體硬體** 上面，[Hypervisor](#hypervisor) 則作為輕量型作業系統

#### Type 2
`Type 2` 指的是 [Hypervisor](#hypervisor) 跑在 **Host OS** 上面，你用過的 [VirtualBox](https://www.virtualbox.org/) 就是這種


# Kernel-based Virtual Machine(KVM)
![](https://d1.awsstatic.com/xen-kvm(1).1d05f32a1acafb6d1e20094b327c823666f599fa.png)
> ref: [什麼是 KVM (Kernel 型虛擬機器)？](https://aws.amazon.com/tw/what-is/kvm/)

講了這麼多，啥是 [KVM](#kernel-based-virtual-machinekvm)?\
它是 Linux Kernel 裡面內建的一套軟體，可以把 Linux Kernel 變成 [Type 1](#type-1) [Hypervisor](#hypervisor)\
然後就可以跑多個隔離起來的 VM

> 網路上對於 `KVM` 是 Type 1 還是 2 有滿多討論的，本文以 Type 1 為主

使用 `KVM` 跑起來的 VM 本質上也還是 Linux Process

> Using kvm, one can create and run multiple virtual machines. These virtual machines appear as normal Linux processes and integrate seamlessly with the rest of the system.\
> ref: [kvm: the Linux Virtual Machine Monitor](https://www.kernel.org/doc/ols/2007/ols2007v1-pages-225-230.pdf)

`KVM` 本身是以 character device 的方式 expose 給 user space\
然後你是用 [ioctl](https://man7.org/linux/man-pages/man2/ioctl.2.html) 這個 system call 去操作

```shell
$ ls -al /dev/kvm
crw-rw----+ 1 root kvm 10, 232 十一 23 10:23 /dev/kvm
```

> character device 是以位元組或串流的方式依序讀寫，你可以看到前面是 `c`

`KVM` 提供了若干功能
+ 建立新的 VM
+ 幫 VM Allocate Memory
+ 讀寫 vCPU
+ 注入中斷到 vCPU
+ 執行 vCPU

## Boot
我們已經知道 [KVM](#kernel-based-virtual-machinekvm) 是一個軟體，可以建立新的 VM 等等的操作\
可是這樣就能開機了嗎 不行

你看嘛 `KVM` 頂多只能去弄 vCPU 跟 Memory\
距離可以開機還遠阿，他沒有 BIOS、沒有網卡、沒有硬碟，啥都沒有\
開是開的起來，可是他就不會動 嗎？

他能做一些很簡單的東西，你可以看看我們在 [Run KVM Alone](#run-kvm-alone) 實驗的結果\
事實證明他還是能跑一些東西的，但你要說他是個完整的 VM 我覺得還差得遠了

# Experiment
我其實還是覺得有點抽象，乾脆來做個實驗證明所學吧

## Prerequisite
```shell
$ sudo apt install -y libvirt-daemon-system libvirt-clients bridge-utils virtinst cloud-image-utils
$ sudo usermod -aG libvirt,kvm $USER
$ newgrp libvirt
```

```shell
$ uname -a
Linux station 7.0.0-48-generic #48-Ubuntu SMP PREEMPT_DYNAMIC Wed Dec  2 13:12:37 UTC 2026 x86_64 GNU/Linux

$ gcc --version
gcc (Ubuntu 15.2.0-16ubuntu1) 15.2.0
Copyright (C) 2025 Free Software Foundation, Inc.
This is free software; see the source for copying conditions.  There is NO
warranty; not even for MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.
```

## Run KVM Alone

|||
|:--:|:--:|
|[CPU Bound](#cpu-bound)|![](/assets/img/posts/kvm1.png)|
|[I/O Bound](#io-bound)|![](/assets/img/posts/kvm2.png)|

針對兩種不同種類的程式，我們透過 [perf](https://man7.org/linux/man-pages/man1/perf.1.html) 這個工具去做效能分析\
那主要我想要看的是，[KVM](#kernel-based-virtual-machinekvm) 針對不同種類的程式 效能上有什麼差異

監聽的 event 有這幾個
+ `kvm_entry` 以及 `kvm_exit`: 從 Guest 到 Host 或是從 Host 到 Guest 的次數
+ `kvm_pio`: 存取 I/O port 
+ `kvm_mmio`: 存取非一般 RAM 的位址空間
+ `kvm_userspace_exit`: 需要給 userspace 處理的
+ `kvm_emulate_insn`: 軟體模擬指令

從我們兩次的實驗程式碼你可以看到巨大的差別是\
[CPU Bound](#cpu-bound) 的測試程式造成的 `kvm_entry` 以及 `kvm_exit` 是比較少的\
而且大多數時間都是在 user 那邊

而 [I/O Bound](#io-bound) 因為一直觸發 VM Exit\
所以可以看到數值大幅度的增加，且 `kvm_userspace_exit` 的數量也同步暴漲\
我們可以證明說，VM 在執行不同種類的程式下，效能是有非常大的差別

### CPU Bound
```c
#include <fcntl.h>
#include <linux/kvm.h>
#include <stdint.h>
#include <stdio.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <unistd.h>

static const uint8_t code[] = {
    0xb9, 0x00, 0x00, 0x00, 0x20, // mov ecx, 0x20000000
    0x31, 0xc0,                   // xor eax, eax
    0x01, 0xc8,                   // add eax, ecx   (loop)
    0xe2, 0xfc,                   // loop -4
    0xa3, 0x00, 0x00, 0x40, 0x00, // mov [0x400000], eax
    0xe6, 0x80,                   // out 0x80, al
    0xf4                          // hlt
};

int main(void) {
    // 建立 VM
    int kvm = open("/dev/kvm", O_RDWR);
    int vm = ioctl(kvm, KVM_CREATE_VM, 0);

    // 配置 4MB 的記憶體
    size_t sz = 4 << 20;
    uint8_t *mem = mmap(NULL, sz, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    struct kvm_userspace_memory_region reg = {
        .slot = 0, .guest_phys_addr = 0, .memory_size = sz, .userspace_addr = (uintptr_t)mem
    };
    ioctl(vm, KVM_SET_USER_MEMORY_REGION, &reg);

    // 
    uint32_t *pd = (uint32_t *)(mem + 0x1000);
    pd[0] = 0x00000083u;

    // 把程式碼塞進去記憶體
    for (size_t i = 0; i < sizeof(code); i++) mem[0x10000 + i] = code[i];

    // 建立 vCPU 配置系統暫存器
    int vcpu = ioctl(vm, KVM_CREATE_VCPU, 0);
    size_t run_sz = ioctl(kvm, KVM_GET_VCPU_MMAP_SIZE, 0);
    struct kvm_run *run = mmap(NULL, run_sz, PROT_READ | PROT_WRITE, MAP_SHARED, vcpu, 0);

    struct kvm_sregs sregs;
    ioctl(vcpu, KVM_GET_SREGS, &sregs);
    sregs.cr3 = 0x1000;
    sregs.cr4 |= (1u << 4);
    sregs.cr0 |= (1u << 0) | (1u << 31);
    sregs.cs.base = 0;
    sregs.cs.limit = 0xffffffff;
    sregs.cs.selector = 0x8;
    sregs.cs.type = 0xb;
    sregs.cs.present = 1;
    sregs.cs.db = 1;
    sregs.cs.g = 1;
    ioctl(vcpu, KVM_SET_SREGS, &sregs);

    struct kvm_regs regs = { .rip = 0x10000, .rflags = 0x2 };
    ioctl(vcpu, KVM_SET_REGS, &regs);

    // 主執行迴圈
    for (;;) {
        ioctl(vcpu, KVM_RUN, 0);
        if (run->exit_reason == KVM_EXIT_IO && run->io.port == 0x80) {
            uint8_t val = *((uint8_t *)run + run->io.data_offset);
            printf("IO port 0x80: 0x%02x\n", val);
        } else if (run->exit_reason == KVM_EXIT_HLT) {
            printf("VM halted.\n");
            break;
        }
    }

    munmap(run, run_sz);
    munmap(mem, sz);
    close(vcpu); close(vm); close(kvm);
    return 0;
}
```

整段 C 語言的程式碼 main function 其實都是在設定虛擬機的狀態\
真正在虛擬機裡面執行的程式碼只有以下這段

```c
static const uint8_t code[] = {
    0xb9, 0x00, 0x00, 0x00, 0x20, // mov ecx, 0x20000000
    0x31, 0xc0,                   // xor eax, eax
    0x01, 0xc8,                   // add eax, ecx   (loop)
    0xe2, 0xfc,                   // loop -4
    0xa3, 0x00, 0x00, 0x40, 0x00, // mov [0x400000], eax
    0xe6, 0x80,                   // out 0x80, al
    0xf4                          // hlt
};
```

那他做的事情其實就是簡易的算術，具體來說是
```c
ecx = 0x20000000
eax = 0
while ecx > 0:
    eax += ecx
    ecx -= 1
[0x400000] = eax
write to I/O port 0x80
hlt
```

前面很好理解，就是一直加總，直到 ecx 歸 0\
跳出迴圈之後，把 eax 的數值寫回去 `0x400000` 這個記憶體位址裡面\
然後利用寫進去 I/O port 去通知 Host 觸發一次 VM Exit\
到最後 `hlt` 就是中止虛擬機(`run->exit_reason == KVM_EXIT_HLT`)

我們來 profiling 一下，看看 KVM 各個 event 的狀態
```shell
$ gcc kvm-cpu-bound.c
$ sudo perf stat --timeout 50000 -e 'kvm:kvm_exit,kvm:kvm_pio,kvm:kvm_mmio,kvm:kvm_userspace_exit,kvm:kvm_emulate_insn,kvm:kvm_entry' ./a.out
```
![](/assets/img/posts/kvm1.png)

### I/O Bound
```c
#include <fcntl.h>
#include <linux/kvm.h>
#include <stdint.h>
#include <stdio.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <unistd.h>

static const uint8_t code[] = {
    0xb9, 0xa0, 0x86, 0x01, 0x00, // mov ecx, 100000
    0xba, 0x80, 0x00, 0x00, 0x00, // mov dx, 0x80
    0xb0, 0x41,                   // mov al, 'A'       (loop start)
    0xee,                         // out dx, al
    0xe2, 0xfc,                   // loop -4           (跳回 mov al, 'A')
    0xf4                          // hlt
};

int main(void) {
    int kvm = open("/dev/kvm", O_RDWR);
    int vm = ioctl(kvm, KVM_CREATE_VM, 0);

    size_t sz = 4 << 20;
    uint8_t *mem = mmap(NULL, sz, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    struct kvm_userspace_memory_region reg = {
        .slot = 0, .guest_phys_addr = 0, .memory_size = sz, .userspace_addr = (uintptr_t)mem
    };
    ioctl(vm, KVM_SET_USER_MEMORY_REGION, &reg);

    uint32_t *pd = (uint32_t *)(mem + 0x1000);
    pd[0] = 0x00000083u;

    for (size_t i = 0; i < sizeof(code); i++) mem[0x10000 + i] = code[i];

    int vcpu = ioctl(vm, KVM_CREATE_VCPU, 0);
    size_t run_sz = ioctl(kvm, KVM_GET_VCPU_MMAP_SIZE, 0);
    struct kvm_run *run = mmap(NULL, run_sz, PROT_READ | PROT_WRITE, MAP_SHARED, vcpu, 0);

    struct kvm_sregs sregs;
    ioctl(vcpu, KVM_GET_SREGS, &sregs);
    sregs.cr3 = 0x1000;
    sregs.cr4 |= (1u << 4);
    sregs.cr0 |= (1u << 0) | (1u << 31);
    sregs.cs.base = 0;
    sregs.cs.limit = 0xffffffff;
    sregs.cs.selector = 0x8;
    sregs.cs.type = 0xb;
    sregs.cs.present = 1;
    sregs.cs.db = 1;
    sregs.cs.g = 1;
    ioctl(vcpu, KVM_SET_SREGS, &sregs);

    struct kvm_regs regs = { .rip = 0x10000, .rflags = 0x2 };
    ioctl(vcpu, KVM_SET_REGS, &regs);

    uint64_t io_count = 0;
    for (;;) {
        ioctl(vcpu, KVM_RUN, 0);
        if (run->exit_reason == KVM_EXIT_IO && run->io.port == 0x80) {
            io_count++;
        } else if (run->exit_reason == KVM_EXIT_HLT) {
            printf("Done. Total IO exits on port 0x80: %llu\n", (unsigned long long)io_count);
            break;
        } else {
            printf("exit_reason: %u\n", run->exit_reason);
            break;
        }
    }

    munmap(run, run_sz);
    munmap(mem, sz);
    close(vcpu); close(vm); close(kvm);
    return 0;
}
```

這邊其實東西也是類似的，我們一樣去看 code 就可以
```c
static const uint8_t code[] = {
    0xb9, 0xa0, 0x86, 0x01, 0x00, // mov ecx, 100000
    0xba, 0x80, 0x00, 0x00, 0x00, // mov dx, 0x80
    0xb0, 0x41,                   // mov al, 'A'       (loop start)
    0xee,                         // out dx, al
    0xe2, 0xfc,                   // loop -4           (跳回 mov al, 'A')
    0xf4                          // hlt
};
```

這邊一樣是一個迴圈，不同的是在迴圈裡面他是瘋狂的在寫 I/O port 80\
所以會觸發一大堆 `VM Exit`

我們再來 profiling 一下，看看 KVM 各個 event 的狀態
```shell
$ gcc kvm-io-bound.c
$ sudo perf stat --timeout 50000 -e 'kvm:kvm_exit,kvm:kvm_pio,kvm:kvm_mmio,kvm:kvm_userspace_exit,kvm:kvm_emulate_insn,kvm:kvm_entry' ./a.out
```
![](/assets/img/posts/kvm2.png)

## Run KVM with QEMU
那當然你不太可能自己寫組語去操作 VM 嘛\
所以實務上是會配合 [QEMU](../../virtualization/virtualization-emulation#qemu)

先確定你的機器支援硬體虛擬化
```shell
$ grep -Eoc '(vmx|svm)' /proc/cpuinfo
12
$ ls -l /dev/kvm
crw-rw----+ 1 root kvm 10, 232 Dec 11 20:06 /dev/kvm
```

第一個指令出來的 > 0 就行，第二個指令有寫入權限就行

### Download Cloud Image
```shell
$ mkdir -p ~/kvm-lab && cd ~/kvm-lab
$ wget https://cloud-images.ubuntu.com/noble/current/noble-server-cloudimg-amd64.img
$ qemu-img check noble-server-cloudimg-amd64.img                                    
No errors were found on the image.
28663/57344 = 49.98% allocated, 98.06% fragmented, 97.59% compressed clusters
Image end offset: 621346816
```

> 記得要去檢查 img，不然如果有錯誤，他會開不了機報錯

### Settings
```shell
$ cat <<'EOF' > user-data
#cloud-config
hostname: kvm-demo
manage_etc_hosts: true
users:
  - name: ubuntu
    sudo: ALL=(ALL) NOPASSWD:ALL
    groups: users, admin
    shell: /bin/bash
    lock_passwd: false
    plain_text_passwd: "ubuntu"
ssh_pwauth: true
EOF
$ touch meta-data
$ cloud-localds seed.iso user-data meta-data
```

### Boot
```shell
$ qemu-system-x86_64 \
  -enable-kvm \
  -name ubuntu-kvm \
  -m 7000 \
  -smp 2 \
  -cpu host \
  -drive file=noble-server-cloudimg-amd64.img,if=virtio,format=qcow2 \
  -drive file=seed.iso,media=cdrom,readonly=on \
  -net nic,model=virtio \
  -net user,hostfwd=tcp::2222-:22 \
  -nographic
```

這樣就能夠成功開機了
![](/assets/img/posts/kvm-qemu1.png)

然後你按一個 enter 就會要你登入，credential 是我們在 [Settings](#settings) 那邊寫的\
帳號密碼是 `ubuntu/ubuntu`\
接下來就進去系統了

看一下 htop 的結果可以看到\
確實是我們開的規格，也就是 *2 vCPU* 以及 *7G Memory*

![](/assets/img/posts/kvm-qemu2.png)

# References
+ [什麼是 KVM (Kernel 型虛擬機器)？](https://aws.amazon.com/tw/what-is/kvm/)
+ [KVM: Linux 虛擬化基礎建設](https://hackmd.io/@sysprog/linux-kvm)
+ [什麼是 Hypervisor？](https://aws.amazon.com/tw/what-is/hypervisor/)
+ [What is KVM?](https://www.redhat.com/en/topics/virtualization/what-is-KVM)
+ [Kernel-based Virtual Machine](https://www.ibm.com/docs/en/license-metric-tool/9.2.0?topic=connections-kernel-based-virtual-machine)
+ [KVM hypervisor: a beginners’ guide](https://ubuntu.com/blog/kvm-hyphervisor)
+ [kvm: the Linux Virtual Machine Monitor](https://www.kernel.org/doc/ols/2007/ols2007v1-pages-225-230.pdf)
