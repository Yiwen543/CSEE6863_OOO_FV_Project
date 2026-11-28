# P4.SIX Release 对比报告

## 1. 报告范围

- 基线版本：`release` 分支，提交 `817c826`，提交信息为 `Initial release`
- 当前版本：`p4-id-is` 分支，提交 `09b2762`，提交信息为 `Add P6-style ID and IS stages with ROB updates`
- 对比时间：`2026-03-25`

这次对比里，如果把 `csrc/`、`simv*`、`rs.simv*`、`synth/`、`output/` 这类仿真/综合产物排除掉，真正的源码变化主要集中在：

- `Makefile`
- `verilog/ROB.sv`
- `verilog/ex.sv`
- `verilog/fetch.sv`
- `verilog/map_table.sv`
- `verilog/mult.sv`
- `verilog/mult_stage.sv`
- `verilog/rs.sv`
- `verilog/stage_id.sv`
- `verilog/stage_is.sv`
- `verilog/sys_defs.svh`
- `test/ex_test.sv`
- `test/fetch_test.sv`
- `test/mult_test.sv`
- `test/rs_test.sv`
- `programs/mult_no_lsq.mem`

结论先行：当前分支已经完成了不少 P4 关键模块的独立开发，但整体状态更接近“模块和测试框架已搭起来”，还不是“顶层已经完成集成的 P4 处理器”。

## 2. 相比 release，我们新增了什么

### 2.1 提交主线

按提交顺序看，当前代码大致沿着下面这条线演进：

1. `638c683`，`2026-03-10`
   新增 Reservation Station，完成 RS 的模块级仿真/综合。
2. `205585a`，`2026-03-23`
   新增 ROB 的第一版实现。
3. `f140346`，`2026-03-23`
   补充 ROB 相关字段和逻辑。
4. `6110237`，`2026-03-24`
   新增 map table，并加入一个 `mult_no_lsq.mem` 测试程序。
5. `9f794e3`，`2026-03-24`
   新增取指模块 `fetch`、乱序执行模块 `ex`，并把乘法器改成支持 RV32 M-extension 的多种乘法语义。
6. `09b2762`，`2026-03-24`
   新增 P6 风格的 `stage_id` 和 `stage_is`，同时继续扩展 ROB 和公共数据结构。


1. 638c683 · 2026-03-10 · Milestone 1 completed: RS module simulation and synthesis passed
源码新增： verilog/rs.sv, test/rs_test.sv
源码修改： Makefile, verilog/sys_defs.svh

2. 205585a · 2026-03-23 · rob
源码新增： verilog/ROB.sv
源码修改： verilog/sys_defs.svh

3. f140346 · 2026-03-23 · ROB commit
源码新增：无
源码修改： verilog/ROB.sv, verilog/sys_defs.svh

4. 6110237 · 2026-03-24 · map_table
源码新增： verilog/map_table.sv, programs/mult_no_lsq.mem
源码修改：无核心 Verilog 源码修改
另外还改动/新增了很多自动生成文件：csrc/ 下重新生成了一批文件，新增了 simv 和 simv.daidir/，新增了 output/mult_no_lsq.out、output/mult_no_lsq.wb，并修改了 verdi_config_file

5. 9f794e3 · 2026-03-24 · Add OoO EX and icache-backed fetch modules
源码新增： verilog/ex.sv, verilog/fetch.sv, test/ex_test.sv, test/fetch_test.sv
源码修改： Makefile, test/mult_test.sv, verilog/mult.sv, verilog/mult_stage.sv, verilog/sys_defs.svh

6. 09b2762 · 2026-03-24 · Add P6-style ID and IS stages with ROB updates
源码新增： verilog/stage_id.sv, verilog/stage_is.sv
源码修改： verilog/ROB.sv, verilog/sys_defs.svh

### 2.2 配置与公共定义

#### `verilog/sys_defs.svh`

这个文件是本次修改的核心之一。相较 release，主要变化有：

- 把 P4 关键参数从占位值改成了具体配置：
  - `ROB_SZ = 16`
  - `RS_SZ = 8`
  - `NUM_FU_ALU = 2`
  - `NUM_FU_MULT = 1`
- 新增了 ROB、RS、ID/IS、EX、Fetch 相关的数据包和结构体定义。
- 把很多 P4 相关语义集中放到了公共头文件里，方便后面模块之间对齐接口。

这一步的意义是：你们已经从“P3 的顺序流水包结构”往“P4 乱序执行需要的 packet 体系”迈出去了。

#### `Makefile`

`Makefile` 相比 release 的主要改动有：

- 综合脚本从 `synth/eecs4340_synth.tcl` 改成了 `synth/csee4824_synth.tcl`
- 把模块测试列表从 `mult rob` 扩展成 `mult rob rs ex fetch`
- 为 `rs`、`ex`、`fetch` 添加了模块级依赖
- 把 `verilog/rs.sv` 放进了 `SOURCES`

这说明你们已经不只是加代码，也开始给新模块配套构建入口和测试入口。

## 3. 新写的模块及其作用

下面按模块说明当前新增代码在做什么。

| 文件 | 主要功能 | 在整体架构中的位置 |
| --- | --- | --- |
| `verilog/rs.sv` | Reservation Station，负责缓存等待操作数就绪的指令，并在 CDB 广播后唤醒、派发 | 处于 dispatch 和 execute 之间 |
| `verilog/ROB.sv` | Reorder Buffer，负责跟踪飞行中指令、接受 CDB 完成信息、提供 commit/flush | 处于 rename/dispatch 和 commit 之间 |
| `verilog/map_table.sv` | 寄存器重命名表，维护架构寄存器到最新 ROB tag 的映射 | 处于 decode/dispatch 一侧 |
| `verilog/fetch.sv` | 新的取指包装模块，基于 `icache` 取指并支持 redirect | 前端取指 |
| `verilog/ex.sv` | 执行单元，支持 ALU、条件分支、JALR/JAL 和多周期乘法，并向 CDB 输出结果 | 执行阶段 |
| `verilog/mult.sv` | 多级流水乘法器，支持 `MUL/MULH/MULHSU/MULHU` | `ex` 内部子模块 |
| `verilog/mult_stage.sv` | 乘法器的单级流水段，负责部分积和控制信息传递 | `mult` 内部子模块 |
| `verilog/stage_id.sv` | P6 风格的 ID/Dispatch 骨架，包含 decode、结构冒险判断、regfile 读取、rename/ROB 分配接口 | 前端 decode/dispatch |
| `verilog/stage_is.sv` | Issue scheduler，负责从等待队列中选择 ready 指令发往执行 | dispatch 和 execute 之间 |

### 3.1 `rs.sv`

`rs.sv` 已经实现了一个比较完整的 RS 雏形：

- 支持前端下发新指令进入 RS
- 支持监听 CDB，根据 tag 唤醒等待中的源操作数
- 支持从 ready 项中选出一条派发出去
- 支持 issue 当拍和 CDB 当拍同时到来时做简单 bypass

这是目前你们代码里最完整的一个 P4 核心模块之一。

### 3.2 `ROB.sv`

`ROB.sv` 已经实现了以下骨架：

- 队列化管理飞行中指令
- 根据 `dispatch_*` 信号分配新表项
- 根据 `cdb_*` 信号把结果写回对应 ROB 项
- 根据 `commit_en` 导出队头的提交信息
- 在分支跳转时给出 `pipeline_flush`

这说明你们已经把 ROB 当作“飞行指令生命周期中心”来设计了，而不是只当一个临时 FIFO。

### 3.3 `map_table.sv`

`map_table.sv` 实现的是最基础的 rename table：

- dispatch 时，如果指令有目标寄存器，就把目标架构寄存器映射到新的 ROB tag
- decode 查询源寄存器时，返回该寄存器当前是否被映射，以及对应 tag
- commit 时，如果提交的 tag 仍然是这个寄存器的最新映射，则清掉映射
- flush/reset 时整体清空

这个模块和 ROB、stage_id 是强耦合关系，是之后真正做 rename 的关键。

### 3.4 `fetch.sv`

`fetch.sv` 的主要工作是：

- 用 `FETCH_CTRL_PACKET` 接收 `fetch_en` 和 `redirect`
- 包装已有的 `icache`
- 在 redirect 时优先使用跳转目标 PC
- 正常命中时输出 `FETCH_PACKET`

这一步相当于把 P3 的简单取指逻辑朝“可被乱序前端控制的 fetch”方向改造了一步。

### 3.5 `ex.sv`

`ex.sv` 实现了一个乱序风格的执行后端雏形：

- 组合 ALU 路径
- 条件分支判断
- JAL/JALR 跳转目标计算
- 乘法器多周期执行与忙闲状态控制
- 统一通过 `EX_CDB_PACKET` 广播执行结果

这说明你们已经开始把“执行结果统一走 CDB”这个 P4 核心思想落到代码里。

### 3.6 `mult.sv` / `mult_stage.sv`

相较 release，这部分不是简单沿用，而是做了明确的 P4 适配：

- 输入从泛化的 64-bit 乘法，改成面向 RV32 指令语义的 32-bit 操作数
- 增加 `ALU_FUNC` 识别乘法类型
- 支持符号位处理和高低位结果选择
- 把乘法模式信息沿流水段传递

这部分工作是 `ex.sv` 能正确支持 M-extension 的前提。

### 3.7 `stage_id.sv`

`stage_id.sv` 体现了你们当前对 P4 前端的设计思路：

- 从 IF/ID 输入中拿到一条指令
- 读 regfile
- 同时查询 map table 和 ROB，看源寄存器当前是直接可读还是要等 tag
- 检查结构资源是否充足，例如 `rs_full`、`rob_full`
- 如果可以 dispatch，就同时驱动：
  - ROB 分配
  - map table 安装新映射
  - 向后续队列发送 `ID_IS_PACKET`

也就是说，这个模块试图承担“decode + rename + dispatch”的角色。

### 3.8 `stage_is.sv`

`stage_is.sv` 实现的是发射调度器骨架：

- 扫描所有候选表项
- 结合 CDB 做同拍 ready 判断
- 选出第一条 ready 的指令
- 输出给执行阶段

这反映出你们已经把“等待”和“发射”拆成了两个逻辑层次，而不是全塞在一个模块里。

## 4. 这些模块之间的关系

### 4.1 设计意图上的关系

按你们当前代码体现出的设计意图，P4 数据流大致应该是：

`fetch`
-> `stage_id`
-> `map_table` / `ROB`
-> `RS` / `stage_is`
-> `ex`
-> `CDB`
-> 回写 `ROB` 和 `RS`
-> `ROB commit`
-> 写回 `regfile`

同时还有两条控制回路：

- `ROB flush/branch redirect -> fetch`
- `ROB commit -> map_table 清除旧映射`

### 4.2 更细一点的模块关系

可以把当前设计理解成下面几组关系：

- `fetch` 负责把“从 icache 取回的指令”整理成前端可消费的包
- `stage_id` 负责把“前端指令”变成“可被乱序系统追踪的 uop”
- `map_table` 负责告诉 `stage_id`：源寄存器现在是读 regfile 还是等待某个 ROB tag
- `ROB` 负责给新指令分配 tag，也负责在完成后收集结果并最终 commit
- `RS` 或 `stage_is` 负责等操作数 ready，再把指令送入执行单元
- `ex` 负责真正计算，并用统一格式把结果广播回去

### 4.3 当前实现中的一个关键现实

虽然设计意图已经比较清楚，但当前代码里其实存在两套没有完全统一的数据通路表示：

1. `rs.sv` 使用的是 `RS_ENTRY_PACKET`
2. `stage_id.sv` / `stage_is.sv` 使用的是 `ID_IS_PACKET` 和 `IS_EX_PACKET`
3. `ex.sv` 使用的是 `EX_INPUT_PACKET`

这三套 packet 目前还没有统一成一条能直接接起来的链。

因此，当前更准确的判断是：

- 模块层面的 P4 设计思路已经写出来了
- 但模块边界和 packet 接口还没有收敛成一个统一版本

## 5. 测试方面新增了什么

本次新增或更新的测试主要有：

- `test/rs_test.sv`
- `test/ex_test.sv`
- `test/fetch_test.sv`
- `test/mult_test.sv`

从这些测试内容可以看出，你们已经覆盖了不少模块级行为：

- `rs_test.sv` 会检查 issue、等待 tag、CDB 唤醒和 dispatch
- `ex_test.sv` 会检查 ALU、条件分支、JALR 和乘法路径
- `fetch_test.sv` 会检查 miss/refill、同一 cache line 命中和 redirect
- `mult_test.sv` 被更新以适配新的乘法器接口

另外还加入了一个程序映像：

- `programs/mult_no_lsq.mem`

这说明你们不仅写了模块，还在尝试通过定向程序刺激新功能。

## 6. 当前状态评估

### 6.1 已经完成得比较好的部分

- P4 核心模块已经开始成型，而不是只停留在想法
- `sys_defs.svh` 里的 packet 体系已经比 release 丰富很多
- `rs`、`fetch`、`ex`、`mult` 这些模块已经有明确的模块级测试
- `Makefile` 已经在一定程度上支持新模块的独立验证

### 6.2 目前最重要的现实判断

顶层 `verilog/pipeline.sv` 和 release 基本保持一致，没有把新的 P4 模块真正接进去。

这意味着：

- 当前默认 `simv` 还不是完整的 P4 乱序处理器
- 当前仓库的核心成果主要体现在“新模块与接口骨架”
- 还缺少顶层集成、统一 packet、端到端联调这三大步骤

## 7. 需要改进的地方

下面按照优先级给出改进建议。

### 7.1 第一优先级：先把接口统一，不然很难继续往下集成

#### 问题 1：`stage_id`、`rs/stage_is`、`ex` 之间 packet 不统一

当前存在明显分裂：

- `stage_id` 输出 `ID_IS_PACKET`
- `stage_is` 输入 `ID_IS_PACKET` 数组，输出 `IS_EX_PACKET`
- `rs.sv` 内部保存 `RS_ENTRY_PACKET`
- `ex.sv` 输入 `EX_INPUT_PACKET`

改进建议：

- 统一定义一条主数据通路
- 明确到底是：
  - `stage_id -> rs -> stage_is -> ex`
  - 还是 `stage_id -> rs(stage includes issue) -> ex`
- 收敛 packet 类型，避免“一条指令在不同模块里被包装成四种格式”

这是当前最关键的工程问题。

#### 问题 2：`stage_id.sv` 里存在明显未收尾的接口错误

文件中输出端口名是 `id_packet`，但组合逻辑里使用的是 `id_packet_out`。

这类问题说明这个模块目前更像“设计草稿 + 半成品实现”，还没有完全进入稳定可编译状态。

改进建议：

- 把 `stage_id` 先单独编译通过
- 再补一个 `stage_id_test.sv`
- 先保证 rename/dispatch 的基本路径能在模块级别稳定工作

#### 问题 3：`ROB.sv` 对外接口还没有补完整

虽然 `ROB.sv` 声明了以下 lookup 输出：

- `src1_lookup_ready`
- `src2_lookup_ready`
- `src1_lookup_value`
- `src2_lookup_value`

但当前文件里没有看到这些信号被真正驱动。

另外，`map_table.sv` 在 commit 时需要 `commit_dest_tag`，但 `ROB.sv` 当前的 commit 输出并没有把这个 tag 明确导出。

改进建议：

- 补齐 ROB 对 decode/rename 的 lookup 路径
- 补齐 commit 阶段给 map table 的 tag 输出
- 明确 `tail_tag`、`commit_tag`、`cdb_tag` 三者的生命周期关系

### 7.2 第二优先级：把顶层真正接起来

#### 问题 4：`pipeline.sv` 还基本停留在 release/P3 版本

当前顶层没有真正实例化下面这些新增 P4 模块：

- `ROB`
- `map_table`
- `fetch`
- `ex`
- `stage_id`
- `stage_is`

默认 `SOURCES` 里也只额外加入了 `rs.sv`，没有把其他新模块纳入主构建链。

改进建议：

1. 先定义顶层版的最小闭环
2. 推荐最先接通：
   - `fetch`
   - `stage_id`
   - `ROB`
   - `map_table`
   - `RS/issue`
   - `ex`
3. 等最小闭环跑通后，再补 branch recovery、LSQ、memory path

### 7.3 第三优先级：清理构建和测试体系

#### 问题 5：Makefile 里 `rob` 测试入口和实际文件不一致

`Makefile` 的模块规则默认要求：

- `verilog/rob.sv`
- `test/rob_test.sv`

但当前仓库里实际存在的是：

- `verilog/ROB.sv`
- 没有看到 `test/rob_test.sv`

这会导致 `rob` 模块测试链本身就不完整。

改进建议：

- 统一文件名大小写
- 补上 `test/rob_test.sv`
- 或者先从 `TESTED_MODULES` 里移除暂时无法独立测试的项

#### 问题 6：`mult` 模块测试目标和程序输出目标发生命名冲突

运行 `make rs.pass ex.pass fetch.pass mult.pass` 时，Makefile 出现了：

- `overriding recipe for target 'output/mult.out'`
- `overriding recipe for target 'output/mult.syn.out'`

原因是：

- 模块测试也会生成 `output/mult.out`
- 程序 `programs/mult.*` 也会生成 `output/mult.out`

改进建议：

- 把模块测试输出和程序运行输出分目录
- 例如使用：
  - `output/module_tests/`
  - `output/program_runs/`

这样后面扩展测试时不会越来越乱。

#### 问题 7：当前测试大多还是模块级，没有端到端集成测试

目前已有的测试更多是在验证单个模块：

- RS 是否会 wakeup/dispatch
- EX 是否能算 ALU/branch/mult
- Fetch 是否能在 icache miss/refill 下工作

但还没有完整覆盖：

- rename 是否正确
- ROB 是否能和 map table/RS/CDB 一起工作
- commit 是否真的能回写 regfile
- branch flush 之后前端是否正确恢复

改进建议：

- 新增：
  - `map_table_test.sv`
  - `stage_id_test.sv`
  - `stage_is_test.sv`
  - `rob_test.sv`
- 最终再加一个最小 integrated pipeline test

### 7.4 第四优先级：补完尚未落地的 P4 功能

#### 问题 8：LSQ、memory ordering、完整 OoO memory path 还没接入

`sys_defs.svh` 里 `LSQ_SZ` 还是 `xx`，说明这部分目前还是预留状态。

改进建议：

- 先确定 milestone 范围
- 如果近期目标是“先跑通整数 OoO 核心”，那就把 LSQ 暂时明确标注为未完成
- 如果目标是最终 P4 全功能，那就需要尽快设计 load/store 的 tag、地址计算、commit/store 提交路径

#### 问题 9：分支恢复目前还比较简化

现在 `ROB.sv` 的 flush 逻辑本质上是：

- 只要队头 ready，且它是 branch，且实际发生跳转，就 flush

这更像“默认预测不跳转”的最简版本。

改进建议：

- 明确当前的 branch prediction 策略
- 定义 redirect 时机和 redirect target 的来源
- 把 `ROB flush -> fetch redirect` 的闭环真正接进顶层

### 7.5 第五优先级：仓库管理和可维护性

#### 问题 10：仓库里混入了大量生成文件

这次 diff 中，真正有意义的源码改动只占很小一部分，剩下很多是：

- `csrc/`
- `simv`、`simv.daidir/`
- `rs.simv`、`rs.syn.simv` 及其目录
- `synth/` 里的综合结果
- `output/` 里的运行结果
- `.DS_Store`
- `ucli.key`
- `verdi_config_file`

这会导致：

- diff 很难读
- review 很难做
- 以后排查问题时容易被噪声淹没

改进建议：

- 增加 `.gitignore`
- 清理构建产物和 IDE/工具临时文件
- 把提交重点尽量收敛到源码和必要测试

## 8. 推荐的下一步行动

如果要让这个项目从“模块骨架阶段”进入“可运行集成阶段”，建议按下面顺序推进：

1. 统一 packet 和模块边界
2. 修复 `stage_id`、`ROB` 等明显的接口未收尾问题
3. 给 `ROB`、`map_table`、`stage_id`、`stage_is` 补齐模块测试
4. 把顶层 `pipeline.sv` 真正替换成 P4 版本的连接方式
5. 完成最小 OoO 闭环：
   - fetch
   - decode/rename
   - ROB allocate
   - RS wait
   - issue
   - ex
   - CDB
   - ROB commit
6. 最后再补 LSQ、branch prediction、memory ordering 等完整功能

## 9. 当前验证情况

本次检查里，我尝试运行：

- `make rs.pass ex.pass fetch.pass mult.pass`

但没有拿到完整测试结果，原因主要有两点：

- VCS license server 当前不可用，编译阶段被阻塞
- Makefile 对 `mult` 同时存在模块测试输出和程序运行输出的命名冲突警告

因此，这份报告里的判断主要基于：

- git 历史
- 源码 diff
- 模块接口和测试代码的静态检查

## 10. 总结

相比最初 release，你们已经明确写出了 P4 的核心方向：

- RS
- ROB
- map table
- 新 fetch
- 新 ex
- P6 风格 ID/IS
- 针对模块的测试入口

这些工作已经把项目从“P3 顺序流水模板”推进到了“P4 乱序处理器的核心模块开发阶段”。

但目前最大的短板也很清楚：

- 顶层还没有集成
- packet 体系还没有完全统一
- 部分模块接口还没收尾
- 测试体系还主要停留在模块级

所以当前最准确的定位是：

你们已经把 P4 的主体零件做出来了，但还没有把这些零件真正装配成一台完整、稳定、可跑程序的乱序处理器。
