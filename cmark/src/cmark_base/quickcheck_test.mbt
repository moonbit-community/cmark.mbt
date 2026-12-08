///|
let scanner_fragments : Array[String] = [
  "a", "foo", "1", "123", " ", "  ", "    ", "\t", "\n", "\r\n", "\r", "#", "## ",
  "###", ">", "> ", "-", "--", "---", "***", "___", "+", "1.", "1)", "=", "===",
  "`", "``", "```", "```moonbit", "~~~", "|", "| a | b |", "| --- | :---: |", "[",
  "]", "[]", "[x]", "[X]", "[ ]", "[-]", "[^", "[^1]", "[^1]: ", "[^note]: ", "(",
  ")", "()", "<", ">", "<>", "<https://example.com>", "<user@example.com>", "<script>",
  "</script>", "<!--", "-->", "<?", "?>", "<![CDATA[", "]]>", "<!DOCTYPE>", "\\",
  "\\\\", "\\]", "\\)", "\"", "'", "title", ":", ";", "&amp;", "&#42;", "http://a.b/c",
  "javascript:alert(1)", "中文", "，", "。", "🚀", "\u{0000}",
]

///|
#derive(Debug, Shrink)
struct ScannerInput {
  tokens : Array[String]
  start_hint : Int32
  last_hint : Int32
}

///|
impl @quickcheck.Arbitrary for ScannerInput with fn arbitrary(size, rs) {
  let max_len = if size < 1 { 1 } else if size > 18 { 18 } else { size }
  let len = rs
    .next_uint(limit=(max_len + 1).reinterpret_as_uint())
    .reinterpret_as_int()
  let tokens : Array[String] = []
  let frag_count = scanner_fragments.length().reinterpret_as_uint()
  for _ in 0..<len {
    if rs.next_uint(limit=10) == 0 {
      tokens.push(@quickcheck.Arbitrary::arbitrary(4, rs))
    } else {
      let idx = rs.next_uint(limit=frag_count).reinterpret_as_int()
      tokens.push(scanner_fragments[idx])
    }
  }
  {
    tokens,
    start_hint: rs.next_positive_int(),
    last_hint: rs.next_positive_int(),
  }
}

///|
fn ScannerInput::as_slice(self : ScannerInput) -> (String, Int32, Int32) {
  let text = self.tokens.join("")
  let n = text.length()
  if n == 0 {
    return ("", 0, -1)
  }
  let a = self.start_hint % n
  let b = self.last_hint % n
  if a <= b {
    (text, a, b)
  } else {
    (text, b, a)
  }
}

///|
fn build_line_spans(s : String) -> Array[@cmark_base.LineSpan] {
  let spans : Array[@cmark_base.LineSpan] = []
  let n = s.length()
  let mut line_num = 1
  let mut first = 0
  let mut i = 0
  while i < n {
    let c = s.code_unit_at(i)
    if c == '\n' {
      spans.push({ pos: LinePos(line_num, first), first, last: i - 1, })
      line_num += 1
      i += 1
      first = i
    } else if c == '\r' {
      spans.push({ pos: LinePos(line_num, first), first, last: i - 1, })
      line_num += 1
      i += if i + 1 < n && s.code_unit_at(i + 1) == '\n' { 2 } else { 1 }
      first = i
    } else {
      i += 1
    }
  }
  spans.push({ pos: LinePos(line_num, first), first, last: n - 1, })
  spans
}

///|
test "quickcheck: cmark_base inline scanners respect bounds and never panic" {
  @quickcheck.check(
    (input : ScannerInput) => {
      let (s, start, last) = input.as_slice()
      if last < start {
        return true
      }
      if @cmark_base.autolink_uri(s, last~, start~) is Some(end) {
        guard start <= end && end <= last else { return false }
      }
      if @cmark_base.autolink_email(s, last~, start~) is Some(end) {
        guard start <= end && end <= last else { return false }
      }
      if @cmark_base.link_destination(s, last~, start~) is Some((_, first, end)) {
        guard start <= first && first <= end + 1 && end <= last else {
          return false
        }
      }
      if @cmark_base.ext_task_marker(s, last~, start~) is Some((_, end)) {
        guard start <= end && end <= last else { return false }
      }
      let nb = @cmark_base.first_non_blank(s, last~, start~)
      guard start <= nb && nb <= last + 1 else { return false }
      let lnb = @cmark_base.last_non_blank(s, first=start, start=last)
      guard start - 1 <= lnb && lnb <= last else { return false }
      let esc = @cmark_base.first_non_escaped_char(']', s, last~, start~)
      guard start <= esc && esc <= last + 1 else { return false }
      let run_end = @cmark_base.run_of(char='`', s, last~, start~)
      guard start - 1 <= run_end && run_end <= last else { return false }
      let drop_end = @cmark_base.rev_drop_spaces(s, first=start, start=last)
      guard start - 1 <= drop_end && drop_end <= last else { return false }
      ignore(@cmark_base.could_be_link_ref_definition(s, last~, start~))
      true
    },
    count=300,
    seed=20260401,
  )
}

///|
test "quickcheck: cmark_base line classifiers never panic on arbitrary slices" {
  @quickcheck.check(
    (input : ScannerInput) => {
      let (s, start, last) = input.as_slice()
      if last < start {
        return true
      }
      let buf = StringBuilder()
      ignore(@cmark_base.LineType::atx_heading(s, last~, start~))
      ignore(@cmark_base.LineType::fenced_code_block_start(s, last~, start~))
      ignore(@cmark_base.LineType::html_block_start(s, last~, start~))
      ignore(@cmark_base.LineType::list_marker(s, last~, start~))
      ignore(@cmark_base.LineType::setext_heading_underline(s, last~, start~))
      ignore(@cmark_base.LineType::thematic_break(s, last~, start~))
      ignore(@cmark_base.LineType::ext_table_row(s, last~, start~))
      ignore(
        @cmark_base.LineType::ext_footnote_label(
          buf,
          s,
          line_pos=LinePos(1, 0),
          last~,
          start~,
        ),
      )
      for
        cond in [
          @cmark_base.HtmlBlockEndCond::EndStr("-->"),
          EndCond1,
          EndBlank,
          EndBlank7,
        ] {
        ignore(
          @cmark_base.LineType::html_block_end(s, end_cond=cond, last~, start~),
        )
      }
      ignore(
        @cmark_base.FencedCodeBlockContinue::new(
          s,
          fence=('`', 3),
          last~,
          start~,
        ),
      )
      true
    },
    count=300,
    seed=20260402,
  )
}

///|
test "quickcheck: cmark_base multiline scanners never panic across line spans" {
  @quickcheck.check(
    (input : ScannerInput) => {
      let s = input.tokens.join("")
      let lines = build_line_spans(s)
      if lines.is_empty() {
        return true
      }
      let first_line = lines[0]
      let start = first_line.first
      let make_next = () => {
        let idx : Ref[Int32] = Ref(1)
        let next_fn : @cmark_base.NextLineFn[Ref[Int32]] = NextLineFn(state => {
          let i = state.val
          if i < lines.length() {
            state.val = i + 1
            Some(lines[i])
          } else {
            None
          }
        })
        (idx, next_fn)
      }
      let buf = StringBuilder()
      let (s1, f1) = make_next()
      ignore(
        @cmark_base.link_label(
          buf,
          next_line=f1,
          s,
          s1,
          line=first_line,
          start~,
        ),
      )
      let (s2, f2) = make_next()
      ignore(
        @cmark_base.link_title(next_line=f2, s, s2, line=first_line, start~),
      )
      let (s3, f3) = make_next()
      ignore(@cmark_base.raw_html(next_line=f3, s, s3, line=first_line, start~))
      let (s4, f4) = make_next()
      ignore(
        @cmark_base.first_non_blank_over_nl(
          next_line=f4,
          s,
          s4,
          line=first_line,
          start~,
        ),
      )
      true
    },
    count=250,
    seed=20260403,
  )
}
