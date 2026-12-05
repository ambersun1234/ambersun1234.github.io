---
title: 虛擬化技術 - Emulation 入門與 QEMU
date: 2026-12-06
categories: [virtualization]
description: 本文會從基礎的 CPU, Memory 以及 I/O 代你了解早期軟體手法演變到如今硬體加速的手段，並且藉由 QEMU 的 TCG 實作學習他們是如何處理效能問題
tags: [virtualization, trap and emulate, scan and patch, binary translation, vmx root operation, vmx non-root operation, vm entry, vm exit, cpu virtualization, memory virtualization, virtual address, physical address, shadow page table, hypervisor, context switch, extended page table, io virtualization, full virtualization, paravirtualization, device passthrough, platform device emulation, virtio, vm live migration, pci hotplug, virtio_ring, virtqueue, ring buffer, descriptor array, available ring, used ring, probe, qemu, system emulation, user mode emulation, virtualizer, virtual machine monitor, vmm, tcg, tiny code generator, compiler, intermediate representation, basic block, translation block]
math: true
---

# CPU Virtualization
虛擬機可以去設定說你要幾顆 vCPU(舉例來說給 *2 vCPU*), 對於虛擬機來說這 2 顆 vCPU 就是完整的他的\
它愛怎麼用是他的事情，但實際上不是，虛擬機以為的權限不等於實體機的最高權限

不過要注意到的是，不是每一種 CPU 指令都是可以隨便用的\
有些指令是只有最高權限的人才能做，給一個虛擬機執行這種指令是很危險的\
以前還沒有 [硬體輔助虛擬化](#hardware-way) 的時候，透過 [軟體的方式](#software-way) 也可以做到

## Software Way
+ 用 `Trap & Emulate`, 當你執行到特權指令的時候進行攔截，避免你幹一些奇怪的事情
    + 某些非特權指令還是會幹奇怪的事情而且你抓不到
+ 用 `Scan & Patch`, 把非特權指令組成的奇怪指令 **改寫** 讓它變成會被抓到的指令
    + 本質上還是模擬(跑過你才知道這段是奇怪指令)，所以會有性能損失
    + 有些還是會抓不到
+ 用 `Binary Translation`，把整段 **翻譯** 成新的等價的指令
    + 翻譯好的結果可以 cache 起來，但翻譯還是有成本所以也會有性能損失

> `Scan & Patch` 與 `Binary Translation` 很像，前者是針對有問題的指令進行改寫修補，後者是整段翻譯成等價指令

## Hardware Way
另一種就是很快的方式，我直接從硬體層面下手

> 這邊以 Intel CPU 舉例，不過 AMD CPU 一樣是用相同的概念

CPU 的運行模式把它切分成所謂的 `VMX Root Operation` 以及 `VMX Non-Root Operation`\
這兩種運行模式分別代表高權限與受限權限

+ `VMX Root Operation` 可以理解為最高權限，你可以存取任何資源，就是 Hypervisor 的工作模式
+ `VMX Non-Root Operation` 就是 VM 的工作模式，這種模式下，你能存取的東西就是有限的

### VM Exit / VM Entry
那如果你在 VM 裡面真的需要去存取一些敏感資源怎麼辦\
guest 不知道自己是 guest，也就是它以為他在最高權限模式下執行

因為我們現在用硬體了，所以當你在 `VMX Non-Root Operation` 底下訪問敏感資源\
這樣會直接導致 ***退出***，退出到 `VMX Root Operation` 由上層的系統幫你處理好，再重新進入 `VMX Non-Root Operation`

退出就是 **VM Exit**\
重新進入就是 **VM Entry**

![](https://ctf-wiki.org/zh-tw/pwn/virtualization/basic-knowledge/figure/intel-vt-x-mode.png)
> ref: [CPU 虛擬化](https://ctf-wiki.org/zh-tw/pwn/virtualization/basic-knowledge/cpu-virtualization/)

# Memory Virtualization
記憶體虛擬化也是 VM 很需要的東西\
多台虛擬機肯定是不能互相看彼此的資料，而且對於虛擬機來說，他想看到的必須是完整且連續的記憶體

其實你應該看過類似的概念\
比方說 C 語言, Non-PIE 預設起始地址是 `0x00400000` 這是虛擬地址，要實際映射到 physical address

> 可參考 [Linux Kernel - Address Space Layout Randomization \| Shawn Hsu](../../linux-kernel/linux-aslr)

加上虛擬機，它就會變成是

1. Guest Virtual Address(GVA)
2. Guest Physical Address(GPA)
3. Host Virtual Address(HVA)
4. Host Physical Address(HPA)

你想哦，你每次都要從最上面對下來，很慢對吧

## Software Way
早期就是用軟體的方式去紀錄，叫做 `Shadow Page Table`

你想哦，每次轉換你都要從 GVA :arrow_right: GPA :arrow_right: HVA :arrow_right: HPA\
很久嘛，所以你實際上可以直接存 `GVA 到 HPA` 的地址轉換圖

GVA :arrow_right: GPA 是由 Guest OS 完成的\
HVA :arrow_right: HPA 是由 [Hypervisor](../../virtualization/virtualization-kvm#hypervisor) 完成的\
所以問題是在 `GPA 到 HVA` 這段要誰負責的，很明顯也是由 [Hypervisor](../../virtualization/virtualization-kvm#hypervisor) 負責，因為他是唯一知道上下兩層的人

這邊要稍微岔開一下講 context switch 的當下會發生什麼事情(不然之後的不好懂)\
我們知道 現今作業系統都是 time sharing 的，也就是你做一點 換你做一點這樣，組合起來就變成多工\
在切換不同 process 的時候，你會需要把一些資訊也切過去，page table 就是其一\
具體來說，就是把 page table 的起始位置放入 register，這樣它就能找到整張表

回到 `Shadow Page Table`，Guest OS 一樣會做 context switch\
可這終究是 Guest(它不知道底層的存在)，register 指到的 page table 會是 `GVA 到 GPA` 的，它不能拿來用，直接查實體位置是行不通的\
真正要指到的是 [Hypervisor](../../virtualization/virtualization-kvm#hypervisor) 幫你處理好的 `GVA 到 HPA` 的地圖

那要怎麼樣把它換掉呢？\
剛好，操作 register 是敏感指令 它會觸發 `VM Exit`\
這樣欸~ 它就會被 trap(i.e. [VM Exit / VM Entry](#vm-exit--vm-entry))，[Hypervisor](../../virtualization/virtualization-kvm#hypervisor) 會抓到然後拿來自己指到 `Shadow Page Table` 而不是 Guest OS 自己的表，這樣表就會是對的

很神奇吧，但這樣還是很慢\
Guest OS 每一份 page table 都要有獨一份 `Shadow Page Table`\
每次切換都會觸發 VM Exit, VM Entry 所以是慢在這

## Hardware Way
其實 [Software Way](#software-way-1) 已經算做的不錯了\
所以硬體優化方式就是借鑒過來

本質上是不去干擾 Guest OS 做他自己的分頁\
我一樣是從 `GVA 切到 GPA`\
可是前面說過，`GPA` 不能直接對應到實體地址

所以剩下的 `GPA 對應到 HPA` 又是另一層對應，以 Intel 來說叫做 **Extended Page Table(EPT)**\
這層對應是直接做在硬體層上面\
也就是說，這是 **兩段式查表**，Guest OS 先完成自己的操作，EPT 再去對應到 `HPA`\
Guest OS 的操作不會被攔截(就極大減少了 [VM Exit / VM Entry](#vm-exit--vm-entry))\
當然 [Hypervisor](../../virtualization/virtualization-kvm#hypervisor) 某些時候還是要去填 `GPA 到 HPA` 的對應，不過次數減少了許多

# I/O Virtualization
最後就是輪到 I/O 了，多開 VM 勢必會遇到實體 I/O 資源分配的問題\
比如說，獨占資源要不要給 VM，如果 VM 要求了一個不存在的設備我要怎麼模擬

I/O 虛擬化有分成 [Full Virtualization](#full-virtualization) 與 [ParaVirtualization](#paravirtualization)
![](https://developer.ibm.com/developer/default/articles/l-virtio/images/figure1.gif)
> ref: [Virtio: An I/O virtualization framework for Linux](https://developer.ibm.com/articles/l-virtio/)

通常有幾種方式可以做
+ [Device Passthrough](#device-passthrough)
+ [Platform Device Emulation](#platform-device-emulation)
+ [virtio](#virtio)

## Full Virtualization
在全虛擬化中，Guest OS 是跑在一個完全虛擬的環境中，他不知道自己是 Guest\
所以，對於他來說，他不需要更改任何自己的設定

全虛擬化仰賴 Hypervisor 幫你做各種模擬，Hypervisor 也必須要去 Trap 你的 Request 去做處理\
這樣的彈性極高，就是你幾乎可以在任何環境中執行，但代價就是效能就會比較慢(因為要處理)\
並且這種模擬是極為複雜的，且不能通用的

## ParaVirtualization
半虛擬化 `ParaVirtualization(PV)`? 這又是啥東西？

相比於 [Full Virtualization](#full-virtualization)\
半虛擬化，Guest OS 知道自己是 Guest，除了有這種頂級認知以外，Guest OS 還會做一些修改，讓這個模擬的過程更快效能更高\
具體來說怎麼個更高法\
因為 Guest 知道他在虛擬環境中，所以他可以主動配合 Hypervisor，`前端` 是 Guest OS，`後端` 是 Hypervisor\
前後端透過 standardized 的介面去溝通，前端送出請求，而後端就負責處理

像這樣
![](https://developer.ibm.com/developer/default/articles/l-virtio/images/figure2.gif)
> ref: [Virtio: An I/O virtualization framework for Linux](https://developer.ibm.com/articles/l-virtio/)

## Emulations
### Device Passthrough
![](https://ctf-wiki.org/zh-tw/pwn/virtualization/basic-knowledge/figure/pci-passthrough.png)
> ref: [IO 虛擬化](https://ctf-wiki.org/zh-tw/pwn/virtualization/basic-knowledge/io-virtualization/#device-passthrough)

這種是最好理解的，也就是直接把設備 **獨享給** 某個 VM\
會這麼做主因有
1. 你的硬體單位時間內只能給一個人使用
2. 你的硬體 Hypervisor 不支援，只能 passthrough
3. 你需要高速的硬體效能(因為過 Hypervisor 會變慢)

通常這樣做就是可以擁有最高的效能，因為他是直接做直通，不是模擬的

#### VM Live Migration
那當然 [Device Passthrough](#device-passthrough) 也是有缺點的\
如果你遇到 VM Live Migration 搬家，就會出事

> 嘿對，VM 是可以不關機直接物理搬家的(前提是 cpu, ram 的狀態可以透過遷移機制過去)

那既然可以不停機搬家，那問題在哪？\
問題在 [Device Passthrough](#device-passthrough)，他不是模擬的阿\
你搬家搬過去，passthrough 的硬體可能不在阿?

如果硬體存在於新機器呢？ 也還是不能直接過去\
因為裝置內部狀態不會一起過去，要先把這些東西處理好\
簡單的理解就是，他需要安全的 "退出"，這需要用到 **PCI Hotplug** 的技術\
你可以在不停機的狀況下把裝置 detach 以及 attach 的方式

> 為什麼要換硬體呢？ 可能是
> 1. 同一台機器，硬體壞掉，換成備份的
> 2. 要測試硬體 交換
> 3. 維護排程，分配算力

所以結合一下就是
1. VM 在 Host `A` 有 [Device Passthrough](#device-passthrough)
2. VM 在 Host `A` 利用 **PCI Hotplug** 做 *detach*
3. VM 搬到 Host `B`
4. VM 在 Host `B` 利用  **PCI Hotplug** 做 *attach*

> 或是不做 attach，算力分配其實就是這樣，可能 GPU 卡被借走了你用不了 自然就不用 attach

### Platform Device Emulation

||Hypervisor based|User space based|
|:--|:--|:--|
||![](https://ctf-wiki.org/zh-tw/pwn/virtualization/basic-knowledge/figure/vmm-base-vdev.png)|![](https://ctf-wiki.org/zh-tw/pwn/virtualization/basic-knowledge/figure/usr-emu-dev.png)|

沒有真實設備就自己模擬一個，甚至有時候是為了兼容性

比如說，Guest OS 可以模擬 `IDE 硬碟`，但是實體機底下卻是接 `SATA 硬碟`\
假如你跑得 Guest OS 很老，因為 `IDE 硬碟` 的標準很久，幾乎古老的 OS 都認得，反而 `SATA` 對他來說太新\
所以模擬成很舊的界面，本質上是為了 ***向前相容***

那全模擬其實就分兩種，Hypervisor 提供的或是你自己寫的\
User space 的好處是，因為他不綁定 Hypervisor 所以其實模擬出來的裝置可以給不同 Hypervisor 使用(i.e. [KVM](../../virtualization/virtualization-kvm#kernel-based-virtual-machinekvm), [QEMU](#qemu))\
而且，資安問題也有幫助，Hypervisor 的 code 越多，bug 越容易出現，進而導致權限洩漏的機率越高

### virtio
會有 `virtio` 的起源是，當時 Linux Kernel 支援不同種的虛擬化系統如 Xen, [KVM](../../virtualization/virtualization-kvm#kernel-based-virtual-machinekvm) 等等\
在可見的未來，這些系統只會多不會少，每個人都有不同實作，而且也不能通用\
所以當時的人們想出了 `virtio` 這樣子的東西，那他的定義是

> a series of efficient, well-maintained Linux drivers which can be adapted for various different hypervisor implementations using a shim layer.\
> shim layer 就是轉換層，讓兩邊不相容的東西可以互相溝通

他們原本是單純的想說，我就為那些不同家的實作提供 common helper(阿因為實作都在 kernel 裡面，所以要改其實沒想像中那麼麻煩)\
但後來他們野心擴大，為什麼不直接定一個 interface 當標準讓大家來支援我\
新的標準必須足夠簡單、高效傳輸以及現有機制轉接上來不會太痛苦

![](https://developer.ibm.com/developer/default/articles/l-virtio/images/figure3.gif)
> ref: [Virtio: An I/O virtualization framework for Linux](https://developer.ibm.com/articles/l-virtio/)

主要就兩個東西，`virtqueue` 跟 `virtio_ring`\
`virtqueue` 就是一個 queue, 可以讓 Guest OS 把資料丟進去再由 Hypervisor 取出\
一個裝置通常可以有一或多個 `virtqueue`，比如說一個用來輸入一個輸出這樣(為減低複雜性，通常都是用單向的)

`virtio_ring` 就是 `virtqueue` 的實作，就是 **ring buffer** 啦\
用這個的好處是
1. $O(1)$ 的寫入讀取時間複雜度
2. cache hit 的機率高，因為是連續記憶體空間
3. 記憶體不會有 fragmentation 的問題

整個 ring buffer 有三大部份組成
+ `descriptor array`
    + 存放真正要處理的資料的相關資訊
        + 他在哪，多大
        + 有沒有下一個 chaining(要有 next 的主因是資料可能很大，他就會拆成多個)
        + 一些 flags(一個是 next 的區塊是不是合法的，另一個是 buffer 是 *read only* 還是 *write only*)

        ```c
        struct vring_desc
        {
            __u64 addr;
            __u32 len;
            __u16 flags;
            __u16 next;
        };
        ```
+ `available ring`
    + 這個 ring 很顯然就是存，哪些 descriptor array 的 index 是可用的
        + flags 裡面有個很特別的東西是 ***interrupt suppression flag***，不可能每個東西做完都發通知，這樣會很慢，所以他可以控制說我要不要做完一堆在發通知
        + 然後 `ring[NUM]` 是放哪些 descriptor array 的 index 是可用的
    + descriptor array 跟 available ring 分開是因為 virtqueue 的特性，slow descriptor 可能還在工作，總不能這樣 block 住對吧
    ```c
    struct vring_avail
    {
        __u16 flags;
        __u16 idx;
        __u16 ring[NUM];
    };
    ```
+ `used ring`
    + 跟 `available ring` 很像，他是給 host 寫的，表示說該 descriptor array 的 index 已經被處理完了
        + flag 也一樣，是 ***interrupt suppression flag***

        ```c
        struct vring_used_elem
        {
            __u32 id;
            __u32 len;
        };

        struct vring_used
        {
            __u16 flags;
            __u16 idx;
            struct vring_used_elem ring[];
        };
        ```

搞定怎麼傳資料之後，還少了一開始要怎麼溝通的部份\
當一個 `virtio device` 被偵測到的時候，相對應的 driver 實作的 **probe** function 會被呼叫\
dirver 會負責去幫你讀出這個裝置的資訊如
+ `feature bits`: 這個裝置支援哪些功能，我想要支援哪些功能，用 feature bits 來跟 host 協商
+ `configuration space`: 就是放 device specific 的資訊。比如說我在 `feature bits` 說我想要自定義的 MAC address, 這個數值就可以放在這
+ `status bits`: 用於表示裝置狀態
+ `device reset`: 重設按鈕

# QEMU
[QEMU](https://www.qemu.org/) 是個開源的 emulator 以及 virtualizer

`emulator` 我們懂，剛剛看過滿多的，在 QEMU 裡面他分為兩種
+ [System Emulation](https://www.qemu.org/docs/master/system/index.html#system-emulation): 他會去模擬 CPU, memory 以及 devices，把整個 Guest OS 完整弄起來
    + 可以做 **純軟體模擬**，如果搭配 [KVM](../../virtualization/virtualization-kvm#kernel-based-virtual-machinekvm) 就可以做 **硬體輔助虛擬化**
+ [User Mode Emulation](https://www.qemu.org/docs/master/user/index.html#user-mode-emulation): 這個模式他要做的是，將一個程式在不同 CPU 架構上執行\
    + 比如說，我想要在 x86_64 上執行 ARM 的程式，這個模式就可以做到。他只有單純模擬 program, Guest OS 不會被模擬

`virtualizer` 呢？\
他就是 [Hypervisor](../../virtualization/virtualization-kvm#hypervisor) 啦\
也同時等於 `Virtual Machine Monitor(VMM)`

那平常我們很常拿 [QEMU](#qemu) 搭配 [KVM](../../virtualization/virtualization-kvm#kernel-based-virtual-machinekvm) 來跑虛擬機\
[QEMU](#qemu) 本身是可以獨立自己起一整個 VM，那因為他這樣做效能其實頗爛的，所以搭配 KVM 的原因就是在於效能上面

## Tiny Code Generator(TCG)
在模擬的時候，通常的流程都是，遇到一段 code 把他轉成 Host instruction(CPU dependent)\
你可以想到的是，這種轉換是非常複雜而且慢\
[QEMU](#qemu) 自己開發了一套 [Tiny Code Generator(TCG)](#tiny-code-generatortcg) 來做這件事情

TCG 本質上就是個 compiler，也就是翻譯的工作\
但他不是直接翻譯成 Host instruction, 而是 TCG 自己的 `Intermediate Representation(IR)` 然後才是 Host Instruction，注意到多了個中間的步驟\
compiler 翻譯通常是一塊一塊的小區塊下去做的，在 [QEMU](#qemu) 裡面稱為 `Translation Block(TB)` 作為翻譯與執行的單位\
然後拿 TB 下去執行

這個執行流程通常是
1. 拿已經翻譯好的 TB 去執行
2. 結束之後返回 QEMU main loop 去找下一塊 TB
3. 接著執行 然後回到 1

這有幾個缺點，就是每次都要回去找下一段在哪很花時間，以及他沒辦法去感知到翻譯出來的東西已經過期了等問題\
所以 [QEMU](#qemu) 本身有幾個機制去改善這個問題，如 [CPU State Optimization](#cpu-state-optimization), [Direct Block Chaining](#direct-block-chaining) 以及 [Translated Code Invalidation](#translated-code-invalidation)

### CPU State Optimization
每個 `Translation Block(TB)` 其實不只儲存翻譯過的資料，他也會存 CPU 的狀態\
因為狀態不同，同一段 code 執行出來的效果可能是不同的

把這些存起來，你就可以復用 TB\
當你遇到相同的指令，相同的 CPU 狀態，你就不用再翻譯一次，可以直接拿來用

### Direct Block Chaining
另一個問題是每次都要回去問下一段 TB 在哪裡，這樣很慢\
所以不如把 TB 連起來，這樣就省去了回去問路的環節

### Translated Code Invalidation
有各式各樣的原因會導致翻譯過的資料不能用，怎麼防範是比較重要的\
概念也跟我們稍早看過的類似，就是利用 trap 的技巧

把該區塊的記憶體標記成 write-protected，如果被寫入的話就會被抓到然後傳到 QEMU 這邊\
那之後要做的事情就簡單，單純把該區塊都標記成 *invalid* 然後重新開啟寫入權限把新的翻譯好的再放進去就好

# References
+ [CPU 虛擬化](https://ctf-wiki.org/zh-tw/pwn/virtualization/basic-knowledge/cpu-virtualization/)
+ [內存虛擬化](https://ctf-wiki.org/zh-tw/pwn/virtualization/basic-knowledge/mem-virtualization/)
+ [Linux virtualization and PCI passthrough](https://developer.ibm.com/tutorials/l-pci-passthrough/)
+ [PCI hot plug management](https://www.ibm.com/docs/zh-tw/aix/7.3.0?topic=management-pci-hot-plug)
+ [virtio: Towards a De-Facto Standard For Virtual I/O Devices](https://ozlabs.org/~rusty/virtio-spec/virtio-paper.pdf)
+ [Virtualization](https://codimd.mcl.math.ncu.edu.tw/s/rJ9YReOhN)
+ [Virtio: An I/O virtualization framework for Linux](https://developer.ibm.com/articles/l-virtio/)
+ [Translator Internals](https://www.qemu.org/docs/master/devel/tcg.html)
+ [TCG Intermediate Representation](https://www.qemu.org/docs/master/devel/tcg-ops.html)
+ [QEMU Translation Block 到底是什么？](https://blog.csdn.net/qq_15410539/article/details/164340410)
