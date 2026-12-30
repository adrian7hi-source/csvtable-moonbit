# csvtable

一个用 [MoonBit](https://www.moonbitlang.com/) 写的、零依赖的 CSV 表格处理库，
对中文文本友好。面向的真实场景是：从 Excel / 业务系统导出的 CSV 拿来先清洗一遍
——选列、按关键词筛选、去重、排序、看一列数字的合计与平均——再贴回报告或继续加工。

为 MoonBit 线上开源黑客松（2026 年 12 月赛）而作，选题方向：数据处理 / 工具库。

## 功能

- **解析** RFC 4180 风格 CSV：带引号字段、字段内逗号 / 换行 / 双写引号 `""`、
  CRLF 与 LF 混排、Excel 导出的 UTF-8 BOM、空行、短行自动补空。
  只有「引号未闭合」一种情况报错（`Err`），其余尽量容错。
- **输出** CSV（自动转义，`parse(to_csv(t))` 可往返）与 Markdown 表格（方便贴报告）。
- **选列** `select_columns`：按列名挑列并重排，列名写错直接返回 `None`，不静默出错。
- **筛选** `filter_contains`：按某列子串匹配，中文关键词直接可用。
- **排序** `sort_by_column`：数值感知（`100` 排在 `20` 后面，不是字典序）、稳定排序、
  不修改原表。
- **去重** `dedupe`：整行去重，保留首次出现。
- **数值统计** `column_stats`：一列的个数 / 合计 / 平均 / 最小 / 最大；
  空单元格忽略，非数字单元格计入 `skipped`。数字解析接受 Excel 常见写法：
  千分位 `1,234.5`、百分比 `12%`（→ `0.12`）、科学计数法 `1e3`。
- **小工具** `trim`（含全角空格 U+3000）、`contains`、`column_index`、`column_values`。

## 快速开始

需要先装 MoonBit 工具链（<https://www.moonbitlang.com/download/>），然后：

```bash
moon test          # 跑全部测试（15 个）
moon run cmd/main  # 跑演示：解析一份中文销售表 → 去重 → 筛沈阳 → 统计 → 排序输出
```

演示输出（节选）：

```text
parsed 5 rows
after dedupe: 4 rows

沈阳 rows as Markdown:
| 城市 | 商品 | 销量 | 备注 |
| --- | --- | --- | --- |
| 沈阳 | 大米 | 1,200 | 含,逗号的备注 |
| 沈阳 | 食用油 | 430 | 正常 |

沈阳销量: count=2 sum=1630 average=815 min=430 max=1200
```

## 用法示例

```moonbit
match @csvtable.parse("城市,销量\n沈阳,120\n大连,95\n") {
  Err(msg) => println("解析失败: \{msg}")
  Ok(table) => {
    // 按销量从大到小排序
    match @csvtable.sort_by_column(table, "销量", false) {
      Some(sorted) => println(@csvtable.to_markdown(sorted))
      None => println("没有销量列")
    }
    // 销量列统计
    match @csvtable.column_stats(table, "销量") {
      Some(stats) => println("合计 \{stats.sum}，平均 \{stats.average}")
      None => println("销量列没有数字")
    }
  }
}
```

## API 一览

| 函数 | 说明 |
| --- | --- |
| `parse(text) -> Result[Table, String]` | 解析 CSV 文本 |
| `to_csv(table) -> String` | 输出 CSV（自动转义） |
| `to_markdown(table) -> String` | 输出 Markdown 表格 |
| `escape_field(s) -> String` | 转义单个字段 |
| `column_index(table, name) -> Int?` | 按列名找下标 |
| `column_values(table, name) -> Array[String]?` | 取整列 |
| `select_columns(table, names) -> Table?` | 选列 / 重排 |
| `filter_contains(table, column, keyword) -> Table?` | 子串筛选行 |
| `sort_by_column(table, column, ascending) -> Table?` | 数值感知稳定排序 |
| `dedupe(table) -> Table` | 整行去重 |
| `column_stats(table, column) -> ColumnStats?` | 数值列统计 |
| `parse_double(s) -> Double?` | 严格数字解析（千分位 / 百分比 / 指数） |
| `trim(s)` / `contains(a, b)` / `compare_cells(a, b)` | 文本小工具 |

## 设计取舍

- **零依赖**：只用 MoonBit 标准库，`moon test` 开箱可跑，不需要联网拉包。
- **错误显式化**：列名不存在、数字解析不了都返回 `None` / `Err`，不抛异常、不静默吞掉。
- **不做文件 IO**：库只处理字符串，读写文件交给调用方，便于在 wasm / native / js
  各种后端复用。
- **排序用插入排序**：电子表格量级的数据足够，且天然稳定；万行以上再考虑换算法。

## 已知限制

- 分隔符固定为逗号（暂不支持 TSV / 分号自动探测）。
- 一行比表头还长时，多出的单元格保留，但按列名取不到。
- `parse_double` 不接受货币符号（如 `¥100`），调用方先清洗。

## 许可证

MIT，见 [LICENSE](LICENSE)。原创项目，未移植第三方代码。
