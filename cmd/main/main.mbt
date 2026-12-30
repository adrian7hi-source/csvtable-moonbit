///|
/// Runnable demo: clean a small Chinese sales export end to end.
/// Run with `moon run cmd/main` from the project root.
fn main {
  let csv =
    #|城市,商品,销量,备注
    #|沈阳,大米,"1,200","含,逗号的备注"
    #|大连,海鲜,860,正常
    #|沈阳,食用油,430,正常
    #|鞍山,钢材,300,待确认
    #|沈阳,大米,"1,200","含,逗号的备注"
    #|
  match @csvtable.parse(csv) {
    Err(msg) => println("parse failed: \{msg}")
    Ok(table) => {
      println("parsed \{table.rows.length()} rows")
      let cleaned = @csvtable.dedupe(table)
      println("after dedupe: \{cleaned.rows.length()} rows")
      match @csvtable.filter_contains(cleaned, "城市", "沈阳") {
        None => println("column 城市 not found")
        Some(shenyang) => {
          println("\n沈阳 rows as Markdown:")
          println(@csvtable.to_markdown(shenyang))
          match @csvtable.column_stats(shenyang, "销量") {
            None => println("no numeric 销量")
            Some(stats) =>
              println(
                "沈阳销量: count=\{stats.count} sum=\{stats.sum} average=\{stats.average} min=\{stats.min} max=\{stats.max}",
              )
          }
        }
      }
      match @csvtable.sort_by_column(cleaned, "销量", false) {
        None => println("column 销量 not found")
        Some(sorted) => {
          println("\nsorted by 销量 (desc), back to CSV:")
          println(@csvtable.to_csv(sorted))
        }
      }
    }
  }
}
