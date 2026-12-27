# 邀请:用一台 Windows 电脑加入 ra 的测试链

ra 是用 Rattle 从头写的 N42 实验节点。它已经能和 gov5(Go)、n42-rs、n42-26(Rust)组成 7 个成员的测试链,一起出块,
但这些成员都在同一台机器上。我们想请你的电脑成为**第二台机器**,看看经过真实的局域网、在另一种硬件和系统上,结果是否仍然一致。

你的电脑和服务器在**同一个局域网**里。所以这次验证的是跨机器和跨硬件;远距离网络的延迟和丢包,这次测不到。

**这是测试**:一次性的链、一次性的密钥,没有任何价值。不要在这里使用真实密钥或钱包,也不要接入真实网络。

## 分三步,每一步都可以停在那里

| 步骤 | 你的电脑做什么 | 大约时间 | 想看到什么 |
|---|---|---|---|
| 1. 旁听 | 跟随链、自己重新执行每个区块、回答查询,不投票 | 准备之后运行 1 小时 | 每个区块的哈希与服务器一致 |
| 2. 捣乱 | 仍是旁听,但断网、关掉程序再启动、让电脑重启 | 约 1 小时 | 每次都能自己追上 |
| 3. 当成员 | 用一把测试密钥投票和出块 | 另约时间 | 两台机器一起出块,一台断开时链不分叉 |

第 3 步要一条新的链,等前两步都通过再约。

## 你需要

- Windows 11,或 Windows 10 的 2004 以上版本,x86-64 处理器(ARM 的不行),并支持 AVX2 和 BMI2(近十年的多数电脑都有)。
- 空闲内存 2 GB,空闲磁盘 10 GB。
- 服务器的内网地址和 SSH 账号,由邀请你的人给,不写在这份公开的文档里。除了服务器已有的 SSH,**两边都不用开放端口**。
- 如果这份文档由 Claude 会话来执行:安装 WSL2 和重启电脑这两件事,先问电脑的主人。
- 不需要安装 Rattle,也不需要编译:`n42` 是一个不依赖任何库的 Linux 程序,在 WSL2 里运行。

## 准备(只做一次)

1. 用管理员身份打开 PowerShell,安装 WSL2,然后重启电脑:

   ```powershell
   wsl --install -d Ubuntu
   ```

2. 测试期间不要让电脑睡眠(插着电源时):

   ```powershell
   powercfg /change standby-timeout-ac 0
   ```

3. 打开 Ubuntu 窗口,确认能连到服务器(看到 `SSH-2.0` 开头的一行就对了,按 Ctrl-C 退出):

   ```sh
   nc 服务器 22
   ```

4. 检查处理器。要看到 `avx2` 和 `bmi2` 两行:

   ```sh
   grep -m1 ^flags /proc/cpuinfo | grep -ow 'avx2\|bmi2'
   ```

5. 检查时间。要看到 `System clock synchronized: yes`;若不是,运行 `sudo hwclock -s`。时钟往回跳超过一秒,`n42` 会自己退出:

   ```sh
   timedatectl
   ```

## 第 1 步:旁听

邀请你的人会给你三个文件和 `n42` 的 SHA-256 值:

| 文件 | 内容 |
|---|---|
| `n42` | 程序 |
| `genesis.json` | 这条测试链的创世文件 |
| `peers` | 服务器上各成员的地址和名字,一行一个 |

放进 Ubuntu 自己的目录 `~/n42`,不要放在 `/mnt/c` 下面(那里慢,落盘的保证也不同)。

```sh
cd ~/n42 && chmod +x n42
sha256sum n42        # 和收到的值比较,不一样就不要运行
# 只给这台电脑用的网络密钥。它不是成员的密钥,不能投票。不要发给别人。
(umask 077; echo "network $(od -An -v -tx1 -N32 /dev/urandom | tr -d ' \n')" > keys)
```

第一个 Ubuntu 窗口:打开到服务器的隧道,并让它一直开着。把 `用户@服务器` 换成你收到的账号和内网地址。第一次连接会显示服务器的指纹,要和收到的一致:

```sh
cd ~/n42 && ssh -N -o ServerAliveInterval=15 -o ExitOnForwardFailure=yes $(sed -E 's#^([^/]+)/.*#-L \1:\1#' peers) 用户@服务器
```

第二个 Ubuntu 窗口:启动节点。

```sh
cd ~/n42 && ./n42 genesis.json data keys 127.0.0.1:27115 --http 27116 $(cat peers) 2>&1 | tee -a log
```

正常时,很快会看到这样的行。`final` 后面是区块号和哈希,最后一行必须是 `0 votes sent`:

```text
a node that is no member starts after block 0, ...
final 26 b6f833763a76ea14...
view 27, final block 26 of view 26, 4 peers, 0 votes sent
```

想自己问它,就开第三个窗口:

```sh
curl -s -H 'content-type: application/json' -d '{"jsonrpc":"2.0","id":1,"method":"eth_blockNumber","params":[]}' http://127.0.0.1:27116
curl -s http://127.0.0.1:27116/metrics
```

用 Ctrl-C 停止。再运行同一条命令就会接着跑;`data` 目录不要改,也不要拷贝回来覆盖。

## 第 2 步:捣乱

每做一件,等它追上(`final` 的数字又和服务器一样)再做下一件,并记下时间:

1. 用 Ctrl-C 停止节点,过 5 分钟再启动。
2. 停掉隧道 2 分钟,再打开。
3. 在 PowerShell 里运行 `wsl --shutdown`,再重新打开隧道和节点。
4. 直接重启 Windows,再重新打开隧道和节点。

## 发回什么

在 `~/n42` 里运行下面的命令,把 `result.txt` 和 `log.gz` 发回来。**不要发 `keys`。**

```sh
{ uname -r; lscpu | grep 'Model name'; nproc; free -m | sed -n 2p; du -sm data; date -u
  grep '^final' log | tail -n 3; grep -E '^(odd|ERROR|warning)' log | sort | uniq -c
  curl -s http://127.0.0.1:27116/metrics; ps -C n42 -o rss=,etime=; } > result.txt 2>&1
gzip -k -f log
```

`rss` 那一行最好在节点还在运行时取得。另请附上第 2 步的时间,以及到服务器的延迟(`ping` 的平均值),并说明是网线还是 Wi-Fi。

## 哪些情况算通过

- 从第 1 块到最后一块,每个 `final` 的哈希都与服务器一致,没有例外。
- 每次捣乱之后都能自己追上。
- 始终是 `0 votes sent`,没有 `ERROR`。

任何一个哈希不同,就停下来,保留整个 `~/n42` 目录并告诉我们。这正是我们要找的问题,不要重试掉它。

两种情况看起来像问题,其实正常:

- 追赶时取回的区块不打印 `final` 行,所以日志里会缺号。这些区块用 `eth_getBlockByNumber` 问本机节点,再比较哈希。
- 启动或重新连上时会有几行 `odd: view ... made a block final that isn't known here, so it is fetched ...`:它刚听说一个还没取回的区块。

## 第一次的结果(2026-12-24)

Windows 11、WSL2(内核 6.18)、Ryzen 9 9950X,有线局域网,往返约 1 毫秒。第 1、2 步通过,第 3 步还没有做。

- 旁听约一小时。前 4503 块的哈希都与服务器上的 7 个成员一致,始终 `0 votes sent`,没有 `ERROR`。
- 停节点 5 分钟、停隧道 2 分钟、`wsl --shutdown`:重新启动或连上后 3 到 5 秒追上。
- 没有验证的:重启 Windows;捣乱期间带交易的区块(那时区块都是空的)。

## 已知的限制

- 新节点从第 1 块起重新执行全部区块,还没有快速同步。测试链很短,通常几秒到几分钟。
- 命令都在 Linux 上试过;WSL2 和 SSH 隧道只有一台电脑试过。卡住了就把屏幕上的内容发来。
- 其他限制见 [KNOWN_LIMITS.md](KNOWN_LIMITS.md)。

全部结束后,在 Ubuntu 里删除 `~/n42` 即可;WSL 是否保留随你。
