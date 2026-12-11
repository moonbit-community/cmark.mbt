///|
let info_string_fragments : Array[String] = [
  "", " ", "  ", "\t", "\n", "moonbit", "js", "c++", "a=1", "title=\"x\"", "中文",
  "🚀", "👨‍👩‍👧", "\u{0000}", "`", "~",
]

///|
#derive(Debug, Shrink)
struct InfoStringInput {
  tokens : Array[String]
}

///|
impl @quickcheck.Arbitrary for InfoStringInput with fn arbitrary(size, rs) {
  let max_len = if size < 1 { 1 } else if size > 10 { 10 } else { size }
  let len = rs
    .next_uint(limit=(max_len + 1).reinterpret_as_uint())
    .reinterpret_as_int()
  let tokens : Array[String] = []
  let pool_len = info_string_fragments.length().reinterpret_as_uint()
  for _ in 0..<len {
    if rs.next_uint(limit=6) == 0 {
      tokens.push(@quickcheck.Arbitrary::arbitrary(5, rs))
    } else {
      let idx = rs.next_uint(limit=pool_len).reinterpret_as_int()
      tokens.push(info_string_fragments[idx])
    }
  }
  { tokens, }
}

///|
fn is_ascii_whitespace(c : Char) -> Bool {
  c == ' ' ||
  c == '\t' ||
  c == '\n' ||
  c == '\r' ||
  c == '\u{000B}' ||
  c == '\u{000C}'
}

///|
test "quickcheck: CodeBlock::language_of_info_string splits cleanly without panicking" {
  @quickcheck.check(
    (input : InfoStringInput) => {
      let raw = input.tokens.join("")
      match @cmark.CodeBlock::language_of_info_string(raw) {
        None => raw.is_empty() || is_ascii_whitespace(raw.get_char(0).unwrap())
        Some((lang, rem)) => {
          guard !lang.is_empty() else { return false }
          for ch in lang {
            if is_ascii_whitespace(ch) || ch == '\u{0000}' {
              return false
            }
          }
          if !rem.is_empty() {
            let first = rem.get_char(0).unwrap()
            if first == ' ' || first == '\t' {
              return false
            }
          }
          true
        }
      }
    },
    count=300,
    seed=20260430,
  )
}

///|
let unsafe_schemes : Array[String] = [
  "javascript:", "JavaScript:", "JAVASCRIPT:", "vbscript:", "VbScript:", "file:",
  "FILE:", "data:text/html,", "DATA:text/plain,", "data:image/svg+xml,",
]

///|
let safe_prefixes : Array[String] = [
  "https://example.com/", "http://example.com/", "mailto:user@example.com", "/relative/path/",
  "#section-", "data:image/png;base64,", "data:image/gif,", "data:image/jpeg;base64,",
  "data:image/webp,",
]

///|
#derive(Debug, Shrink)
struct UrlCase {
  kind : Int32
  suffix : String
}

///|
impl @quickcheck.Arbitrary for UrlCase with fn arbitrary(size, rs) {
  let max_suffix = if size < 1 { 1 } else if size > 16 { 16 } else { size }
  {
    kind: rs.next_positive_int(),
    suffix: @quickcheck.Arbitrary::arbitrary(max_suffix, rs),
  }
}

///|
test "quickcheck: InlineLink::is_unsafe enforces scheme rules and never panics" {
  @quickcheck.check(
    (input : UrlCase) => {
      // Arbitrary raw string must never panic.
      ignore(@cmark.InlineLink::is_unsafe(input.suffix))
      let safe_suffix = input.suffix
        .replace_all(old=",", new="")
        .replace_all(old=";", new="")
      let bad_scheme = unsafe_schemes[input.kind % unsafe_schemes.length()]
      guard @cmark.InlineLink::is_unsafe(bad_scheme + safe_suffix) else {
        return false
      }
      let good_prefix = safe_prefixes[input.kind % safe_prefixes.length()]
      !@cmark.InlineLink::is_unsafe(good_prefix + safe_suffix)
    },
    count=300,
    seed=20260431,
  )
}

///|
let ast_tokens : Array[String] = [
  "Hello", "WORLD", "a", "123", " ", "  ", "\t", "\n", "\n\n", "# ", "## ", "> ",
  "- ", "1. ", "- [x] ", "*", "**", "_", "`code`", "~~del~~", "$x+y$", "[link](https://example.com)",
  "![img](a.png)", "[^1]", "[^1]: note\n", "| a | b |\n| --- | --- |\n| 1 | 2 |\n",
  "```\ncode\n```\n", "中文", "🚀", "\\", "&amp;", "\u{0000}",
]

///|
#derive(Debug, Shrink)
struct AstDoc {
  tokens : Array[String]
}

///|
impl @quickcheck.Arbitrary for AstDoc with fn arbitrary(size, rs) {
  let max_len = if size < 1 { 1 } else if size > 24 { 24 } else { size }
  let len = rs
    .next_uint(limit=(max_len + 1).reinterpret_as_uint())
    .reinterpret_as_int()
  let tokens : Array[String] = []
  let pool_len = ast_tokens.length().reinterpret_as_uint()
  for _ in 0..<len {
    if rs.next_uint(limit=12) == 0 {
      tokens.push(@quickcheck.Arbitrary::arbitrary(5, rs))
    } else {
      let idx = rs.next_uint(limit=pool_len).reinterpret_as_int()
      tokens.push(ast_tokens[idx])
    }
  }
  { tokens, }
}

///|
fn count_nodes(doc : @cmark.Doc) -> (Int32, Int32)? {
  let blocks : Ref[Int32] = Ref(0)
  let inlines : Ref[Int32] = Ref(0)
  let folder : @cmark.Folder[Unit] = @cmark.Folder::new(
    block=(_, _, _) => {
      blocks.val += 1
      Default
    },
    inline=(_, _, _) => {
      inlines.val += 1
      Default
    },
  )
  folder.fold_doc((), doc) catch {
    _ => return None
  }
  Some((blocks.val, inlines.val))
}

///|
test "quickcheck: identity Mapper preserves AST node counts" {
  @quickcheck.check(
    (input : AstDoc) => {
      let src = input.tokens.join("")
      let doc = @cmark.Doc::from_string(
        src,
        strict=false,
        locs=true,
        layout=true,
        cjk_friendly=true,
        heading_auto_ids=true,
        math_delimiters=Both,
      )
      let mapped = @cmark.Mapper::new().map_doc(doc)
      match (count_nodes(doc), count_nodes(mapped)) {
        (Some(a), Some(b)) => a == b
        _ => false
      }
    },
    count=200,
    seed=20260432,
  )
}

///|
test "quickcheck: Inline::id is deterministic and contains no blanks, NULs, or ASCII uppercase" {
  @quickcheck.check(
    (input : AstDoc) => {
      let src = input.tokens.join("")
      let doc = @cmark.Doc::from_string(
        src,
        strict=false,
        cjk_friendly=true,
        math_delimiters=Both,
      )
      let folder : @cmark.Folder[Bool] = @cmark.Folder::new(inline=(
        _,
        ok,
        inline,
      ) => {
        if !ok {
          return Fold(false)
        }
        let id1 = inline.id()
        let id2 = inline.id()
        if id1 != id2 {
          return Fold(false)
        }
        for ch in id1 {
          if ch == ' ' ||
            ch == '\t' ||
            ch == '\u{0000}' ||
            (ch >= 'A' && ch <= 'Z') {
            return Fold(false)
          }
        }
        Default
      })
      folder.fold_doc(true, doc) catch {
        _ => false
      }
    },
    count=200,
    seed=20260433,
  )
}

///|
test "quickcheck: Seq operations match Array semantics" {
  @quickcheck.check(
    (arr : Array[Int32]) => {
      let seq = @cmark.Seq::from_array(arr)
      guard seq.length() == arr.length() && seq.is_empty() == arr.is_empty() else {
        return false
      }
      guard seq.to_array() == arr else { return false }
      for i = 0; i < arr.length(); i = i + 1 {
        if seq.get(i) != Some(arr[i]) {
          return false
        }
      }
      guard seq.get(-1) == None && seq.get(arr.length()) == None else {
        return false
      }
      let mapped = seq.map(x => x + 1).to_array()
      let expected_mapped = arr.map(x => x + 1)
      guard mapped == expected_mapped else { return false }
      let fwd = seq.fold(init=[], (acc, x) => {
        acc.push(x)
        acc
      })
      let rev = seq.rev_fold(init=[], (acc, x) => {
        acc.push(x)
        acc
      })
      fwd == arr && rev == arr.rev()
    },
    count=250,
    seed=20260530,
  )
}

///|
test "quickcheck: list_text_loc and Label::text_loc never panic on empty or non-empty Seqs" {
  @quickcheck.check(
    (lines : Array[String]) => {
      let block_lines = @cmark.Seq::from_array(
        lines.map(s => @cmark.BlockLine(@cmark.Node::new(s))),
      )
      ignore(@cmark.BlockLine::list_text_loc(block_lines))
      let tights = @cmark.Seq::from_array(
        lines.map(s => @cmark.Tight::{ blanks: "", node: @cmark.Node::new(s), }),
      )
      ignore(@cmark.Tight::list_text_loc(tights))
      let label = @cmark.Label::new(key=lines.join(""), tights)
      ignore(label.text_loc())
      true
    },
    count=250,
    seed=20260531,
  )
}

///|
test "quickcheck: LinkDefinitionLayout::for_dest handles parens, spaces, angle brackets, and control chars" {
  @quickcheck.check(
    (input : InfoStringInput) => {
      let dest = input.tokens.join("")
      let layout = @cmark.LinkDefinitionLayout::for_dest(dest)
      // Any dest containing ASCII space or control char must use angle brackets.
      let has_space_or_ctrl = dest
        .iter()
        .any(c => c == ' ' || c.to_int() <= 0x1F || c.to_int() == 0x7F)
      if has_space_or_ctrl && !layout.angled_dest {
        return false
      }
      true
    },
    count=250,
    seed=20260532,
  )
}

///|
test "quickcheck: Mapper destructive and expansive transforms never panic" {
  @quickcheck.check(
    (input : AstDoc) => {
      let src = input.tokens.join("")
      let doc = @cmark.Doc::from_string(
        src,
        strict=false,
        locs=true,
        cjk_friendly=true,
        math_delimiters=Both,
      )
      // 1. Delete all blocks
      let del_blocks = @cmark.Mapper::new(block=(_, _) => {
        @cmark.Mapper::delete()
      })
      ignore(del_blocks.map_doc(doc))
      // 2. Delete all inlines
      let del_inlines = @cmark.Mapper::new(inline=(_, _) => {
        @cmark.Mapper::delete()
      })
      ignore(del_inlines.map_doc(doc))
      // 3. Delete only Text nodes
      let del_text = @cmark.Mapper::new(inline=(_, i) => {
        match i {
          Text(_) => @cmark.Mapper::delete()
          _ => Default
        }
      })
      ignore(del_text.map_doc(doc))
      // 4. Expand every Text node into Inlines([Text, Text])
      let expand_text = @cmark.Mapper::new(inline=(_, i) => {
        match i {
          Text({ v, meta, }) =>
            @cmark.Mapper::ret(
              Inlines({
                v: @cmark.Seq::from_array([
                  Text({ v, meta, }),
                  Text({ v: "", meta, }),
                ]),
                meta,
              }),
            )
          _ => Default
        }
      })
      ignore(expand_text.map_doc(doc))
      true
    },
    count=200,
    seed=20260533,
  )
}

///|
test "quickcheck: Doc::from_string with custom LabelResolverFn never panics" {
  @quickcheck.check(
    (input : AstDoc) => {
      let src = input.tokens.join("")
      let drop_all = @cmark.LabelResolverFn(_ => None)
      ignore(@cmark.Doc::from_string(src, strict=false, resolver=drop_all))
      let keep_new = @cmark.LabelResolverFn(ctx => {
        match ctx {
          Def(_, cur) => Some(cur)
          Ref(_, _, def) => def
        }
      })
      ignore(@cmark.Doc::from_string(src, strict=false, resolver=keep_new))
      true
    },
    count=200,
    seed=20260534,
  )
}

///|
let code_span_fragments : Array[String] = [
  "a", "foo", " ", "  ", "   ", "`", "``", "```", "a`b", " a ", "`a`", "中文",
  "🚀",
]

///|
#derive(Debug, Shrink)
struct CodeSpanInput {
  tokens : Array[String]
}

///|
impl @quickcheck.Arbitrary for CodeSpanInput with fn arbitrary(size, rs) {
  let max_len = if size < 1 { 1 } else if size > 10 { 10 } else { size }
  let len = rs
    .next_uint(limit=(max_len + 1).reinterpret_as_uint())
    .reinterpret_as_int()
  let tokens : Array[String] = []
  let pool = code_span_fragments.length().reinterpret_as_uint()
  for _ in 0..<len {
    tokens.push(
      code_span_fragments[rs.next_uint(limit=pool).reinterpret_as_int()],
    )
  }
  { tokens, }
}

///|
fn render_code_span_markdown(cs : @cmark.InlineCodeSpan) -> String {
  let delim = "`".repeat(cs.backticks.to_int())
  let body = cs.code_layout
    .iter()
    .map(fn(t) { t.to_string() })
    .to_array()
    .join(" ")
  "\{delim}\{body}\{delim}"
}

///|
test "quickcheck: InlineCodeSpan::from_string round-trips code() and reparses as a single CodeSpan" {
  @quickcheck.check(
    (input : CodeSpanInput) => {
      let s = input.tokens
        .join("")
        .replace_all(old="\r", new="")
        .replace_all(old="\n", new="")
        .replace_all(old="\u{0000}", new="")
      if s.is_empty() {
        return true
      }
      let cs = @cmark.InlineCodeSpan::from_string(s)
      guard cs.code() == s else { return false }
      let md = render_code_span_markdown(cs)
      let doc = @cmark.Doc::from_string(md, strict=true)
      match doc.block {
        Paragraph({ v: { inline: CodeSpan({ v: parsed, .. }), .. }, .. }) =>
          parsed.code() == s
        _ => false
      }
    },
    count=300,
    seed=20260535,
  )
}

///|
let fence_info_choices : Array[String] = ["", "moonbit", "js", "a`b", "~~~"]

///|
let fence_line_choices : Array[String] = [
  "", "hello", "`", "``", "```", "````", "   ```", "  ````  ", "~~~", "~~~~", "  ~~~",
  "a ``` b", "中文", "🚀",
]

///|
#derive(Debug, Shrink)
struct CodeBlockFenceInput {
  info : String
  lines : Array[String]
}

///|
impl @quickcheck.Arbitrary for CodeBlockFenceInput with fn arbitrary(size, rs) {
  let info_idx = rs
    .next_uint(limit=fence_info_choices.length().reinterpret_as_uint())
    .reinterpret_as_int()
  let max_lines = if size < 1 { 1 } else if size > 8 { 8 } else { size }
  let n = rs
    .next_uint(limit=(max_lines + 1).reinterpret_as_uint())
    .reinterpret_as_int()
  let lines : Array[String] = []
  let pool = fence_line_choices.length().reinterpret_as_uint()
  for _ in 0..<n {
    lines.push(
      fence_line_choices[rs.next_uint(limit=pool).reinterpret_as_int()],
    )
  }
  { info: fence_info_choices[info_idx], lines, }
}

///|
test "quickcheck: CodeBlock::make_fence produces a fence that round-trips every code line" {
  @quickcheck.check(
    (input : CodeBlockFenceInput) => {
      let info = input.info
        .replace_all(old="\r", new="")
        .replace_all(old="\n", new="")
        .replace_all(old="\u{0000}", new="")
      let lines = input.lines.map(line => {
        line
        .replace_all(old="\r", new="")
        .replace_all(old="\n", new="")
        .replace_all(old="\u{0000}", new="")
      })
      let info_string = if info.is_empty() {
        None
      } else {
        Some(@cmark.Node::new(info))
      }
      let code = @cmark.Seq::from_array(
        lines.map(line => @cmark.Node::new(line)),
      )
      let cb = @cmark.CodeBlock::new(info_string~, code)
      let (ch, count) = cb.make_fence()
      guard count >= 3 else { return false }
      let fence = ch.to_string().repeat(count.to_int())
      let sb = StringBuilder()
      sb.write_string(fence)
      sb.write_string(info)
      sb.write_char('\n')
      for line in lines {
        sb.write_string(line)
        sb.write_char('\n')
      }
      sb.write_string(fence)
      let doc = @cmark.Doc::from_string(sb.to_string(), strict=true)
      match doc.block {
        CodeBlock({ v: parsed, .. }) => {
          let got = parsed.code.iter().map(n => n.v).to_array()
          got == lines
        }
        _ => false
      }
    },
    count=300,
    seed=20260536,
  )
}

///|
let multiline_code_fragments : Array[String] = [
  "a", "foo", " ", "  ", "\t", "`", "``", "\n", "\r\n", "\r", "中文", "🚀",
]

///|
#derive(Debug, Shrink)
struct MultilineCodeSpanInput {
  tokens : Array[String]
}

///|
impl @quickcheck.Arbitrary for MultilineCodeSpanInput with fn arbitrary(
  size,
  rs,
) {
  let max_len = if size < 1 { 1 } else if size > 10 { 10 } else { size }
  let len = rs
    .next_uint(limit=(max_len + 1).reinterpret_as_uint())
    .reinterpret_as_int()
  let tokens : Array[String] = []
  let pool = multiline_code_fragments.length().reinterpret_as_uint()
  for _ in 0..<len {
    tokens.push(
      multiline_code_fragments[rs.next_uint(limit=pool).reinterpret_as_int()],
    )
  }
  { tokens, }
}

///|
test "quickcheck: InlineCodeSpan::from_string handles multiline inputs with newlines and backticks" {
  @quickcheck.check(
    (input : MultilineCodeSpanInput) => {
      let s = input.tokens.join("").replace_all(old="\u{0000}", new="")
      if s.is_empty() {
        return true
      }
      // Compute expected code(): split on CRLF/LF/CR, strip leading spaces/tabs
      // on continuation lines (documented layout behavior), join lines with " ".
      let norm_nl = s
        .replace_all(old="\r\n", new="\n")
        .replace_all(old="\r", new="\n")
      let parts = norm_nl.split("\n").map(v => v.to_owned()).to_array()
      let cleaned : Array[String] = []
      for i, part in parts {
        if i == 0 {
          cleaned.push(part)
        } else {
          let mut j = 0
          while j < part.length() && (part[j] == ' ' || part[j] == '\t') {
            j += 1
          }
          cleaned.push(part[j:].to_owned())
        }
      }
      let expected = cleaned.join(" ")
      let cs = @cmark.InlineCodeSpan::from_string(s)
      guard cs.code() == expected else { return false }
      let md = render_code_span_markdown(cs)
      let doc = @cmark.Doc::from_string(md, strict=true)
      match doc.block {
        Paragraph({ v: { inline: CodeSpan({ v: parsed, .. }), .. }, .. }) =>
          parsed.code() == expected
        _ => false
      }
    },
    count=300,
    seed=20260537,
  )
}
