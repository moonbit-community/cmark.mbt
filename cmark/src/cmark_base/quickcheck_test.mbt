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

///|
#derive(Debug, Shrink)
struct ValidTextLoc {
  first_ccode : Int32
  len : Int32
  first_line_num : Int32
  line_delta : Int32
}

///|
impl @quickcheck.Arbitrary for ValidTextLoc with fn arbitrary(_size, rs) {
  {
    first_ccode: rs.next_uint(limit=500).reinterpret_as_int(),
    len: rs.next_uint(limit=200).reinterpret_as_int(),
    first_line_num: rs.next_uint(limit=100).reinterpret_as_int() + 1,
    line_delta: rs.next_uint(limit=20).reinterpret_as_int(),
  }
}

///|
fn ValidTextLoc::to_loc(self : ValidTextLoc) -> @cmark_base.TextLoc {
  let first = if self.first_ccode < 0 { 0 } else { self.first_ccode }
  let len = if self.len < 0 { 0 } else { self.len }
  let last = first + len
  let l1 = if self.first_line_num < 1 { 1 } else { self.first_line_num }
  let dl = if self.line_delta < 0 { 0 } else { self.line_delta }
  {
    file: "test.md",
    first_ccode: first,
    last_ccode: last,
    first_line: LinePos(l1, first),
    last_line: LinePos(l1 + dl, last),
  }
}

///|
test "quickcheck: TextLoc algebra (span, to_first, to_last, after, reloc, JSON)" {
  @quickcheck.check(
    (pair : (ValidTextLoc, ValidTextLoc)) => {
      let a = pair.0.to_loc()
      let b = pair.1.to_loc()
      // span idempotence, commutativity (on bounds), and containment
      let aa = a.span(a)
      let ab = a.span(b)
      let ba = b.span(a)
      guard aa == a else { return false }
      guard ab.first_ccode == ba.first_ccode && ab.last_ccode == ba.last_ccode else {
        return false
      }
      guard ab.first_ccode <= a.first_ccode &&
        ab.first_ccode <= b.first_ccode &&
        ab.last_ccode >= a.last_ccode &&
        ab.last_ccode >= b.last_ccode else {
        return false
      }
      // to_first / to_last stay within [first_ccode, last_ccode]
      let f = a.to_first()
      let l = a.to_last()
      guard f.first_ccode == a.first_ccode && f.last_ccode == a.first_ccode else {
        return false
      }
      guard l.first_ccode == a.last_ccode && l.last_ccode == a.last_ccode else {
        return false
      }
      // after() is an empty location immediately following a.last_ccode
      let aft = a.after()
      guard aft.is_empty() &&
        aft.first_ccode == a.last_ccode + 1 &&
        aft.last_ccode == a.last_ccode &&
        aft.first_line == a.last_line &&
        aft.last_line == a.last_line else {
        return false
      }
      // reloc starts at a and ends at b
      let rel = a.reloc(b)
      guard rel.first_ccode == a.first_ccode && rel.last_ccode == b.last_ccode else {
        return false
      }
      // JSON round-trip
      let json = @json.ToJson::to_json(a)
      let decoded : @cmark_base.TextLoc = @json.from_json(json) catch {
        _ => return false
      }
      decoded == a
    },
    count=300,
    seed=20260520,
  )
}

///|
test "quickcheck: Meta comparison is a total order and distinguishes none vs new" {
  @quickcheck.check(
    (triple : (ValidTextLoc, ValidTextLoc, ValidTextLoc)) => {
      let m1 = @cmark_base.Meta::new(loc=triple.0.to_loc())
      let m2 = @cmark_base.Meta::new(loc=triple.1.to_loc())
      let m3 = @cmark_base.Meta::new(loc=triple.2.to_loc())
      let none_meta = @cmark_base.Meta::none()
      guard none_meta.is_none() && !m1.is_none() else { return false }
      // Reflexivity
      guard m1 == m1 && m1.compare(m1) == 0 else { return false }
      // Antisymmetry
      let c12 = m1.compare(m2)
      let c21 = m2.compare(m1)
      guard (c12 == 0) == (c21 == 0) &&
        (c12 < 0) == (c21 > 0) &&
        (c12 == 0) == (m1 == m2) else {
        return false
      }
      // Transitivity
      let c23 = m2.compare(m3)
      let c13 = m1.compare(m3)
      if c12 <= 0 && c23 <= 0 && c13 > 0 {
        return false
      }
      if c12 >= 0 && c23 >= 0 && c13 < 0 {
        return false
      }
      true
    },
    count=250,
    seed=20260522,
  )
}

///|
#derive(Debug, Shrink)
struct ListTypeCase {
  kind : Int32
  start : Int32
}

///|
impl @quickcheck.Arbitrary for ListTypeCase with fn arbitrary(_size, rs) {
  {
    kind: rs.next_uint(limit=5).reinterpret_as_int(),
    start: rs.next_uint(limit=100).reinterpret_as_int(),
  }
}

///|
fn ListTypeCase::to_list_type(self : ListTypeCase) -> @cmark_base.ListType {
  let k = (if self.kind < 0 { -self.kind } else { self.kind }) % 5
  let s = if self.start < 0 { 0 } else { self.start }
  match k {
    0 => Unordered('-')
    1 => Unordered('+')
    2 => Unordered('*')
    3 => Ordered(s, '.')
    _ => Ordered(s, ')')
  }
}

///|
test "quickcheck: ListType::is_same_type is an equivalence relation" {
  @quickcheck.check(
    (triple : (ListTypeCase, ListTypeCase, ListTypeCase)) => {
      let a = triple.0.to_list_type()
      let b = triple.1.to_list_type()
      let c = triple.2.to_list_type()
      let refl = a.is_same_type(a)
      let sym = a.is_same_type(b) == b.is_same_type(a)
      let trans = !(a.is_same_type(b) && b.is_same_type(c)) || a.is_same_type(c)
      refl && sym && trans
    },
    count=250,
    seed=20260523,
  )
}

///|
test "quickcheck: cmark_base LineType classifiers satisfy semantic postconditions" {
  @quickcheck.check(
    (input : ScannerInput) => {
      let (s, start, last) = input.as_slice()
      if last < start {
        return true
      }
      match @cmark_base.LineType::atx_heading(s, last~, start~) {
        AtxHeadingLine(level, after_open, first, h_last) =>
          if !(level >= 1 &&
            level <= 6 &&
            start <= after_open &&
            after_open <= first &&
            first <= h_last + 1 &&
            h_last <= last) {
            return false
          }
        Nomatch => ()
        _ => return false
      }
      match @cmark_base.LineType::fenced_code_block_start(s, last~, start~) {
        FencedCodeBlockLine(open_first, open_last, info) => {
          let fence_len = open_last - open_first + 1
          guard start <= open_first && open_last <= last && fence_len >= 3 else {
            return false
          }
          let ch = s[open_first]
          guard ch == '`' || ch == '~' else { return false }
          if info is Some((i_first, i_last)) {
            guard open_last < i_first && i_first <= i_last && i_last <= last else {
              return false
            }
            if ch == '`' {
              for k = i_first; k <= i_last; k = k + 1 {
                if s[k] == '`' {
                  return false
                }
              }
            }
          }
        }
        Nomatch => ()
        _ => return false
      }
      match @cmark_base.LineType::setext_heading_underline(s, last~, start~) {
        SetextUnderlineLine(level, end_pos) =>
          if !((level == 1 || level == 2) && start <= end_pos && end_pos <= last) {
            return false
          }
        Nomatch => ()
        _ => return false
      }
      match @cmark_base.LineType::list_marker(s, last~, start~) {
        ListMarkerLine(ty, end_pos) => {
          guard start <= end_pos && end_pos <= last else { return false }
          match ty {
            Ordered(n, sep) =>
              if !(n >= 0 && n <= 999_999_999 && (sep == '.' || sep == ')')) {
                return false
              }
            Unordered(c) =>
              if !(c == '-' || c == '+' || c == '*') {
                return false
              }
          }
        }
        Nomatch => ()
        _ => return false
      }
      for fence in [('`', 3), ('`', 5), ('~', 3), ('~', 4)] {
        match
          @cmark_base.FencedCodeBlockContinue::new(s, fence~, last~, start~) {
          Close(c_first, c_last) =>
            if !(start <= c_first &&
              c_last <= last &&
              c_last - c_first + 1 >= fence.1) {
              return false
            }
          Code => ()
        }
      }
      true
    },
    count=400,
    seed=20260521,
  )
}

///|
let escape_fragments : Array[String] = [
  "a", "b", "\\", "\\\\", "\\\\\\", "|", "]", " ", "中", "🚀",
]

///|
#derive(Debug, Shrink)
struct EscapeScanInput {
  tokens : Array[String]
}

///|
impl @quickcheck.Arbitrary for EscapeScanInput with fn arbitrary(size, rs) {
  let max_len = if size < 1 { 1 } else if size > 14 { 14 } else { size }
  let len = rs
    .next_uint(limit=(max_len + 1).reinterpret_as_uint())
    .reinterpret_as_int()
  let tokens : Array[String] = []
  let pool = escape_fragments.length().reinterpret_as_uint()
  for _ in 0..<len {
    tokens.push(escape_fragments[rs.next_uint(limit=pool).reinterpret_as_int()])
  }
  { tokens, }
}

///|
test "quickcheck: first_non_escaped_char tracks backslash parity accurately" {
  @quickcheck.check(
    (input : EscapeScanInput) => {
      let s = input.tokens.join("")
      let n = s.length()
      if n == 0 {
        return @cmark_base.first_non_escaped_char('|', s, last=-1, start=0) == 0
      }
      for target in ['|', ']'] {
        let got = @cmark_base.first_non_escaped_char(
          target,
          s,
          last=n - 1,
          start=0,
        )
        let target_u16 = target.to_int().to_uint16()
        let mut expected = n
        for k = 0; k < n; k = k + 1 {
          if s[k] == target_u16 {
            let mut bs = 0
            let mut j = k - 1
            while j >= 0 && s[j] == '\\' {
              bs += 1
              j -= 1
            }
            if bs % 2 == 0 {
              expected = k
              break
            }
          }
        }
        if got != expected {
          return false
        }
      }
      true
    },
    count=300,
    seed=20260524,
  )
}

///|
let label_words : Array[String] = ["a", "foo", "Bar", "1", "中", "  "]

///|
#derive(Debug, Shrink)
struct MultilineLabelInput {
  lines : Array[String]
  trailing_nl : Bool
}

///|
impl @quickcheck.Arbitrary for MultilineLabelInput with fn arbitrary(size, rs) {
  let max_lines = if size < 1 { 1 } else if size > 4 { 4 } else { size }
  let n = rs
    .next_uint(limit=max_lines.reinterpret_as_uint())
    .reinterpret_as_int() +
    1
  let lines : Array[String] = []
  let pool = label_words.length().reinterpret_as_uint()
  for _ in 0..<n {
    lines.push(label_words[rs.next_uint(limit=pool).reinterpret_as_int()])
  }
  { lines, trailing_nl: rs.next_uint(limit=2) == 0, }
}

///|
test "quickcheck: link_label handles multiline 1-char lines and never leaves leading/trailing spaces" {
  @quickcheck.check(
    (input : MultilineLabelInput) => {
      // Ensure every line has at least one non-blank char so the label is valid
      let clean_lines = input.lines.map(l => {
        let trimmed = l
          .replace_all(old="[", new="")
          .replace_all(old="]", new="")
          .replace_all(old="\\", new="")
          .replace_all(old="\r", new="")
          .replace_all(old="\n", new="")
          .trim()
          .to_owned()
        if trimmed.is_empty() {
          "a"
        } else {
          trimmed
        }
      })
      if clean_lines.is_empty() {
        return true
      }
      let joined = clean_lines.join("\n")
      let s = if input.trailing_nl { "[\{joined}\n]" } else { "[\{joined}]" }
      let spans = build_line_spans(s)
      let idx : Ref[Int32] = Ref(1)
      let next_line : @cmark_base.NextLineFn[Ref[Int32]] = NextLineFn(st => {
        let i = st.val
        if i < spans.length() {
          st.val = i + 1
          Some(spans[i])
        } else {
          None
        }
      })
      let buf = StringBuilder()
      match
        @cmark_base.link_label(buf, next_line~, s, idx, line=spans[0], start=0) {
        Some((_, _, _, key)) =>
          !key.is_empty() && !key.has_prefix(" ") && !key.has_suffix(" ")
        None => false
      }
    },
    count=250,
    seed=20260525,
  )
}
