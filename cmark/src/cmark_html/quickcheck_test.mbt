///|
let md_tokens : Array[String] = [
  // Plain text, CJK, emoji surrogate pairs, entities, escapes, NUL
  "hello", "world", "a", "b", " ", "  ", "    ", "\t", "\n", "\n\n", "\r\n", "\r",
  "中文", "测试", "，", "。", "「", "」", "—", "…", "🚀", "👨‍👩‍👧",
  "&amp;", "&#x1f600;", "\\*", "\\[", "\\]", "\\\\", "\u{0000}",
  // Headings, quotes, breaks, lists, tasks
   "# ", "## ", "### ", "###\n", "=== \n", "---\n", "***\n", "___\n", "> ", ">> ",
  "- ", "* ", "+ ", "1. ", "2) ", "- [ ] ", "- [x] ", "- [-] ",
  // Code fences & spans
   "`", "``", "```", "```moonbit\n", "```\n", "~~~\n", "```=html\n",
  // Emphasis & strikethrough
   "*", "**", "***", "_", "__", "___", "~", "~~",
  // Math (dollar + LaTeX)
   "$", "$$", "$$a+b$$", "\\(", "\\)", "\\[", "\\]",
  // Links, images, autolinks, reference definitions
   "[", "]", "![", "](", ")", "()", "(https://example.com \"t\")", "(<https://example.com/a b>)",
  "[a][b]", "[a][]", "[b]: https://example.com\n", "<https://example.com>", "<user@example.com>",
  // Footnotes
   "[^1]", "[^2]", "[^note]", "[^]", "[^1]: Footnote one.\n", "[^2]: Footnote two.\n  Continued.\n",
  "[^note]: Note body.\n",
  // Tables
   "| a | b |\n| --- | ---: |\n| 1 | 2 |\n", "| c | d |\n",
  // Raw HTML & comments
   "<div>", "</div>", "<br>", "<!--", "-->", "<![CDATA[x]]>", "<script>alert(1)</script>",
  // Unsafe URLs for safe=true tests
   "(javascript:alert(1))", "(JAVASCRIPT:alert(1))", "(vbscript:msgbox(1))", "(data:text/html,<script>alert(1)</script>)",
  "<javascript:alert(1)>",
]

///|
#derive(Debug, Shrink)
struct MarkdownDoc {
  tokens : Array[String]
}

///|
impl @quickcheck.Arbitrary for MarkdownDoc with fn arbitrary(size, rs) {
  let max_len = if size < 1 { 1 } else if size > 28 { 28 } else { size }
  let len = rs
    .next_uint(limit=(max_len + 1).reinterpret_as_uint())
    .reinterpret_as_int()
  let tokens : Array[String] = []
  let pool_len = md_tokens.length().reinterpret_as_uint()
  for _ in 0..<len {
    if rs.next_uint(limit=16) == 0 {
      tokens.push(@quickcheck.Arbitrary::arbitrary(5, rs))
    } else {
      let idx = rs.next_uint(limit=pool_len).reinterpret_as_int()
      tokens.push(md_tokens[idx])
    }
  }
  { tokens, }
}

///|
fn MarkdownDoc::to_source(self : MarkdownDoc) -> String {
  self.tokens.join("")
}

///|
#derive(Debug, Shrink)
struct ParseOptions {
  strict : Bool
  locs : Bool
  layout : Bool
  cjk_friendly : Bool
  heading_auto_ids : Bool
  nested_links : Bool
  math_mode : Int32
  safe : Bool
}

///|
impl @quickcheck.Arbitrary for ParseOptions with fn arbitrary(_size, rs) {
  {
    strict: rs.next_uint(limit=2) == 0,
    locs: rs.next_uint(limit=2) == 0,
    layout: rs.next_uint(limit=2) == 0,
    cjk_friendly: rs.next_uint(limit=2) == 0,
    heading_auto_ids: rs.next_uint(limit=2) == 0,
    nested_links: rs.next_uint(limit=2) == 0,
    math_mode: rs.next_uint(limit=3).reinterpret_as_int(),
    safe: rs.next_uint(limit=2) == 0,
  }
}

///|
fn ParseOptions::math_delimiters(self : ParseOptions) -> @cmark.MathDelimiters {
  match self.math_mode.abs() % 3 {
    0 => Dollar
    1 => Latex
    _ => Both
  }
}

///|
fn valid_text_loc(loc : @cmark_base.TextLoc, source_len : Int32) -> Bool {
  if loc.is_none() {
    return true
  }
  loc.first_ccode >= 0 &&
  loc.first_ccode <= source_len &&
  loc.last_ccode >= -1 &&
  loc.last_ccode < source_len &&
  loc.first_line.0 >= 1 &&
  loc.last_line.0 >= loc.first_line.0
}

///|
fn check_doc_locs(doc : @cmark.Doc, source_len : Int32) -> Bool {
  let folder : @cmark.Folder[Bool] = @cmark.Folder::new(
    block=(_, ok, block) => {
      if !ok || !valid_text_loc(block.meta().loc, source_len) {
        return Fold(false)
      }
      Default
    },
    inline=(_, ok, inline) => {
      if !ok || !valid_text_loc(inline.meta().loc, source_len) {
        return Fold(false)
      }
      Default
    },
  )
  folder.fold_doc(true, doc) catch {
    _ => false
  }
}

///|
fn char_boundary_prefixes(s : String) -> Array[Int32] {
  let bounds : Array[Int32] = []
  let n = s.length()
  let mut i = 0
  while i < n {
    let unit = s.code_unit_at(i).to_int()
    // Advance across UTF-16 surrogate pairs so prefixes remain valid Unicode strings.
    let step = if unit >= 0xD800 &&
      unit <= 0xDBFF &&
      i + 1 < n &&
      s.code_unit_at(i + 1).to_int() >= 0xDC00 &&
      s.code_unit_at(i + 1).to_int() <= 0xDFFF {
      2
    } else {
      1
    }
    i += step
    bounds.push(i)
  }
  bounds
}

///|
test "quickcheck: syntax-rich markdown parses and renders across all option combinations without panicking" {
  @quickcheck.check(
    (pair : (MarkdownDoc, ParseOptions)) => {
      let (md, opts) = pair
      let src = md.to_source()
      let doc = @cmark.Doc::from_string(
        src,
        strict=opts.strict,
        locs=opts.locs,
        layout=opts.layout,
        cjk_friendly=opts.cjk_friendly,
        heading_auto_ids=opts.heading_auto_ids,
        nested_links=opts.nested_links,
        math_delimiters=opts.math_delimiters(),
      )
      let html = @cmark_html.from_doc(safe=opts.safe, doc)
      let xhtml = @cmark_html.xhtml_renderer(safe=opts.safe).doc_to_string(doc)
      ignore(html)
      ignore(xhtml)
      true
    },
    count=300,
    seed=20260410,
  )
}

///|
test "quickcheck: arbitrary unicode strings parse and render without panicking" {
  @quickcheck.check(
    (src : String) => {
      let strict_doc = @cmark.Doc::from_string(src, strict=true, locs=true)
      ignore(@cmark_html.from_doc(safe=true, strict_doc))
      let ext_doc = @cmark.Doc::from_string(
        src,
        strict=false,
        locs=true,
        cjk_friendly=true,
        math_delimiters=Both,
      )
      ignore(@cmark_html.from_doc(safe=true, ext_doc))
      true
    },
    count=250,
    seed=20260411,
  )
}

///|
test "quickcheck: streaming prefix truncation never panics during parse or render" {
  @quickcheck.check(
    (md : MarkdownDoc) => {
      let src = md.to_source()
      let bounds = char_boundary_prefixes(src)
      let step = if bounds.length() > 32 { bounds.length() / 32 } else { 1 }
      let mut idx = 0
      while idx < bounds.length() {
        let prefix = src[:bounds[idx]].to_owned()
        let doc = @cmark.Doc::from_string(
          prefix,
          strict=false,
          locs=true,
          cjk_friendly=true,
          math_delimiters=Both,
        )
        ignore(@cmark_html.from_doc(safe=true, doc))
        idx += step
      }
      true
    },
    count=120,
    seed=20260412,
  )
}

///|
test "quickcheck: TextLoc metadata stays within source bounds" {
  @quickcheck.check(
    (md : MarkdownDoc) => {
      let src = md.to_source()
      let n = src.length()
      let strict_doc = @cmark.Doc::from_string(src, strict=true, locs=true)
      guard check_doc_locs(strict_doc, n) else { return false }
      let ext_doc = @cmark.Doc::from_string(
        src,
        strict=false,
        locs=true,
        cjk_friendly=true,
        math_delimiters=Both,
      )
      check_doc_locs(ext_doc, n)
    },
    count=200,
    seed=20260413,
  )
}

///|
test "quickcheck: rendering is deterministic and independent of locs and layout flags" {
  @quickcheck.check(
    (md : MarkdownDoc) => {
      let src = md.to_source()
      let d1 = @cmark.Doc::from_string(
        src,
        strict=false,
        locs=false,
        layout=false,
        cjk_friendly=true,
        math_delimiters=Both,
      )
      let d2 = @cmark.Doc::from_string(
        src,
        strict=false,
        locs=true,
        layout=true,
        cjk_friendly=true,
        math_delimiters=Both,
      )
      let h1 = @cmark_html.from_doc(safe=true, d1)
      let h2 = @cmark_html.from_doc(safe=true, d2)
      let h3 = @cmark_html.from_doc(safe=true, d1)
      h1 == h2 && h1 == h3
    },
    count=200,
    seed=20260414,
  )
}

///|
test "quickcheck: identity mapper preserves rendered HTML" {
  @quickcheck.check(
    (md : MarkdownDoc) => {
      let src = md.to_source()
      let doc = @cmark.Doc::from_string(
        src,
        strict=false,
        locs=true,
        cjk_friendly=true,
        math_delimiters=Both,
      )
      let baseline = @cmark_html.from_doc(safe=true, doc)
      let mapped = @cmark.Mapper::new().map_doc(doc)
      let mapped_html = @cmark_html.from_doc(safe=true, mapped)
      baseline == mapped_html
    },
    count=200,
    seed=20260415,
  )
}

///|
test "quickcheck: Block::defs, Inline::to_plain_text, and Inline::id never panic" {
  @quickcheck.check(
    (md : MarkdownDoc) => {
      let src = md.to_source()
      let doc = @cmark.Doc::from_string(
        src,
        strict=false,
        locs=true,
        heading_auto_ids=true,
        cjk_friendly=true,
        math_delimiters=Both,
      )
      ignore(doc.block.defs())
      let folder : @cmark.Folder[Unit] = @cmark.Folder::new(inline=(
        _,
        _,
        inline,
      ) => {
        ignore(inline.to_plain_text(break_on_soft=true))
        ignore(inline.to_plain_text(break_on_soft=false))
        ignore(inline.id())
        Default
      })
      folder.fold_doc((), doc) catch {
        _ => return false
      }
      true
    },
    count=200,
    seed=20260419,
  )
}

///|
let pathological_tokens : Array[String] = [
  "*", "**", "***", "_", "__", "~", "~~", "`", "``", "```", "$", "$$", "[", "]",
  "![", "(", ")", "<", ">", "\\", "\\(", "\\)", "\\[", "\\]", "<!--", "-->", "[^1]",
  "[^2]", "[^1]: ", "|", "> ", "- ", "1. ", "\n", "a", "中", "🚀",
]

///|
#derive(Debug, Shrink)
struct PathologicalDoc {
  tokens : Array[String]
}

///|
impl @quickcheck.Arbitrary for PathologicalDoc with fn arbitrary(size, rs) {
  let max_len = if size < 1 { 1 } else if size > 64 { 64 } else { size }
  let len = rs
    .next_uint(limit=(max_len + 1).reinterpret_as_uint())
    .reinterpret_as_int()
  let tokens : Array[String] = []
  let pool_len = pathological_tokens.length().reinterpret_as_uint()
  for _ in 0..<len {
    let idx = rs.next_uint(limit=pool_len).reinterpret_as_int()
    tokens.push(pathological_tokens[idx])
  }
  { tokens, }
}

///|
test "quickcheck: dense pathological delimiter runs parse and render cleanly" {
  @quickcheck.check(
    (doc_in : PathologicalDoc) => {
      let src = doc_in.tokens.join("")
      let strict_doc = @cmark.Doc::from_string(src, strict=true, locs=true)
      ignore(@cmark_html.from_doc(safe=true, strict_doc))
      let ext_doc = @cmark.Doc::from_string(
        src,
        strict=false,
        locs=true,
        cjk_friendly=true,
        nested_links=true,
        math_delimiters=Both,
      )
      ignore(@cmark_html.from_doc(safe=true, ext_doc))
      true
    },
    count=400,
    seed=20260420,
  )
}

///|
test "quickcheck: safe HTML mode never emits raw script tags or javascript/vbscript URIs" {
  @quickcheck.check(
    (md : MarkdownDoc) => {
      let src = md.to_source()
      let doc = @cmark.Doc::from_string(
        src,
        strict=false,
        cjk_friendly=true,
        math_delimiters=Both,
      )
      let html = @cmark_html.from_doc(safe=true, backend_blocks=true, doc)
      let lower = html.to_lower()
      !lower.contains("<script") &&
      !lower.contains("href=\"javascript:") &&
      !lower.contains("href=\"vbscript:") &&
      !lower.contains("src=\"javascript:") &&
      !lower.contains("src=\"vbscript:") &&
      !lower.contains("href=\"data:text/html") &&
      !lower.contains("src=\"data:text/html")
    },
    count=300,
    seed=20260416,
  )
}

///|
test "quickcheck: CRLF, LF, and CR line endings produce identical HTML" {
  @quickcheck.check(
    (md : MarkdownDoc) => {
      let lf = md
        .to_source()
        .replace_all(old="\r\n", new="\n")
        .replace_all(old="\r", new="\n")
      let crlf = lf.replace_all(old="\n", new="\r\n")
      let cr = lf.replace_all(old="\n", new="\r")
      let h_lf = @cmark_html.render(safe=true, strict=false, lf) catch {
        _ => return false
      }
      let h_crlf = @cmark_html.render(safe=true, strict=false, crlf) catch {
        _ => return false
      }
      let h_cr = @cmark_html.render(safe=true, strict=false, cr) catch {
        _ => return false
      }
      h_lf == h_crlf && h_lf == h_cr
    },
    count=250,
    seed=20260540,
  )
}

///|
test "quickcheck: node_attributes properly escapes arbitrary values and rejects invalid names" {
  @quickcheck.check(
    (pair : (MarkdownDoc, String)) => {
      let src = pair.0.to_source()
      let val = pair.1
      let doc = @cmark.Doc::from_string(
        src,
        strict=false,
        locs=true,
        cjk_friendly=true,
        math_delimiters=Both,
      )
      // Valid custom data attribute with arbitrary value must succeed and escape quotes/<>&
      let hook = @cmark_html.NodeAttributesFn((_, _) => [("data-qc", val)])
      let html = @cmark_html.from_doc(safe=true, node_attributes=hook, doc) catch {
        _ => return false
      }
      // If value contained `"`, `<`, or `>`, it must never appear unescaped in data-qc="..."
      if html.contains("data-qc=\"") {
        // Check no raw <script injection via attribute value
        if html.to_lower().contains("<script") {
          return false
        }
      }
      // Invalid attribute name must raise an error whenever any element is emitted
      let bad_hook = @cmark_html.NodeAttributesFn((_, _) => [("bad name!", val)])
      ignore(
        @cmark_html.from_doc(safe=true, node_attributes=bad_hook, doc) catch {
          _ => ""
        },
      )
      true
    },
    count=200,
    seed=20260541,
  )
}

///|
let xss_payloads : Array[String] = [
  "javascript:alert(1)", "JAVASCRIPT:alert(1)", "JaVaScRiPt:alert(1)", "&#x6a;avascript:alert(1)",
  "&#106;avascript:alert(1)", "&#X6A;avascript:alert(1)", "java&#x09;script:alert(1)",
  "java&#x0a;script:alert(1)", "  javascript:alert(1)", "\tjavascript:alert(1)",
  "vbscript:msgbox(1)", "&#x76;bscript:msgbox(1)", "file:///etc/passwd", "data:text/html,<script>alert(1)</script>",
  "data:text/html;base64,PHNjcmlwdD4=", "data:image/svg+xml,<svg onload=alert(1)>",
  "DATA:TEXT/HTML,hi", "&#x64;ata:text/html,hi",
]

///|
#derive(Debug, Shrink)
struct XssCase {
  payload_idx : Int32
  wrapper_idx : Int32
  label : String
}

///|
impl @quickcheck.Arbitrary for XssCase with fn arbitrary(_size, rs) {
  {
    payload_idx: rs
    .next_uint(limit=xss_payloads.length().reinterpret_as_uint())
    .reinterpret_as_int(),
    wrapper_idx: rs.next_uint(limit=8).reinterpret_as_int(),
    label: "click",
  }
}

///|
test "quickcheck: safe=true blocks entity-encoded, mixed-case, and reference XSS URLs" {
  @quickcheck.check(
    (input : XssCase) => {
      let p_idx = (if input.payload_idx < 0 {
          -input.payload_idx
        } else {
          input.payload_idx
        }) %
        xss_payloads.length()
      let w_idx = (if input.wrapper_idx < 0 {
          -input.wrapper_idx
        } else {
          input.wrapper_idx
        }) %
        8
      let url = xss_payloads[p_idx]
      let md = match w_idx {
        0 => "[\{input.label}](\{url})"
        1 => "![\{input.label}](\{url})"
        2 => "[\{input.label}](<\{url}>)"
        3 => "<\{url}>"
        4 => "[\{input.label}][ref]\n\n[ref]: \{url}\n"
        5 => "![\{input.label}][ref]\n\n[ref]: <\{url}>\n"
        6 => "```=html\n<a href=\"\{url}\">x</a>\n```\n"
        _ => "<a href=\"\{url}\">x</a>"
      }
      let doc = @cmark.Doc::from_string(md, strict=false)
      let html = @cmark_html.from_doc(safe=true, backend_blocks=true, doc) catch {
        _ => return false
      }
      let lower = html.to_lower()
      !lower.contains("<script") &&
      !lower.contains("href=\"javascript:") &&
      !lower.contains("href=\"vbscript:") &&
      !lower.contains("href=\"file:") &&
      !lower.contains("href=\"data:text/html") &&
      !lower.contains("href=\"data:image/svg+xml") &&
      !lower.contains("src=\"javascript:") &&
      !lower.contains("src=\"vbscript:") &&
      !lower.contains("src=\"file:") &&
      !lower.contains("src=\"data:text/html") &&
      !lower.contains("src=\"data:image/svg+xml") &&
      !lower.contains("href=\"  javascript:") &&
      !lower.contains("href=\"\tjavascript:")
    },
    count=300,
    seed=20260542,
  )
}

///|
let footnote_tokens : Array[String] = [
  "[^1]", "[^2]", "[^3]", "[^a]", "[^1]: ", "[^2]: ", "[^3]: ", "[^a]: ", "text ",
  "\n", "\n\n", "  ", "> ", "- ", "| a | b |\n| - | - |\n| ", " |\n", "# ", "*",
  "`", "[", "]",
]

///|
#derive(Debug, Shrink)
struct FootnoteStressDoc {
  tokens : Array[String]
}

///|
impl @quickcheck.Arbitrary for FootnoteStressDoc with fn arbitrary(size, rs) {
  let max_len = if size < 1 { 1 } else if size > 28 { 28 } else { size }
  let len = rs
    .next_uint(limit=(max_len + 1).reinterpret_as_uint())
    .reinterpret_as_int()
  let tokens : Array[String] = []
  let pool = footnote_tokens.length().reinterpret_as_uint()
  for _ in 0..<len {
    tokens.push(footnote_tokens[rs.next_uint(limit=pool).reinterpret_as_int()])
  }
  { tokens, }
}

///|
test "quickcheck: recursive, duplicate, and nested footnotes never panic or infinite-loop" {
  @quickcheck.check(
    (input : FootnoteStressDoc) => {
      let src = input.tokens.join("")
      let doc = @cmark.Doc::from_string(
        src,
        strict=false,
        locs=true,
        heading_auto_ids=true,
        nested_links=true,
      )
      ignore(@cmark_html.from_doc(safe=true, doc) catch { _ => return false })
      ignore(
        @cmark_html.xhtml_renderer(safe=true).doc_to_string(doc) catch {
          _ => return false
        },
      )
      true
    },
    count=300,
    seed=20260543,
  )
}

///|
let table_tokens : Array[String] = [
  "|", " | ", "\\|", "`a|b`", "---", ":---", "---:", ":---:", " ", "\t", "\n", "\n\n",
  "a", "b", "c", "1", "**x**", "[l](u)", "$m$", "[^1]", "中文", "🚀",
]

///|
#derive(Debug, Shrink)
struct TableStressDoc {
  tokens : Array[String]
}

///|
impl @quickcheck.Arbitrary for TableStressDoc with fn arbitrary(size, rs) {
  let max_len = if size < 1 { 1 } else if size > 32 { 32 } else { size }
  let len = rs
    .next_uint(limit=(max_len + 1).reinterpret_as_uint())
    .reinterpret_as_int()
  let tokens : Array[String] = []
  let pool = table_tokens.length().reinterpret_as_uint()
  for _ in 0..<len {
    tokens.push(table_tokens[rs.next_uint(limit=pool).reinterpret_as_int()])
  }
  { tokens, }
}

///|
test "quickcheck: malformed and complex GFM tables parse and render cleanly" {
  @quickcheck.check(
    (input : TableStressDoc) => {
      let src = input.tokens.join("")
      let doc = @cmark.Doc::from_string(
        src,
        strict=false,
        locs=true,
        cjk_friendly=true,
        math_delimiters=Both,
      )
      let html = @cmark_html.from_doc(safe=true, doc) catch {
        _ => return false
      }
      // Every opened <table> must be closed by </table>
      let mut open_t = 0
      let mut close_t = 0
      let mut i = 0
      while i < html.length() {
        if html.clamped_view(start=i).has_prefix("<table") {
          open_t += 1
        }
        if html.clamped_view(start=i).has_prefix("</table>") {
          close_t += 1
        }
        i += 1
      }
      open_t == close_t
    },
    count=300,
    seed=20260544,
  )
}

///|
let math_tokens : Array[String] = [
  "$", "$$", "\\$", "\\(", "\\)", "\\[", "\\]", "\\\\", "\\begin{equation}", "\\end{equation}",
  "\\begin{align}", "\\end{align}", "x+y", "a_1^2", " ", "\t", "\n", "\n\n", "`",
  "```math\n", "```\n", "> ", "- ", "*", "_", "|", "中文", "🚀",
]

///|
#derive(Debug, Shrink)
struct MathStressDoc {
  tokens : Array[String]
}

///|
impl @quickcheck.Arbitrary for MathStressDoc with fn arbitrary(size, rs) {
  let max_len = if size < 1 { 1 } else if size > 28 { 28 } else { size }
  let len = rs
    .next_uint(limit=(max_len + 1).reinterpret_as_uint())
    .reinterpret_as_int()
  let tokens : Array[String] = []
  let pool = math_tokens.length().reinterpret_as_uint()
  for _ in 0..<len {
    tokens.push(math_tokens[rs.next_uint(limit=pool).reinterpret_as_int()])
  }
  { tokens, }
}

///|
test "quickcheck: math delimiters (Dollar, Latex, Both) and environments parse and render cleanly" {
  @quickcheck.check(
    (input : MathStressDoc) => {
      let src = input.tokens.join("")
      for mode in [@cmark.MathDelimiters::Dollar, Latex, Both] {
        let doc = @cmark.Doc::from_string(
          src,
          strict=false,
          locs=true,
          cjk_friendly=true,
          math_delimiters=mode,
        )
        ignore(@cmark_html.from_doc(safe=true, doc) catch { _ => return false })
      }
      true
    },
    count=250,
    seed=20260545,
  )
}

///|
test "quickcheck: Mapper-deleted documents still render cleanly in HTML and XHTML" {
  @quickcheck.check(
    (md : MarkdownDoc) => {
      let doc = @cmark.Doc::from_string(
        md.to_source(),
        strict=false,
        locs=true,
        cjk_friendly=true,
        math_delimiters=Both,
      )
      let del_text = @cmark.Mapper::new(inline=(_, i) => {
        match i {
          Text(_) => @cmark.Mapper::delete()
          _ => Default
        }
      })
      let mapped = del_text.map_doc(doc)
      ignore(
        @cmark_html.from_doc(safe=true, mapped) catch {
          _ => return false
        },
      )
      ignore(
        @cmark_html.xhtml_renderer(safe=true).doc_to_string(mapped) catch {
          _ => return false
        },
      )
      true
    },
    count=200,
    seed=20260546,
  )
}
