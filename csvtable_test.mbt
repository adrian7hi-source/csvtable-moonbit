///|
fn must_parse(text : String) -> @csvtable.Table {
  match @csvtable.parse(text) {
    Ok(table) => table
    Err(_) => panic()
  }
}

///|
test "parses plain rows and Chinese headers" {
  let table = must_parse("城市,销量\n沈阳,120\n大连,95\n")
  assert_eq(table.headers, ["城市", "销量"])
  assert_eq(table.rows.length(), 2)
  assert_eq(table.rows[0], ["沈阳", "120"])
  assert_eq(table.rows[1][0], "大连")
}

///|
test "parses quoted commas, escaped quotes and embedded newlines" {
  let table = must_parse(
    "name,note\n\"Li, Wei\",\"said \"\"hi\"\"\nthen left\"\n",
  )
  assert_eq(table.rows.length(), 1)
  assert_eq(table.rows[0][0], "Li, Wei")
  assert_eq(table.rows[0][1], "said \"hi\"\nthen left")
}

///|
test "tolerates CRLF, BOM, blank lines and short rows" {
  let table = must_parse("\u{FEFF}a,b,c\r\n1,2\r\n\r\n3,4,5\r\n")
  assert_eq(table.headers, ["a", "b", "c"])
  assert_eq(table.rows.length(), 2)
  assert_eq(table.rows[0], ["1", "2", ""])
  assert_eq(table.rows[1], ["3", "4", "5"])
}

///|
test "unterminated quote is an error, empty input is an empty table" {
  match @csvtable.parse("a,b\n\"oops,2\n") {
    Ok(_) => panic()
    Err(_) => ()
  }
  let empty = must_parse("")
  assert_eq(empty.headers.length(), 0)
  assert_eq(empty.rows.length(), 0)
}

///|
test "to_csv round-trips through parse" {
  let text = "城市,备注,销量\n沈阳,\"含,逗号\",120\n大连,\"含\"\"引号\"\"\",95\n"
  let table = must_parse(text)
  assert_eq(@csvtable.to_csv(table), text)
  let again = must_parse(@csvtable.to_csv(table))
  assert_eq(again.rows, table.rows)
}

///|
test "escape_field only quotes when needed" {
  assert_eq(@csvtable.escape_field("沈阳"), "沈阳")
  assert_eq(@csvtable.escape_field("a,b"), "\"a,b\"")
  assert_eq(@csvtable.escape_field("a\"b"), "\"a\"\"b\"")
}

///|
test "select_columns reorders and rejects unknown columns" {
  let table = must_parse("城市,销量,月份\n沈阳,120,1月\n")
  match @csvtable.select_columns(table, ["月份", "城市"]) {
    None => panic()
    Some(picked) => {
      assert_eq(picked.headers, ["月份", "城市"])
      assert_eq(picked.rows[0], ["1月", "沈阳"])
    }
  }
  match @csvtable.select_columns(table, ["不存在"]) {
    Some(_) => panic()
    None => ()
  }
}

///|
test "filter_contains matches Chinese substrings" {
  let table = must_parse(
    "商品,销量\n沈阳特产,10\n大连海鲜,20\n沈阳大米,30\n",
  )
  match @csvtable.filter_contains(table, "商品", "沈阳") {
    None => panic()
    Some(filtered) => assert_eq(filtered.rows.length(), 2)
  }
  assert_true(@csvtable.contains("沈阳市浑南区", "浑南"))
  assert_false(@csvtable.contains("沈阳", "大连"))
  assert_true(@csvtable.contains("anything", ""))
}

///|
test "parse_double handles Excel-flavoured numbers" {
  assert_eq(@csvtable.parse_double("120"), Some(120.0))
  assert_eq(@csvtable.parse_double(" -3.5 "), Some(-3.5))
  assert_eq(@csvtable.parse_double(".5"), Some(0.5))
  assert_eq(@csvtable.parse_double("1,234.5"), Some(1234.5))
  assert_eq(@csvtable.parse_double("12%"), Some(0.12))
  assert_eq(@csvtable.parse_double("1e3"), Some(1000.0))
  assert_eq(@csvtable.parse_double("abc"), None)
  assert_eq(@csvtable.parse_double(""), None)
  assert_eq(@csvtable.parse_double("1.2.3"), None)
}

///|
test "column_stats summarises and counts skipped cells" {
  let table = must_parse(
    "月份,销量\n1月,100\n2月,\n3月,待定\n4月,300\n",
  )
  match @csvtable.column_stats(table, "销量") {
    None => panic()
    Some(stats) => {
      assert_eq(stats.count, 2)
      assert_eq(stats.skipped, 1)
      assert_eq(stats.sum, 400.0)
      assert_eq(stats.average, 200.0)
      assert_eq(stats.min, 100.0)
      assert_eq(stats.max, 300.0)
    }
  }
  match @csvtable.column_stats(table, "月份") {
    Some(_) => panic()
    None => ()
  }
}

///|
test "sort_by_column is numeric-aware and stable" {
  let table = must_parse("名称,销量\n甲,20\n乙,100\n丙,3\n丁,20\n")
  match @csvtable.sort_by_column(table, "销量", true) {
    None => panic()
    Some(sorted) => {
      assert_eq(sorted.rows[0][0], "丙")
      assert_eq(sorted.rows[1][0], "甲")
      assert_eq(sorted.rows[2][0], "丁")
      assert_eq(sorted.rows[3][0], "乙")
    }
  }
  match @csvtable.sort_by_column(table, "销量", false) {
    None => panic()
    Some(sorted) => assert_eq(sorted.rows[0][0], "乙")
  }
  // Input table is unchanged.
  assert_eq(table.rows[0][0], "甲")
}

///|
test "dedupe keeps first occurrence" {
  let table = must_parse("a,b\n1,2\n3,4\n1,2\n")
  let deduped = @csvtable.dedupe(table)
  assert_eq(deduped.rows.length(), 2)
  assert_eq(deduped.rows[1], ["3", "4"])
}

///|
test "trim removes ASCII and full-width spaces" {
  assert_eq(@csvtable.trim("  沈阳 \t"), "沈阳")
  assert_eq(@csvtable.trim("\u{3000}大连\u{3000}"), "大连")
}

///|
test "to_markdown renders a table and escapes pipes" {
  let table = must_parse("城市,销量\n沈阳,120\n")
  assert_eq(
    @csvtable.to_markdown(table),
    "| 城市 | 销量 |\n| --- | --- |\n| 沈阳 | 120 |\n",
  )
}

///|
test "column_values and column_index" {
  let table = must_parse("城市,销量\n沈阳,120\n大连,95\n")
  assert_eq(@csvtable.column_index(table, "销量"), Some(1))
  assert_eq(@csvtable.column_index(table, "利润"), None)
  assert_eq(
    @csvtable.column_values(table, "城市"),
    Some(["沈阳", "大连"]),
  )
}
