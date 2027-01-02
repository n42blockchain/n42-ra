# 三个部分：自研链、极限性能、以太坊 EL 和 CL（计划，2026-12-26）

用户 2026-12-26 的要求：推进极限性能；为以太坊的执行层（EL）和共识层（CL）做计划；自研链、极限性能、以太坊是三个部分，互相隔离好，同时充分共用。
本文只定结构、次序和验收。以太坊部分目前能读区块、按父块核对区块头、执行区块并核对区块头里的每一项，包括状态根和区块访问列表（`eth_block`），从 Frontier 到 Amsterdam 的全部分叉都支持。`tests@v21.0.3` 在进程内 0 个失败：83,559 个单笔交易的状态测试、750 个单独的交易、104,901 个区块测试、用 Engine API 送的 83,694 个、切换分支的 416 个。程序是 `eth_el`（Engine API 加 JWT，全在内存里，只用于测试链，可以和别的客户端交换区块和交易）。[Hive](https://github.com/ethereum/hive) 的真容器里跑完的见下表；表里写明「核对报错」的两行还核对拒绝的原因，其余 `consume-*` 只核对对错。不支持的见 [KNOWN_LIMITS.md](KNOWN_LIMITS.md)。极限性能的程序是 `speed_node`，在 `perf/u1`。

下表是 Hive `28abc34d`，2026-12-29 和 30 跑的，`eth_el` 是 `e007a37`，行里写了版本的是 2027-01-01 和 02 跑的；分段的加起来时，重复的用例只算一次。

| Hive 的组 | 用例 | 失败 | 哪台机器 |
|---|---|---|---|
| `ethereum/engine` | 383 | 0 | 服务器 |
| `ethereum/sync` | 2 | 0 | 服务器 |
| `ethereum/rpc-compat` | 471 | 0 | 服务器 |
| `consume-reorg` | 416 | 0 | 服务器 |
| `consume-sync` | 18 | 0 | 服务器 |
| `consume-enginex`，分七段跑 | 83,694 | 0 | 服务器 |
| `consume-engine`，分段跑 | 83,694 | 0 | Paris 到 Cancun、跨分叉的和 BPO 的共 23,193 个在服务器，Prague、Osaka、Amsterdam 的 60,501 个在 PC |
| `consume-rlp`，全部，分 26 段跑（`ec557c5`） | 104,901 | 0 | PC |
| `consume-enginex`，核对报错（`77dd5dc`） | 83,694 | 0 | PC |
| `consume-engine`，核对报错，分 27 段跑（`77dd5dc`） | 83,694 | 0 | PC |
| `devp2p`（`a32a6a4`） | 64 | 10 | 服务器 |

`ethereum/engine` 另有 19 个 Paris 用例被 Hive 自己跳过（“fork configuration is not possible”）。更早的版本上，它第一次跑时有 9 个失败（`9d90a71`），改好后才全过；`consume-engine` 有 9 个、`consume-rlp` 有 4 个用例第一次作废（客户端启动时整个运行被暂停，或者碰到容器的内存上限），单独重跑后都通过（`3002dcd`）。`consume-rlp` 的 104,901 个没有一个重复。`devp2p` 里 eth 27 个、discv4 16 个、discv5 11 个全过；失败的 10 个都是 `snap` 和 `snap2`，`eth_el` 没有这两个协议，也不打算做。

## 1. 三个部分

| 部分 | 目标 | 程序 | 共识和格式 | 状态树 | 分支 |
|---|---|---|---|---|---|
| 自研链 | 稳定，与其他客户端逐字节一致 | `n42` | HotStuff-2，共同的标准 | QMDB 二叉树 | `main` |
| 极限性能 | 同一种程序的 7 个验证者能做到的最高吞吐 | 自己的程序，`speed_node` | HotStuff-2；可以有自己的配置，只用于一次性测试链 | QMDB 二叉树 | `perf/*` |
| 以太坊 | 标准的执行客户端，以后加共识客户端 | `eth_el`，以后 `eth_cl` | 以太坊的 | Merkle Patricia 树 | `eth/*` |

三个部分各有自己的程序、配置、数据目录和验收，下面是一层共用的 crate。

一项性能改动属于哪里，看它改不改规则：
- 不改规则、格式和检查的（并行、少算一遍、少占内存），做在共用的 crate 里。自研链和极限性能都得益；以太坊只从它也用的那几个得益（`prim`、`evm`、`execute`、密码学）。量出收益、单独批准后才进 `main`。
- 只为极限性能的（七个投票者共用一个执行节点、固定领导者、更大的块、不带交易的提议），只在 `speed_node` 里。`n42` 没有这样的选项，也拒绝这样的块。

极限性能到 2026-12-31 量到的（不是 `n42` 的速度）：

| 投票者 | 每秒交易 | 程序 |
|---|---|---|
| 投票前把整个区块对过交易根，并存到自己的磁盘上 | 1,030,117（三次 120 秒：1,115,281、1,024,811、1,030,117） | `1b945e95` |
| 不取整个区块，也不检查别人能不能取到 | 2,276,921（三次 120 秒：2,276,921、2,327,963、2,269,231） | `0b8a0551` |

要这样读这两个数：七个投票者共用一个执行节点，全在一台机器上，领导者固定，磁盘是真的，交易全是事先签好的简单转账。每笔交易的签名都核对，用的是 C 写的 AVX-512 代码，它不在 Rattle 的证明之内，也不在 `main` 里。上面一行的三次和下面一行的中位那次，都由另一个程序逐块重放过；交易全部成功。只有自己的一条测试链，不能说明真实网络上的速度。

次序：自研链的稳定在最前，然后是极限性能，然后 EL，最后 CL。前面的有事，后面的让路。

## 2. 已核实的事实

- 以太坊下一次升级是 Glamsterdam（EL 叫 Amsterdam，CL 叫 Gloas）。共识规范的主网配置写着 epoch 505600，即 2027-01-26 14:40:23 UTC；
  Sepolia 和 Hoodi 已经激活。EIP-7773 里主网那一行还空着，状态是 Last Call，截止 2026-12-31。
- `evm` 有以太坊全部分叉的规则。自研链编译时就定为 Amsterdam，不在运行时判断分叉。`execute` 每次 CI 都按自研链的规则跑以太坊的 Osaka 和 Amsterdam 状态测试（blob 交易除外），共 30,027 个，连同每个之后的 QMDB 状态根。有 49 个结果和以太坊不同：13 个因为 slot 就是高度，36 个因为 `PREVRANDAO` 是 0。另有 1,364 个区块测试，共 1,783 个区块，每个都先逐笔、再并行各执行一次：两次的 gas、收据和 QMDB 状态根都相同，gas 和收据也和以太坊相同。
- EIP-7773 排定的 EL 部分里，gas、日志、操作码和代码长度那些已经有了。区块访问列表（7928）、建造者请求（8282）、
  blob 交易和它的费用、存款请求、提款也有了，在 `eth_block` 里核对；预置工厂合约（7997）待核对。
- 新的 Engine API：`engine_newPayloadV5`、`engine_forkchoiceUpdatedV4`、`engine_getPayloadV6`。payload 多了 `blockAccessList` 和 `slotNumber`。
- Gloas 把区块和 payload 分开（ePBS，EIP-7732），CL 的状态、区块和分叉选择都有大改。

## 3. 支持哪些分叉

从 Frontier 到 Amsterdam 的全部分叉（用户 2026-12-27 决定），包括只改 blob 数的网络。每个分叉的价格和上限在 `evm` 的 `rules.rt` 里各占一张表，解释器只有一份。
每个分叉是一张规则表，只写与下一个较新分叉的差别；解释器只有一份。自研链的规则在编译时固定，不为此付时间。
主网激活日不是本计划的期限：E0 到 E3 不为赶那一天而省掉验收。

## 4. 共用什么，隔离什么

| 部分 | 三者共用 | 以太坊自己的 |
|---|---|---|
| 密码学 | `crypto`、`secp`、`bls`、`bn254` | AES 和 RLPx 在 `eth_wire`，JWT 在 `eth_el` |
| EVM | `evm` 全部 | 无 |
| 执行 | `execute`：交易、并行试跑、系统调用、收据。提款和我们的奖励是同一种形式，信标根和我们的证据根在同一个位置 | blob 交易、存款和建造者请求、访问列表 |
| 状态 | `World` 的缓存、回退、批次；换树时只抽出它现在用到的几个动作 | Merkle Patricia 树，代替 `profile::twigs`；账户的编码也不同，里面有存储根 |
| 头和创世 | RLP、列表根、U256、EIP-1559 的费用 | 自己的头。自研链的头有 24 个字段，且固定了几个值，不去放宽它 |
| 交易池、JSON-RPC | `pool`，`rpc` 的 `eth_*` | Engine API |
| 落盘 | `store` 的只追加日志 | 树节点怎样存，见 E2 |
| 网络 | CL：`stream`、`wire`、`gossip`（libp2p 的 noise、yamux、GossipSub） | EL：RLPx、`eth`、`snap`。CL：discv5、它的主题和请求 |
| 共识 | 只有 `bls` 和 SHA-256 | `member`、`ask`、`keep`、`host` 都不用。CL 另写 |

自研链和极限性能另外共用 `profile`、`member`、`ask`、`keep`、`host` 和 `peers`。极限性能自己的只有：程序、设置、成批的进池、投票者的模式。

隔离的规则：
1. 新 crate 的名字以 `eth_` 或 `speed_` 开头。依赖只有一个方向：它们可以依赖共用的；共用的和 `n42` 绝不依赖它们；它们也不互相依赖。`build.sh` 按 `crates.list` 检查这一点。
2. 三个是不同的程序，不是一个程序的三种模式。`n42` 里没有以太坊或极限性能的选项，`eth_el` 里没有成员的密钥，`speed_node` 只接受指定的测试链。
3. 共用代码里的差别作为数据或类型参数传进去，不在里面问“这是哪条链”。类型参数在编译时展开，自研链不为此付时间。
4. 改了共用 crate 的提交，三边的测试都要过：自研链的向量和重放逐字节相同，以太坊的测试不少一个，极限性能的块用 `follow` 重放出同样的根。
5. 只为一个部分、又会让自研链变慢或变大的改动，不进共用部分。
6. 数据目录、端口、密钥文件各自独立；一方的目录另外两方拒绝打开。

## 5. EL 的步骤

| 步 | 做什么 | 验收 |
|---|---|---|
| E0 | 在内存里检查整块：头、Merkle Patricia 状态根、提款、请求、blob、访问列表。程序只读测试文件 | `ethereum/execution-specs` 的 `tests@v21.0.3` 里 Amsterdam 的区块测试全过，跳过的逐项列出；自研链的结果不变 |
| E1 | Engine API 和 JWT，配一个现成的 CL，在自己的一次性测试网上出块 | 同一发布里的 Engine 测试，再用 [Hive](https://github.com/ethereum/hive) 跑真的程序；连续出块一天，与另一个 EL 逐块同根 |
| E2 | 状态落盘、重组、断电恢复；从别的节点取状态，再往后跟 | 在 Hoodi 上跟住链头一周，随时强杀都能接上 |
| E3 | 主网，只跟随 | 与另一个 EL 对照一个月；内存、磁盘、每块用时写明 |

E0 是最值得先做的一步：它不碰网络和磁盘，一半以上靠现有代码，还能顺带用以太坊的测试检验自研链的执行。
E2 的树怎样存是最大的未知：先量，再定格式。

## 6. CL 的步骤

| 步 | 做什么 | 验收 |
|---|---|---|
| C0 | SSZ、Fulu 和 Gloas 的状态转换、分叉选择和消息转发规则，只在内存里（`eth_cl_state`） | `ethereum/consensus-specs` v1.7.5 的测试向量，见下表 |
| C1 | 从检查点开始跟随：请求、GossipSub、discv5、数据列。不签名 | 在 Hoodi 上带着自己的 EL 跟一周，头和最终确认与另一个 CL 相同 |
| C2 | 验证者职责 | 另行决定。涉及密钥和罚没，不在本计划内 |

C0 的结果，向量 v1.7.5，两种预设加起来，失败 0：

| 组 | Fulu | Gloas |
|---|---|---|
| `ssz_static` | 7,680 | 9,516 |
| `epoch_processing` | 301 | 334 |
| `operations` | 710 | 879 |
| `rewards` | 92 | 92 |
| `sanity` | 194 | 195 |
| `finality` | 10 | 10 |
| `random` | 32 | 32 |
| `fork` | 38 | 92 |
| `transition` | 56 | 66 |
| `merkle_proof` | 8 | 没有 |
| `fork_choice` | 117 | 158 |
| `networking` | 445 | 683 |
| `sync` | 2 | 没有 |
| `light_client/single_merkle_proof` | 8 | 8 |

`light_client` 其余 18 个（`update_ranking`、`sync`、`data_collection`）和 `fast_confirmation`（389 个）不在只跟链的范围内，没有做，也没有跑。

CL 在 E1 之后才开始：E1 用现成的 CL 就能验收，那时 EL 已经有用。CL 比 EL 大得多，C0 之后再看值不值得继续。

## 7. 不做的
- 出块竞价、验证者密钥、归档节点。
- 把自研链改成“EL 加 CL”的样子：它的块由成员自己执行后才投票，中间多一层接口只会变慢。
- 为以太坊给自研链的格式留余地。

## 8. 来源
[EIP-7773](https://eips.ethereum.org/EIPS/eip-7773)、
[共识规范的主网配置](https://github.com/ethereum/consensus-specs/blob/master/configs/mainnet.yaml)、
[Engine API 的 Amsterdam 部分](https://github.com/ethereum/execution-apis/blob/main/src/engine/amsterdam.md)、
[Gloas 的信标链](https://github.com/ethereum/consensus-specs/blob/master/specs/gloas/beacon-chain.md)、
[执行规范的测试发布](https://github.com/ethereum/execution-specs/releases)。查于 2026-12-26。`eth` 和 `snap` 协议在 Amsterdam 要求的版本还没有查到原文，E2 之前要查清。
