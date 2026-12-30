///|
/// csvtable: a small, dependency-free CSV table library in MoonBit.
///
/// It parses RFC 4180 style CSV (quoted fields, escaped quotes `""`,
/// embedded commas and newlines, CRLF or LF line endings, optional UTF-8
/// BOM as produced by Excel), and offers the handful of operations people
/// reach for first when cleaning a spreadsheet export: select columns,
/// filter rows, sort, de-duplicate, and summarise a numeric column.
/// Chinese (and any other Unicode) text is handled as-is.

///|
/// A parsed CSV document: one header row plus zero or more data rows.
/// Short rows are padded with empty strings so every row has at least
/// `headers.length()` cells.
pub(all) struct Table {
  headers : Array[String]
  rows : Array[Array[String]]
}

///|
/// Summary of one numeric column. `skipped` counts non-empty cells that
/// could not be parsed as numbers; empty cells are ignored entirely.
pub(all) struct ColumnStats {
  count : Int32
  skipped : Int32
  sum : Double
  average : Double
  min : Double
  max : Double
}

///|
/// Trim ASCII spaces, tabs and line breaks from both ends of a string.
/// Full-width spaces (U+3000), common in Chinese text, are trimmed too.
pub fn trim(s : String) -> String {
  let chars = s.to_array()
  let mut start = 0
  let mut end = chars.length()
  while start < end && is_blank(chars[start]) {
    start = start + 1
  }
  while end > start && is_blank(chars[end - 1]) {
    end = end - 1
  }
  let buf = StringBuilder()
  let mut i = start
  while i < end {
    buf.write_char(chars[i])
    i = i + 1
  }
  buf.to_string()
}

///|
fn is_blank(c : Char) -> Bool {
  c == ' ' || c == '\t' || c == '\r' || c == '\n' || c.to_int() == 12288
}

///|
/// Parse CSV text into a `Table`.
///
/// Returns `Err(message)` only for an unterminated quoted field; other
/// irregularities (blank lines, short rows, a leading BOM) are tolerated.
pub fn parse(text : String) -> Result[Table, String] {
  let chars = text.to_array()
  let n = chars.length()
  let mut i = 0
  // Strip a UTF-8 BOM (Excel writes one) if present.
  if n > 0 && chars[0].to_int() == 65279 {
    i = 1
  }
  let records : Array[Array[String]] = []
  let mut row : Array[String] = []
  let field = StringBuilder()
  let mut in_quotes = false
  let mut field_started = false
  let mut record_started = false
  while i < n {
    let c = chars[i]
    if in_quotes {
      if c == '"' {
        if i + 1 < n && chars[i + 1] == '"' {
          field.write_char('"')
          i = i + 2
        } else {
          in_quotes = false
          i = i + 1
        }
      } else {
        field.write_char(c)
        i = i + 1
      }
    } else if c == '"' && !field_started {
      in_quotes = true
      field_started = true
      record_started = true
      i = i + 1
    } else if c == ',' {
      row.push(field.to_string())
      field.reset()
      field_started = false
      record_started = true
      i = i + 1
    } else if c == '\r' || c == '\n' {
      // Treat CRLF as one line break.
      if c == '\r' && i + 1 < n && chars[i + 1] == '\n' {
        i = i + 1
      }
      row.push(field.to_string())
      field.reset()
      field_started = false
      if record_started || row.length() > 1 || row[0] != "" {
        records.push(row)
      }
      row = []
      record_started = false
      i = i + 1
    } else {
      field.write_char(c)
      field_started = true
      record_started = true
      i = i + 1
    }
  }
  if in_quotes {
    return Err("unterminated quoted field")
  }
  if record_started || field_started || row.length() > 0 {
    row.push(field.to_string())
    records.push(row)
  }
  if records.length() == 0 {
    return Ok({ headers: [], rows: [], })
  }
  let headers = records[0]
  let rows : Array[Array[String]] = []
  let mut r = 1
  while r < records.length() {
    let cells = records[r]
    while cells.length() < headers.length() {
      cells.push("")
    }
    rows.push(cells)
    r = r + 1
  }
  Ok({ headers, rows, })
}

///|
/// Escape one field for CSV output, quoting it when it contains a comma,
/// a quote, or a line break. Quotes inside are doubled (RFC 4180).
pub fn escape_field(s : String) -> String {
  let chars = s.to_array()
  let mut needs_quotes = false
  for c in chars {
    if c == ',' || c == '"' || c == '\n' || c == '\r' {
      needs_quotes = true
    }
  }
  if !needs_quotes {
    return s
  }
  let buf = StringBuilder()
  buf.write_char('"')
  for c in chars {
    if c == '"' {
      buf.write_char('"')
    }
    buf.write_char(c)
  }
  buf.write_char('"')
  buf.to_string()
}

///|
/// Serialise a table back to CSV text (LF line endings, trailing newline).
/// `parse(to_csv(t))` round-trips for any table produced by `parse`.
pub fn to_csv(table : Table) -> String {
  let buf = StringBuilder()
  write_record(buf, table.headers)
  for row in table.rows {
    write_record(buf, row)
  }
  buf.to_string()
}

///|
fn write_record(buf : StringBuilder, cells : Array[String]) -> Unit {
  let mut i = 0
  while i < cells.length() {
    if i > 0 {
      buf.write_char(',')
    }
    buf.write_string(escape_field(cells[i]))
    i = i + 1
  }
  buf.write_char('\n')
}

///|
/// Render the table as a Markdown table, handy for pasting a cleaned-up
/// spreadsheet into a report. `|` inside cells is escaped as `\|`.
pub fn to_markdown(table : Table) -> String {
  if table.headers.length() == 0 {
    return ""
  }
  let buf = StringBuilder()
  write_markdown_row(buf, table.headers)
  buf.write_string("|")
  for _ in table.headers {
    buf.write_string(" --- |")
  }
  buf.write_char('\n')
  for row in table.rows {
    write_markdown_row(buf, row)
  }
  buf.to_string()
}

///|
fn write_markdown_row(buf : StringBuilder, cells : Array[String]) -> Unit {
  buf.write_string("|")
  for cell in cells {
    buf.write_string(" ")
    for c in cell.to_array() {
      if c == '|' {
        buf.write_char('\\')
      }
      if c == '\n' || c == '\r' {
        buf.write_string("<br>")
      } else {
        buf.write_char(c)
      }
    }
    buf.write_string(" |")
  }
  buf.write_char('\n')
}

///|
/// Index of a column by header name (exact match after trimming the
/// header), or `None` when there is no such column.
pub fn column_index(table : Table, name : String) -> Int32? {
  let mut i = 0
  while i < table.headers.length() {
    if trim(table.headers[i]) == name {
      return Some(i)
    }
    i = i + 1
  }
  None
}

///|
/// All values of one column, top to bottom. `None` if the column
/// does not exist.
pub fn column_values(table : Table, name : String) -> Array[String]? {
  match column_index(table, name) {
    None => None
    Some(idx) => {
      let values : Array[String] = []
      for row in table.rows {
        values.push(cell_at(row, idx))
      }
      Some(values)
    }
  }
}

///|
fn cell_at(row : Array[String], idx : Int32) -> String {
  if idx >= 0 && idx < row.length() {
    row[idx]
  } else {
    ""
  }
}

///|
/// Keep only the named columns, in the order given. Returns `None`
/// when any requested column is missing, so typos fail loudly.
pub fn select_columns(table : Table, names : Array[String]) -> Table? {
  let indexes : Array[Int32] = []
  for name in names {
    match column_index(table, name) {
      None => return None
      Some(idx) => indexes.push(idx)
    }
  }
  let rows : Array[Array[String]] = []
  for row in table.rows {
    let cells : Array[String] = []
    for idx in indexes {
      cells.push(cell_at(row, idx))
    }
    rows.push(cells)
  }
  Some({ headers: names.copy(), rows, })
}

///|
/// True when `haystack` contains `needle` as a substring. An empty
/// needle matches everything.
pub fn contains(haystack : String, needle : String) -> Bool {
  let h = haystack.to_array()
  let n = needle.to_array()
  if n.length() == 0 {
    return true
  }
  if n.length() > h.length() {
    return false
  }
  let mut i = 0
  while i + n.length() <= h.length() {
    let mut j = 0
    let mut matched = true
    while j < n.length() {
      if h[i + j] != n[j] {
        matched = false
        j = n.length()
      } else {
        j = j + 1
      }
    }
    if matched {
      return true
    }
    i = i + 1
  }
  false
}

///|
/// Keep the rows whose `column` cell contains `keyword` (substring
/// match, so it works naturally for Chinese text). `None` when the
/// column does not exist.
pub fn filter_contains(
  table : Table,
  column : String,
  keyword : String,
) -> Table? {
  match column_index(table, column) {
    None => None
    Some(idx) => {
      let rows : Array[Array[String]] = []
      for row in table.rows {
        if contains(cell_at(row, idx), keyword) {
          rows.push(row)
        }
      }
      Some({ headers: table.headers, rows, })
    }
  }
}

///|
/// Parse a decimal number strictly: optional sign, digits with an
/// optional fraction and exponent (`12`, `-3.5`, `.5`, `1e3`).
/// Thousands separators and a trailing `%` are accepted because Excel
/// exports them (`1,234.5` arrives quoted, `12%` becomes `0.12`).
/// Anything else is `None`.
pub fn parse_double(raw : String) -> Double? {
  let mut s = trim(raw)
  let mut scale = 1.0
  let chars0 = s.to_array()
  if chars0.length() > 0 && chars0[chars0.length() - 1] == '%' {
    scale = 0.01
    s = trim(drop_last(s))
  }
  // Remove thousands separators.
  let cleaned = StringBuilder()
  for c in s.to_array() {
    if c != ',' {
      cleaned.write_char(c)
    }
  }
  let chars = cleaned.to_string().to_array()
  let n = chars.length()
  if n == 0 {
    return None
  }
  let mut i = 0
  let mut sign = 1.0
  if chars[i] == '-' || chars[i] == '+' {
    if chars[i] == '-' {
      sign = -1.0
    }
    i = i + 1
  }
  let mut value = 0.0
  let mut digits = 0
  while i < n && is_digit(chars[i]) {
    value = value * 10.0 + (chars[i].to_int() - 48).to_double()
    digits = digits + 1
    i = i + 1
  }
  if i < n && chars[i] == '.' {
    i = i + 1
    let mut place = 0.1
    while i < n && is_digit(chars[i]) {
      value = value + (chars[i].to_int() - 48).to_double() * place
      place = place / 10.0
      digits = digits + 1
      i = i + 1
    }
  }
  if digits == 0 {
    return None
  }
  if i < n && (chars[i] == 'e' || chars[i] == 'E') {
    i = i + 1
    let mut exp_sign = 1
    if i < n && (chars[i] == '-' || chars[i] == '+') {
      if chars[i] == '-' {
        exp_sign = -1
      }
      i = i + 1
    }
    let mut exp = 0
    let mut exp_digits = 0
    while i < n && is_digit(chars[i]) {
      exp = exp * 10 + (chars[i].to_int() - 48)
      exp_digits = exp_digits + 1
      i = i + 1
    }
    if exp_digits == 0 {
      return None
    }
    let mut k = 0
    while k < exp {
      if exp_sign > 0 {
        value = value * 10.0
      } else {
        value = value / 10.0
      }
      k = k + 1
    }
  }
  if i != n {
    return None
  }
  Some(sign * value * scale)
}

///|
fn is_digit(c : Char) -> Bool {
  c >= '0' && c <= '9'
}

///|
fn drop_last(s : String) -> String {
  let chars = s.to_array()
  let buf = StringBuilder()
  let mut i = 0
  while i + 1 < chars.length() {
    buf.write_char(chars[i])
    i = i + 1
  }
  buf.to_string()
}

///|
/// Count / sum / average / min / max of a numeric column. Empty cells
/// are ignored; non-numeric non-empty cells are counted in `skipped`.
/// `None` when the column does not exist or has no numeric cells.
pub fn column_stats(table : Table, column : String) -> ColumnStats? {
  match column_values(table, column) {
    None => None
    Some(values) => {
      let mut count = 0
      let mut skipped = 0
      let mut sum = 0.0
      let mut min = 0.0
      let mut max = 0.0
      for raw in values {
        if trim(raw) == "" {
          continue
        }
        match parse_double(raw) {
          None => skipped = skipped + 1
          Some(v) => {
            if count == 0 || v < min {
              min = v
            }
            if count == 0 || v > max {
              max = v
            }
            count = count + 1
            sum = sum + v
          }
        }
      }
      if count == 0 {
        None
      } else {
        Some({
          count,
          skipped,
          sum,
          average: sum / count.to_double(),
          min,
          max,
        })
      }
    }
  }
}

///|
/// Compare two cell strings: numerically when both parse as numbers,
/// otherwise by Unicode code point. Returns a negative number, zero,
/// or a positive number, like `compare`.
pub fn compare_cells(a : String, b : String) -> Int32 {
  match (parse_double(a), parse_double(b)) {
    (Some(x), Some(y)) => if x < y { -1 } else if x > y { 1 } else { 0 }
    _ => compare_strings(a, b)
  }
}

///|
fn compare_strings(a : String, b : String) -> Int32 {
  let ac = a.to_array()
  let bc = b.to_array()
  let mut i = 0
  while i < ac.length() && i < bc.length() {
    if ac[i] != bc[i] {
      if ac[i].to_int() < bc[i].to_int() {
        return -1
      } else {
        return 1
      }
    }
    i = i + 1
  }
  if ac.length() < bc.length() {
    -1
  } else if ac.length() > bc.length() {
    1
  } else {
    0
  }
}

///|
/// Sort rows by one column (numeric-aware, stable). The input table
/// is not modified. `None` when the column does not exist.
pub fn sort_by_column(
  table : Table,
  column : String,
  ascending : Bool,
) -> Table? {
  match column_index(table, column) {
    None => None
    Some(idx) => {
      let rows = table.rows.copy()
      // Insertion sort: stable, and plenty for spreadsheet-sized data.
      let mut i = 1
      while i < rows.length() {
        let current = rows[i]
        let mut j = i - 1
        let mut shifting = true
        while j >= 0 && shifting {
          let cmp = compare_cells(cell_at(rows[j], idx), cell_at(current, idx))
          let out_of_order = if ascending { cmp > 0 } else { cmp < 0 }
          if out_of_order {
            rows[j + 1] = rows[j]
            j = j - 1
          } else {
            shifting = false
          }
        }
        rows[j + 1] = current
        i = i + 1
      }
      Some({ headers: table.headers, rows, })
    }
  }
}

///|
/// Remove duplicate rows, keeping the first occurrence of each.
pub fn dedupe(table : Table) -> Table {
  let rows : Array[Array[String]] = []
  for row in table.rows {
    let mut seen = false
    for kept in rows {
      if rows_equal(kept, row) {
        seen = true
      }
    }
    if !seen {
      rows.push(row)
    }
  }
  { headers: table.headers, rows, }
}

///|
fn rows_equal(a : Array[String], b : Array[String]) -> Bool {
  if a.length() != b.length() {
    return false
  }
  let mut i = 0
  while i < a.length() {
    if a[i] != b[i] {
      return false
    }
    i = i + 1
  }
  true
}
